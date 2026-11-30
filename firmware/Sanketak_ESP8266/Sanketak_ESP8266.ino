/*
  Sanketak – IoT Accident Detection & Alert System (NodeMCU ESP8266)
  Team: Ashutosh Yadav, Devanshu, Tanishk Choudhary, Nupur Shree, Prisha Jaggi

  What it does
  - Reads the MPU6050 (accelerometer + gyro) ~50 times a second
      * crash  = total acceleration above the impact threshold (g)
      * fall   = vehicle leans past the fall angle for 3 seconds
      * sharp turn = fast rotation (gyro Z) while moving
  - Reads the NEO-6M GPS (location, speed, satellites)
      * harsh braking / acceleration = big speed change in one second
  - Every 3 seconds sends live data to the Sanketak app (POST /_api/device/telemetry)
  - On a crash/fall: POST /_api/device/alert (retried every 3 s until delivered),
    sounds the buzzer + LED and shows "ACCIDENT" on the LCD. The rider has 15 s to tap "I'm OK" in the app; otherwise
    family and emergency contacts get a Telegram alert with the location.
  - Parked mode (set in the app): any movement sends a "moved while parked" alert.
  - "Find my vehicle" in the app beeps the buzzer; app messages show on the LCD.

  Wiring (NodeMCU pin -> module)
    D2 (GPIO4)  -> SDA of MPU6050 and LCD I2C backpack
    D1 (GPIO5)  -> SCL of MPU6050 and LCD I2C backpack
    D7 (GPIO13) -> TX of NEO-6M   (ESP receives here)
    D8 (GPIO15) -> RX of NEO-6M   (optional)
    D5 (GPIO14) -> Buzzer +   (buzzer - to GND)
    D6 (GPIO12) -> LED + via 220 ohm resistor (LED - to GND)
    MPU6050 VCC -> 3V3,  NEO-6M VCC -> 3V3 (or VIN if your board needs 5V),  LCD VCC -> VIN (5V)
    All GND together.
  Mount the MPU6050 flat, X axis pointing to the front of the vehicle.

  Libraries (Arduino IDE > Library Manager)
    - TinyGPSPlus (Mikal Hart)
    - LiquidCrystal I2C (Frank de Brabander)
    - ArduinoJson (Benoit Blanchon, v7)
  Board: "NodeMCU 1.0 (ESP-12E Module)" from the esp8266 board package.
*/

#include <ESP8266WiFi.h>
#include <ESP8266HTTPClient.h>
#include <WiFiClientSecureBearSSL.h>
#include <Wire.h>
#include <SoftwareSerial.h>
#include <TinyGPSPlus.h>
#include <LiquidCrystal_I2C.h>
#include <ArduinoJson.h>

// Wi-Fi name/password, server host and device key live in secrets.h (not committed).
// Copy secrets.h.example to secrets.h and fill it in.
#include "secrets.h"

// Pins
const uint8_t PIN_BUZZER = D5;
const uint8_t PIN_LED    = D6;
const uint8_t PIN_GPS_RX = D7;
const uint8_t PIN_GPS_TX = D8;

// MPU6050 registers
const uint8_t MPU_ADDR = 0x68;
const float ACCEL_LSB_PER_G = 4096.0;  // +-8 g range (crashes can exceed +-2 g)
const float GYRO_LSB_PER_DPS = 65.5;   // +-500 deg/s range

// Behaviour (thresholds below are overwritten by the app's settings)
float impactThresholdG = 2.5;
int   tiltThresholdDeg = 60;
int   speedLimitKmh    = 60;
bool  parkedMode       = false;
const unsigned long TELEMETRY_EVERY_MS = 3000;
const unsigned long FALL_HOLD_MS       = 3000;
const float HARSH_BRAKE_KMH_PER_S = 12.0;
const float HARSH_ACCEL_KMH_PER_S = 10.0;
const float SHARP_TURN_DPS        = 60.0;

LiquidCrystal_I2C lcd(0x27, 16, 2);  // try 0x3F if the screen stays blank
SoftwareSerial gpsSerial(PIN_GPS_RX, PIN_GPS_TX);
TinyGPSPlus gps;

// Live state
float pitchDeg = 0, rollDeg = 0, gyroZ = 0, impactG = 1.0;
float lastGpsSpeed = 0;
unsigned long lastGpsSpeedAt = 0;
unsigned long tiltSince = 0;
unsigned long lastTelemetry = 0, lastImuRead = 0, lastLcd = 0, lastTurnAt = 0, lastLongEventAt = 0;
unsigned long lastMotionAlertAt = 0;
int harshBrakes = 0, harshAccels = 0, sharpTurns = 0;   // counted since last telemetry
String lcdMessage = "";

// Alarm state
bool alarmActive = false;
bool alertPending = false;          // crash/fall alert not yet confirmed by the server
char pendingKind[8] = "";
unsigned long lastAlertTry = 0;
const unsigned long ALERT_RETRY_MS = 3000;
unsigned long alarmStartedAt = 0;
const unsigned long ALARM_MAX_MS = 120000;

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

// ---------------------------------------------------------------- HTTP
// Sends JSON to the app and returns the HTTP status (fills `response` on success).
int postJson(const char* path, const String& body, JsonDocument& response) {
  if (WiFi.status() != WL_CONNECTED) return -1;
  std::unique_ptr<BearSSL::WiFiClientSecure> client(new BearSSL::WiFiClientSecure);
  client->setInsecure();               // skips certificate check (OK for a student prototype)
  client->setBufferSizes(1024, 512);
  HTTPClient http;
  String url = String("https://") + SERVER_HOST + path;
  if (!http.begin(*client, url)) return -2;
  http.addHeader("Content-Type", "application/json");
  http.addHeader("X-Device-Key", DEVICE_KEY);
  http.setTimeout(8000);
  int code = http.POST(body);
  if (code == 200) {
    deserializeJson(response, http.getString());
  } else {
    Serial.printf("POST %s -> %d %s\n", path, code, http.getString().c_str());
  }
  http.end();
  return code;
}

void applyServerReply(JsonDocument& res) {
  if (res["impactThreshold"].is<float>()) impactThresholdG = res["impactThreshold"];
  if (res["tiltThreshold"].is<int>())     tiltThresholdDeg = res["tiltThreshold"];
  if (res["speedLimit"].is<int>())        speedLimitKmh    = res["speedLimit"];
  parkedMode = res["parked"] | false;
  lcdMessage = String((const char*)(res["lcd"] | ""));
  if (res["buzz"] | false) findMyVehicleBeep();
  // "alarm" stays true while the crash alert is open in the app. It turns false when the
  // rider taps "I'm OK" or the guardian taps "Mark as handled" -> stop the buzzer.
  if (alarmActive && !alertPending && millis() - alarmStartedAt > 4000 && !(res["alarm"] | false)) {
    stopAlarm("Alarm cleared");
  }
}

void sendTelemetry() {
  JsonDocument doc;
  bool fix = gps.location.isValid() && gps.location.age() < 5000;
  if (fix) {
    doc["lat"] = gps.location.lat();
    doc["lng"] = gps.location.lng();
  }
  doc["speedKmh"] = gps.speed.isValid() ? gps.speed.kmph() : 0;
  doc["pitch"] = pitchDeg;
  doc["roll"] = rollDeg;
  doc["gpsFix"] = fix;
  doc["satellites"] = gps.satellites.isValid() ? (int)gps.satellites.value() : 0;
  doc["harshBrakes"] = harshBrakes;
  doc["harshAccels"] = harshAccels;
  doc["sharpTurns"] = sharpTurns;
  String body;
  serializeJson(doc, body);

  JsonDocument res;
  if (postJson("/_api/device/telemetry", body, res) == 200) {
    harshBrakes = harshAccels = sharpTurns = 0;  // delivered, start counting again
    applyServerReply(res);
  }
}

bool sendAlert(const char* kind) {
  JsonDocument doc;
  doc["kind"] = kind;
  doc["impactG"] = impactG;
  doc["pitch"] = pitchDeg;
  doc["roll"] = rollDeg;
  if (gps.location.isValid()) {
    doc["lat"] = gps.location.lat();
    doc["lng"] = gps.location.lng();
  }
  String body;
  serializeJson(doc, body);
  JsonDocument res;
  int code = postJson("/_api/device/alert", body, res);
  Serial.printf("Alert %s sent -> %d\n", kind, code);
  return code == 200;
}

// Crash/fall alerts are kept and retried every few seconds until the server confirms them,
// so a weak or missing hotspot never loses an accident.
void retryPendingAlert() {
  if (!alertPending || WiFi.status() != WL_CONNECTED) return;
  if (millis() - lastAlertTry < ALERT_RETRY_MS) return;
  lastAlertTry = millis();
  if (sendAlert(pendingKind)) alertPending = false;
}

// ---------------------------------------------------------------- Alarm / LCD
void findMyVehicleBeep() {
  for (int i = 0; i < 6; i++) {
    digitalWrite(PIN_BUZZER, HIGH); digitalWrite(PIN_LED, HIGH); delay(150);
    digitalWrite(PIN_BUZZER, LOW);  digitalWrite(PIN_LED, LOW);  delay(150);
  }
}

void startAlarm(const char* kind) {
  if (alarmActive) return;
  alarmActive = true;
  alarmStartedAt = millis();
  lcd.clear();
  lcd.setCursor(0, 0); lcd.print(strcmp(kind, "fall") == 0 ? "VEHICLE FELL!" : "ACCIDENT!");
  lcd.setCursor(0, 1); lcd.print("Sending alert...");
  strncpy(pendingKind, kind, sizeof(pendingKind) - 1);
  alertPending = !sendAlert(kind);
  lastAlertTry = millis();
}

void stopAlarm(const char* msg) {
  alarmActive = false;
  digitalWrite(PIN_BUZZER, LOW);
  digitalWrite(PIN_LED, LOW);
  lcd.clear();
  lcd.setCursor(0, 0); lcd.print(msg);
  delay(1500);
}

void runAlarm() {
  unsigned long t = millis() - alarmStartedAt;
  bool on = (t / 250) % 2 == 0;                 // fast beep
  digitalWrite(PIN_BUZZER, on);
  digitalWrite(PIN_LED, on);
  if (millis() - lastLcd > 500) {
    lastLcd = millis();
    lcd.setCursor(0, 1);
    if (alertPending) {
      lcd.print(WiFi.status() == WL_CONNECTED ? "Sending alert..." : "No net, retrying");
    } else if (t < 15000) {
      lcd.printf("Tap I'm OK: %2lus ", (15000 - t) / 1000);
    } else {
      lcd.print("Guardian alerted");
    }
  }
  if (t > ALARM_MAX_MS && !alertPending) stopAlarm("Alarm stopped");
}

void updateLcd() {
  if (millis() - lastLcd < 1000) return;
  lastLcd = millis();
  char line[17];
  int kmh = gps.speed.isValid() ? (int)gps.speed.kmph() : 0;
  int sats = gps.satellites.isValid() ? (int)gps.satellites.value() : 0;
  snprintf(line, sizeof(line), "%3dkm/h %s%2d%s", kmh, gps.location.isValid() ? "GPS" : "gps", sats,
           WiFi.status() == WL_CONNECTED ? " W" : " -");
  lcd.setCursor(0, 0); lcd.print(line);
  if (lcdMessage.length() > 0) {
    snprintf(line, sizeof(line), "%-16s", lcdMessage.c_str());
  } else if (parkedMode) {
    snprintf(line, sizeof(line), "PARKED  P%+3d R%+3d", (int)pitchDeg, (int)rollDeg);
  } else {
    snprintf(line, sizeof(line), "P:%+4d R:%+4d OK", (int)pitchDeg, (int)rollDeg);
  }
  lcd.setCursor(0, 1); lcd.print(line);
}

// ---------------------------------------------------------------- Detection
void detectEvents() {
  unsigned long now = millis();
  float speed = gps.speed.isValid() ? gps.speed.kmph() : 0;

  // 1. Crash: sudden impact well above normal riding forces
  if (impactG >= impactThresholdG && !parkedMode) {
    startAlarm("crash");
    return;
  }
  // 2. Fall: leaning past the fall angle for 3 seconds
  if (abs(rollDeg) >= tiltThresholdDeg || abs(pitchDeg) >= tiltThresholdDeg) {
    if (tiltSince == 0) tiltSince = now;
    if (now - tiltSince >= FALL_HOLD_MS && !parkedMode) { startAlarm("fall"); return; }
  } else {
    tiltSince = 0;
  }
  // 3. Parked mode: any real movement is suspicious
  if (parkedMode && (abs(impactG - 1.0) > 0.3 || abs(gyroZ) > 30) && now - lastMotionAlertAt > 60000) {
    lastMotionAlertAt = now;
    sendAlert("motion");
    findMyVehicleBeep();
  }
  // 4. Sharp turn (counted at most once every 2 s)
  if (speed > 15 && abs(gyroZ) > SHARP_TURN_DPS && now - lastTurnAt > 2000) {
    lastTurnAt = now;
    sharpTurns++;
  }
  // 5. Harsh braking / acceleration from GPS speed change per second
  if (gps.speed.isUpdated()) {
    if (lastGpsSpeedAt > 0) {
      float dt = (now - lastGpsSpeedAt) / 1000.0;
      if (dt > 0.5 && dt < 3) {
        float rate = (speed - lastGpsSpeed) / dt;   // km/h per second
        if (now - lastLongEventAt > 2000) {
          if (rate <= -HARSH_BRAKE_KMH_PER_S) { harshBrakes++; lastLongEventAt = now; }
          else if (rate >= HARSH_ACCEL_KMH_PER_S) { harshAccels++; lastLongEventAt = now; }
        }
      }
    }
    lastGpsSpeed = speed;
    lastGpsSpeedAt = now;
  }
}

// ---------------------------------------------------------------- Setup / loop
void connectWifi() {
  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  lcd.clear(); lcd.print("WiFi...");
  unsigned long start = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - start < 15000) {
    delay(300);
    Serial.print(".");
  }
  lcd.clear();
  lcd.print(WiFi.status() == WL_CONNECTED ? "WiFi connected" : "No WiFi - retry");
  delay(800);
}

void setup() {
  Serial.begin(115200);
  pinMode(PIN_BUZZER, OUTPUT);
  pinMode(PIN_LED, OUTPUT);
  Wire.begin(D2, D1);
  lcd.init();
  lcd.backlight();
  lcd.print("Sanketak");
  lcd.setCursor(0, 1); lcd.print("Starting...");
  gpsSerial.begin(9600);
  mpuInit();
  delay(500);
  connectWifi();
  lastImuRead = millis();
}

void loop() {
  while (gpsSerial.available()) gps.encode(gpsSerial.read());

  unsigned long now = millis();
  if (now - lastImuRead >= 20) {                 // ~50 Hz
    readImu((now - lastImuRead) / 1000.0);
    lastImuRead = now;
    if (!alarmActive) detectEvents();
  }

  if (alarmActive) runAlarm(); else updateLcd();
  retryPendingAlert();

  if (WiFi.status() != WL_CONNECTED && now - lastTelemetry > 10000) {
    WiFi.reconnect();
    lastTelemetry = now;
  }
  // Check in more often during an alarm so "I'm OK" stops the buzzer quickly
  unsigned long every = alarmActive ? 2000 : TELEMETRY_EVERY_MS;
  if (now - lastTelemetry >= every && WiFi.status() == WL_CONNECTED) {
    lastTelemetry = now;
    sendTelemetry();
  }
}
