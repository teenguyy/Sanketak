/*
  Sanketak – IoT Accident Detection & Alert System (ESP32-C3 Super Mini version)
  Team: Ashutosh Yadav, Devanshu, Tanishk Choudhary, Nupur Shree, Prisha Jaggi

  Same behaviour as the ESP8266 / ESP32 sketches, for the ESP32-C3 Super Mini.
  The C3 has one core, so detection (Arduino loop) and the network task share it
  through FreeRTOS: the network task waits on Wi-Fi/HTTP without pausing detection.
  An alert is retried every 3 s until the server confirms it.

  What it does
  - crash  = total acceleration above the impact threshold (g)
  - fall   = vehicle leans past the fall angle for 3 seconds
  - sharp turn = fast rotation (gyro Z) while moving
  - harsh braking / acceleration = big GPS speed change in one second
  - POST /_api/device/telemetry every 3 s, POST /_api/device/alert on a crash/fall
  - The rider has 15 s to tap "I'm OK" in the app; otherwise family and emergency
    contacts are alerted with the location. The buzzer stops when the app says so.
  - Parked mode: movement sends a "moved while parked" alert.
  - "Find my vehicle" beeps the buzzer; app messages show on the LCD.

  Wiring (ESP32-C3 Super Mini pin -> module)
    GPIO2 -> SDA of MPU6050 and OLED
    GPIO1 -> SCL of MPU6050 and OLED
    GPIO7 -> TX of NEO-6M   (ESP receives here)
    GPIO8 -> RX of NEO-6M   (optional)
    GPIO9 -> Buzzer +  (buzzer - to GND). GPIO9 is the BOOT pin: if the board
             does not start with the buzzer fitted, move the buzzer to GPIO3
             and set PIN_BUZZER = 3.
    No LED (PIN_LED = -1).
    3.3V -> VCC of MPU6050, NEO-6M and OLED,   all GND together.
  Mount the MPU6050 flat, X axis pointing to the front of the vehicle.

  Libraries (Arduino IDE > Library Manager)
    - TinyGPSPlus (Mikal Hart)
    - Adafruit SSD1306 (Adafruit) + Adafruit GFX Library (installs with it)
    - ArduinoJson (Benoit Blanchon, v7)
  Board: "ESP32C3 Dev Module" (or "Nologo ESP32C3 Super Mini") from the esp32
  board package by Espressif. Tools > USB CDC On Boot: "Enabled" (needed for the
  Serial Monitor).
*/

#include <WiFi.h>
#include <HTTPClient.h>
#include <WiFiClientSecure.h>
#include <Wire.h>
#include <TinyGPSPlus.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>
#include <ArduinoJson.h>

// Wi-Fi name/password, server host and device key live in secrets.h (not committed).
// Copy secrets.h.example to secrets.h and fill it in.
#include "secrets.h"

// Pins
const int PIN_SDA    = 2;
const int PIN_SCL    = 1;
const int PIN_GPS_RX = 7;   // ESP receives here  <- GPS TX
const int PIN_GPS_TX = 8;   // ESP sends here     -> GPS RX (optional)
const int PIN_BUZZER = 9;   // -1 if no buzzer
const int PIN_LED    = -1;  // -1 = no LED fitted

// Buzzer type: ACTIVE buzzer beeps by itself when powered (sealed bottom, sticker on top).
// PASSIVE buzzer only clicks unless it gets a tone (green PCB visible underneath).
// If the buzzer only clicks once, set this to true.
const bool BUZZER_IS_PASSIVE = false;

// Writes a pin only if it is fitted (pin number >= 0).
void setOut(int pin, int value) { if (pin >= 0) digitalWrite(pin, value); }

// Turns the buzzer on/off for both buzzer types (only acts when the state changes).
void buzz(bool on) {
  static int last = -1;
  if (PIN_BUZZER < 0 || last == (int)on) return;
  last = on;
  if (BUZZER_IS_PASSIVE) { if (on) tone(PIN_BUZZER, 2700); else noTone(PIN_BUZZER); }
  else digitalWrite(PIN_BUZZER, on ? HIGH : LOW);
}

// MPU6050
uint8_t MPU_ADDR = 0x68;   // set to 0x69 automatically if AD0 is high
bool mpuOk = false;
const float ACCEL_LSB_PER_G = 4096.0;  // +-8 g range (crashes can exceed +-2 g)
const float GYRO_LSB_PER_DPS = 65.5;   // +-500 deg/s range

// Timing / detection
const unsigned long TELEMETRY_EVERY_MS = 3000;
const unsigned long ALARM_TELEMETRY_MS = 2000;
const unsigned long ALERT_RETRY_MS     = 3000;
const unsigned long FALL_HOLD_MS       = 3000;
const unsigned long ALARM_MAX_MS       = 120000;
const float HARSH_BRAKE_KMH_PER_S = 12.0;
const float HARSH_ACCEL_KMH_PER_S = 10.0;
const float SHARP_TURN_DPS        = 60.0;

// 0.96" OLED (NFP1315-61A, SSD1306, 128x64, I2C 0x3C).
// Keeps the old 16x2 "lcd" calls: text goes into a 2-line buffer that is drawn
// on the OLED at most every 300 ms, so the I2C bus stays free for the MPU6050.
// The address is found automatically at start-up (0x3C or 0x3D).
class OledLines : public Print {
 public:
  Adafruit_SSD1306 d{128, 64, &Wire, -1, 400000UL, 400000UL};  // keep I2C at 400 kHz
  char buf[2][17];
  int cx = 0, cy = 0;
  bool dirty = true, ok = false;
  unsigned long lastDraw = 0;
  void init(uint8_t addr) {
    // last argument false: the library must NOT call Wire.begin() again,
    // otherwise the C3 would switch I2C to its default pins (8/9).
    ok = addr && d.begin(SSD1306_SWITCHCAPVCC, addr, true, false);
    Serial.printf("OLED %s (0x%02X)\n", ok ? "OK" : "NOT working", addr);
    if (ok) { d.setRotation(0); d.clearDisplay(); d.display(); }
    clear();
  }
  void backlight() {}
  void clear() { memset(buf, ' ', sizeof(buf)); buf[0][16] = buf[1][16] = 0; cx = cy = 0; dirty = true; }
  void setCursor(int c, int r) { cx = c; cy = r; }
  size_t write(uint8_t ch) override {
    if (ch == '\n') { cy++; cx = 0; return 1; }
    if (cy >= 0 && cy < 2 && cx >= 0 && cx < 16) { buf[cy][cx] = ch; dirty = true; }
    cx++;
    return 1;
  }
  void show(bool force = false) {
    if (!ok || !dirty) return;
    if (!force && millis() - lastDraw < 300) return;
    lastDraw = millis();
    dirty = false;
    d.clearDisplay();
    d.setTextColor(SSD1306_WHITE);
    d.setTextSize(1);
    d.setCursor(0, 0);
    d.print("SANKETAK");
    d.drawFastHLine(0, 11, 128, SSD1306_WHITE);
    d.setCursor(0, 22); d.print(buf[0]);
    d.setCursor(0, 44); d.print(buf[1]);
    d.display();
  }
};
OledLines lcd;
HardwareSerial gpsSerial(1);  // the C3 has UART0 and UART1 only
TinyGPSPlus gps;

// ---------------------------------------------------------------- shared state
// Written by one task, read by the other: guarded by a spinlock.
portMUX_TYPE mux = portMUX_INITIALIZER_UNLOCKED;

struct Snapshot {             // loop -> network task
  bool fix; double lat, lng; float speed, pitch, roll; int sats;
  int harshBrakes, harshAccels, sharpTurns;  // counted since the last delivered telemetry
};
Snapshot snap = {};

struct PendingAlert {         // loop -> network task (kept until the server confirms)
  bool waiting; char kind[8]; float impactG, pitch, roll; bool hasLoc; double lat, lng;
};
PendingAlert pending = {};

// network task -> loop (settings from the app)
volatile float impactThresholdG = 2.5;
volatile int   tiltThresholdDeg = 60;
volatile bool  parkedMode = false;
volatile bool  serverAlarm = false;     // crash alert still open in the app
volatile bool  buzzRequest = false;     // "find my vehicle"
volatile bool  alertDelivered = false;  // last crash/fall alert reached the server
char lcdMessage[17] = "";

// loop-only state
float pitchDeg = 0, rollDeg = 0, gyroZ = 0, impactG = 1.0;
float lastGpsSpeed = 0;
unsigned long lastGpsSpeedAt = 0, tiltSince = 0, lastImuRead = 0, lastLcd = 0;
unsigned long lastTurnAt = 0, lastLongEventAt = 0, lastMotionAlertAt = 0;
volatile bool alarmActive = false;
unsigned long alarmStartedAt = 0;

// ---------------------------------------------------------------- MPU6050
void mpuWrite(uint8_t reg, uint8_t val) {
  Wire.beginTransmission(MPU_ADDR);
  Wire.write(reg);
  Wire.write(val);
  Wire.endTransmission();
}

void mpuInit() {
  mpuWrite(0x6B, 0x00);  // wake up
  mpuWrite(0x1C, 0x10);  // accel +-8 g
  mpuWrite(0x1B, 0x08);  // gyro +-500 deg/s
  mpuWrite(0x1A, 0x03);  // low-pass filter ~44 Hz
}

void readImu(float dt) {
  if (!mpuOk) return;
  Wire.beginTransmission(MPU_ADDR);
  Wire.write(0x3B);
  Wire.endTransmission(false);
  Wire.requestFrom(MPU_ADDR, (uint8_t)14);
  if (Wire.available() < 14) return;
  int16_t rax = (Wire.read() << 8) | Wire.read();
  int16_t ray = (Wire.read() << 8) | Wire.read();
  int16_t raz = (Wire.read() << 8) | Wire.read();
  Wire.read(); Wire.read();  // temperature
  int16_t rgx = (Wire.read() << 8) | Wire.read();
  int16_t rgy = (Wire.read() << 8) | Wire.read();
  int16_t rgz = (Wire.read() << 8) | Wire.read();

  float ax = rax / ACCEL_LSB_PER_G, ay = ray / ACCEL_LSB_PER_G, az = raz / ACCEL_LSB_PER_G;
  float gx = rgx / GYRO_LSB_PER_DPS, gy = rgy / GYRO_LSB_PER_DPS;
  gyroZ = rgz / GYRO_LSB_PER_DPS;
  impactG = sqrt(ax * ax + ay * ay + az * az);

  // Complementary filter: gyro for fast changes, accelerometer for the long-term angle
  float accPitch = atan2(-ax, sqrt(ay * ay + az * az)) * 180.0 / PI;
  float accRoll  = atan2(ay, az) * 180.0 / PI;
  pitchDeg = 0.96 * (pitchDeg + gy * dt) + 0.04 * accPitch;
  rollDeg  = 0.96 * (rollDeg  + gx * dt) + 0.04 * accRoll;
}

// ---------------------------------------------------------------- network (network task)
int postJson(const char* path, const String& body, JsonDocument& response) {
  if (WiFi.status() != WL_CONNECTED) return -1;
  WiFiClientSecure client;
  client.setInsecure();                 // skips certificate check (OK for a student prototype)
  HTTPClient http;
  String url = String("https://") + SERVER_HOST + path;
  if (!http.begin(client, url)) return -2;
  http.addHeader("Content-Type", "application/json");
  http.addHeader("X-Device-Key", DEVICE_KEY);
  http.setTimeout(10000);
  int code = http.POST(body);
  if (code == 200) {
    deserializeJson(response, http.getString());
  } else {
    Serial.printf("POST %s -> %d %s\n", path, code, http.getString().c_str());
  }
  http.end();
  return code;
}

void sendTelemetry() {
  Snapshot s;
  portENTER_CRITICAL(&mux);
  s = snap;
  portEXIT_CRITICAL(&mux);

  JsonDocument doc;
  if (s.fix) {
    doc["lat"] = s.lat;
    doc["lng"] = s.lng;
  }
  doc["speedKmh"] = s.speed;
  doc["pitch"] = s.pitch;
  doc["roll"] = s.roll;
  doc["gpsFix"] = s.fix;
  doc["satellites"] = s.sats;
  doc["harshBrakes"] = s.harshBrakes;
  doc["harshAccels"] = s.harshAccels;
  doc["sharpTurns"] = s.sharpTurns;
  String body;
  serializeJson(doc, body);

  JsonDocument res;
  static bool firstOk = true;
  if (postJson("/_api/device/telemetry", body, res) != 200) return;
  if (firstOk) { firstOk = false; Serial.println("Server OK - device is online in the app"); }

  portENTER_CRITICAL(&mux);
  snap.harshBrakes -= s.harshBrakes;   // delivered: keep only events counted since
  snap.harshAccels -= s.harshAccels;
  snap.sharpTurns  -= s.sharpTurns;
  portEXIT_CRITICAL(&mux);

  if (res["impactThreshold"].is<float>()) impactThresholdG = res["impactThreshold"].as<float>();
  if (res["tiltThreshold"].is<int>())     tiltThresholdDeg = res["tiltThreshold"].as<int>();
  parkedMode = res["parked"] | false;
  serverAlarm = res["alarm"] | false;
  if (res["buzz"] | false) buzzRequest = true;
  const char* msg = res["lcd"] | "";
  portENTER_CRITICAL(&mux);
  strncpy(lcdMessage, msg, sizeof(lcdMessage) - 1);
  lcdMessage[sizeof(lcdMessage) - 1] = 0;
  portEXIT_CRITICAL(&mux);
}

bool sendPendingAlert() {
  PendingAlert a;
  portENTER_CRITICAL(&mux);
  a = pending;
  portEXIT_CRITICAL(&mux);
  if (!a.waiting) return true;

  JsonDocument doc;
  doc["kind"] = a.kind;
  doc["impactG"] = a.impactG;
  doc["pitch"] = a.pitch;
  doc["roll"] = a.roll;
  if (a.hasLoc) {
    doc["lat"] = a.lat;
    doc["lng"] = a.lng;
  }
  String body;
  serializeJson(doc, body);
  JsonDocument res;
  int code = postJson("/_api/device/alert", body, res);
  Serial.printf("Alert %s -> %d\n", a.kind, code);
  if (code != 200) return false;          // try again in a few seconds
  portENTER_CRITICAL(&mux);
  pending.waiting = false;
  portEXIT_CRITICAL(&mux);
  if (strcmp(a.kind, "motion") != 0) {
    serverAlarm = true;                    // the app now holds the alarm open
    alertDelivered = true;
  }
  return true;
}

void networkTask(void*) {
  unsigned long lastTelemetry = 0, lastAlertTry = 0, lastWifiTry = 0;
  bool wasConnected = false;
  for (;;) {
    unsigned long now = millis();
    bool connected = WiFi.status() == WL_CONNECTED;
    if (connected != wasConnected) {
      wasConnected = connected;
      if (connected) Serial.printf("WiFi connected, IP %s\n", WiFi.localIP().toString().c_str());
      else Serial.println("WiFi disconnected");
    }
    if (!connected) {
      if (now - lastWifiTry > 10000) {
        lastWifiTry = now;
        if (WIFI_SSID[0]) {
          Serial.printf("Connecting to WiFi \"%s\"...\n", WIFI_SSID);
          WiFi.disconnect();
          WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
        }
      }
    } else {
      bool waiting;
      portENTER_CRITICAL(&mux);
      waiting = pending.waiting;
      portEXIT_CRITICAL(&mux);
      // Alerts first: retry every few seconds until delivered
      if (waiting && now - lastAlertTry >= ALERT_RETRY_MS) {
        lastAlertTry = now;
        sendPendingAlert();
      }
      unsigned long every = alarmActive ? ALARM_TELEMETRY_MS : TELEMETRY_EVERY_MS;
      if (now - lastTelemetry >= every) {
        lastTelemetry = now;
        sendTelemetry();
      }
    }
    vTaskDelay(pdMS_TO_TICKS(50));
  }
}

// ---------------------------------------------------------------- alarm / LCD (Arduino loop)
void queueAlert(const char* kind) {
  portENTER_CRITICAL(&mux);
  pending.waiting = true;
  strncpy(pending.kind, kind, sizeof(pending.kind) - 1);
  pending.kind[sizeof(pending.kind) - 1] = 0;
  pending.impactG = impactG;
  pending.pitch = pitchDeg;
  pending.roll = rollDeg;
  pending.hasLoc = snap.fix;
  pending.lat = snap.lat;
  pending.lng = snap.lng;
  portEXIT_CRITICAL(&mux);
}

void findMyVehicleBeep() {
  for (int i = 0; i < 6; i++) {
    buzz(true); setOut(PIN_LED, HIGH); delay(150);
    buzz(false);  setOut(PIN_LED, LOW);  delay(150);
  }
}

void startAlarm(const char* kind) {
  if (alarmActive) return;
  alarmActive = true;
  alarmStartedAt = millis();
  alertDelivered = false;
  serverAlarm = false;
  lcd.clear();
  lcd.setCursor(0, 0); lcd.print(strcmp(kind, "fall") == 0 ? "VEHICLE FELL!" : "ACCIDENT!");
  lcd.setCursor(0, 1); lcd.print("Sending alert...");
  queueAlert(kind);
}

void stopAlarm(const char* msg) {
  alarmActive = false;
  buzz(false);
  setOut(PIN_LED, LOW);
  lcd.clear();
  lcd.setCursor(0, 0); lcd.print(msg);
  lcd.show(true);
  delay(1500);
  lcd.clear();
}

void runAlarm() {
  unsigned long t = millis() - alarmStartedAt;
  bool on = (t / 250) % 2 == 0;  // fast beep
  buzz(on);
  setOut(PIN_LED, on);
  if (millis() - lastLcd > 500) {
    lastLcd = millis();
    lcd.setCursor(0, 1);
    if (!alertDelivered) {
      lcd.print(WiFi.status() == WL_CONNECTED ? "Sending alert..." : "No net, retrying");
    } else if (t < 15000) {
      lcd.printf("Tap I'm OK: %2lus ", (15000 - t) / 1000);
    } else {
      lcd.print("Family alerted  ");
    }
  }
  // Stop only once the alert reached the server and the app closed it
  // ("I'm OK" or "Mark as handled"), or after 2 minutes.
  if (alertDelivered && !serverAlarm && t > 4000) stopAlarm("Alarm cleared");
  else if (t > ALARM_MAX_MS) stopAlarm("Alarm stopped");
}

void updateLcd() {
  if (millis() - lastLcd < 1000) return;
  lastLcd = millis();
  char line[17];
  char msg[17];
  portENTER_CRITICAL(&mux);
  int kmh = (int)snap.speed;
  int sats = snap.sats;
  bool fix = snap.fix;
  strncpy(msg, lcdMessage, sizeof(msg));
  portEXIT_CRITICAL(&mux);
  snprintf(line, sizeof(line), "%3dkm/h %s%2d%s", kmh, fix ? "GPS" : "gps", sats,
           WiFi.status() == WL_CONNECTED ? " W" : " -");
  lcd.setCursor(0, 0); lcd.print(line);
  if (msg[0]) {
    snprintf(line, sizeof(line), "%-16s", msg);
  } else if (parkedMode) {
    snprintf(line, sizeof(line), "PARKED P%+3d R%+3d", (int)pitchDeg, (int)rollDeg);
  } else {
    snprintf(line, sizeof(line), "P:%+4d R:%+4d OK", (int)pitchDeg, (int)rollDeg);
  }
  lcd.setCursor(0, 1); lcd.print(line);
}

// ---------------------------------------------------------------- detection (Arduino loop)
void updateSnapshot() {
  bool fix = gps.location.isValid() && gps.location.age() < 5000;
  portENTER_CRITICAL(&mux);
  snap.fix = fix;
  if (fix) {
    snap.lat = gps.location.lat();
    snap.lng = gps.location.lng();
  }
  snap.speed = gps.speed.isValid() ? gps.speed.kmph() : 0;
  snap.sats = gps.satellites.isValid() ? (int)gps.satellites.value() : 0;
  snap.pitch = pitchDeg;
  snap.roll = rollDeg;
  portEXIT_CRITICAL(&mux);
}

void countEvent(int &counter) {  // counter is a field of snap
  portENTER_CRITICAL(&mux);
  counter += 1;
  portEXIT_CRITICAL(&mux);
}

void detectEvents() {
  unsigned long now = millis();
  float speed = gps.speed.isValid() ? gps.speed.kmph() : 0;
  bool parked = parkedMode;

  // 1. Crash: sudden impact well above normal riding forces
  if (impactG >= impactThresholdG && !parked) {
    startAlarm("crash");
    return;
  }
  // 2. Fall: leaning past the fall angle for 3 seconds
  int tilt = tiltThresholdDeg;
  if (fabs(rollDeg) >= tilt || fabs(pitchDeg) >= tilt) {
    if (tiltSince == 0) tiltSince = now;
    if (now - tiltSince >= FALL_HOLD_MS && !parked) { startAlarm("fall"); return; }
  } else {
    tiltSince = 0;
  }
  // 3. Parked mode: any real movement is suspicious (at most once a minute)
  if (parked && (fabs(impactG - 1.0) > 0.3 || fabs(gyroZ) > 30) && now - lastMotionAlertAt > 60000) {
    lastMotionAlertAt = now;
    queueAlert("motion");
    findMyVehicleBeep();
  }
  // 4. Sharp turn (counted at most once every 2 s)
  if (speed > 15 && fabs(gyroZ) > SHARP_TURN_DPS && now - lastTurnAt > 2000) {
    lastTurnAt = now;
    countEvent(snap.sharpTurns);
  }
  // 5. Harsh braking / acceleration from GPS speed change per second
  if (gps.speed.isUpdated()) {
    if (lastGpsSpeedAt > 0) {
      float dt = (now - lastGpsSpeedAt) / 1000.0;
      if (dt > 0.5 && dt < 3) {
        float rate = (speed - lastGpsSpeed) / dt;  // km/h per second
        if (now - lastLongEventAt > 2000) {
          if (rate <= -HARSH_BRAKE_KMH_PER_S) { countEvent(snap.harshBrakes); lastLongEventAt = now; }
          else if (rate >= HARSH_ACCEL_KMH_PER_S) { countEvent(snap.harshAccels); lastLongEventAt = now; }
        }
      }
    }
    lastGpsSpeed = speed;
    lastGpsSpeedAt = now;
  }
}

// ---------------------------------------------------------------- start-up checks
bool i2cFound(uint8_t addr) {
  Wire.beginTransmission(addr);
  return Wire.endTransmission() == 0;
}

void i2cScan() {
  Serial.print("I2C devices found:");
  int n = 0;
  for (uint8_t a = 1; a < 127; a++) if (i2cFound(a)) { Serial.printf(" 0x%02X", a); n++; }
  Serial.println(n ? "" : " none - check SDA (GPIO2), SCL (GPIO1), 3.3V and GND");
}

// ---------------------------------------------------------------- setup / loop
void setup() {
  Serial.begin(115200);
  delay(1500);  // time for the Serial Monitor to connect (USB CDC)
  Serial.println("\n=== Sanketak starting ===");
  if (PIN_BUZZER >= 0) { pinMode(PIN_BUZZER, OUTPUT); digitalWrite(PIN_BUZZER, LOW); }
  if (PIN_LED >= 0)    { pinMode(PIN_LED, OUTPUT);    setOut(PIN_LED, LOW); }
  Wire.begin(PIN_SDA, PIN_SCL);
  Wire.setClock(400000);  // fast I2C so the OLED refresh is short
  i2cScan();

  uint8_t oledAddr = i2cFound(0x3C) ? 0x3C : (i2cFound(0x3D) ? 0x3D : 0);
  lcd.init(oledAddr);
  lcd.backlight();
  lcd.print("Sanketak");
  lcd.setCursor(0, 1); lcd.print("Starting...");
  lcd.show(true);
  gpsSerial.begin(9600, SERIAL_8N1, PIN_GPS_RX, PIN_GPS_TX);
  if (i2cFound(0x68)) MPU_ADDR = 0x68;
  else if (i2cFound(0x69)) MPU_ADDR = 0x69;
  mpuOk = i2cFound(MPU_ADDR);
  Serial.printf("MPU6050 %s (0x%02X)\n", mpuOk ? "OK" : "NOT found - check its wires", MPU_ADDR);
  if (mpuOk) mpuInit();

  // Two short beeps = buzzer works
  for (int i = 0; i < 2; i++) { buzz(true); delay(120); buzz(false); delay(120); }

  if (!WIFI_SSID[0]) {
    Serial.println("WIFI_SSID is empty - put your hotspot name and password at the top of the code");
    lcd.setCursor(0, 1); lcd.print("Set WiFi in code");
    lcd.show(true);
    delay(1500);
  }

  WiFi.mode(WIFI_STA);
  if (WIFI_SSID[0]) WiFi.begin(WIFI_SSID, WIFI_PASSWORD);  // connects in the background; detection starts now
  xTaskCreate(networkTask, "net", 12288, nullptr, 1, nullptr);  // single core

  delay(500);
  lcd.clear();
  lastImuRead = millis();
}

void loop() {
  while (gpsSerial.available()) gps.encode(gpsSerial.read());

  unsigned long now = millis();
  if (now - lastImuRead >= 20) {  // ~50 Hz
    readImu((now - lastImuRead) / 1000.0);
    lastImuRead = now;
    updateSnapshot();
    if (!alarmActive) detectEvents();
  }

  if (buzzRequest && !alarmActive) {
    buzzRequest = false;
    findMyVehicleBeep();
  }

  if (alarmActive) runAlarm(); else updateLcd();
  lcd.show();
  delay(1);
}