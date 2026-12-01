<p align="center"><img src="app/assets/logo.png" width="120" alt="Sanketak logo"></p>

# Sanketak – Smart Road Safety & Automatic Accident Alerts

An IoT module on the vehicle detects a crash or fall and alerts family and emergency contacts with the
live location. A 15-second **"I'm OK"** window lets the rider cancel false alarms.

## Team

| # | Name |
|---|---|
| 1 | Ashutosh Yadav |
| 2 | Devanshu |
| 3 | Tanishk Choudhary |
| 4 | Nupur Shree |
| 5 | Prisha Jaggi |

B.Tech CSE (AI & ML), K.R. Mangalam University · Guide: Neeraj Kumar · 2026–27

## How it works

```
Vehicle module (ESP8266 + MPU6050 + NEO-6M GPS)
   │  Wi-Fi via the rider's phone hotspot
   ▼
Sanketak server (https://sanketak.floot.app)
   │  15 s "I'm OK" countdown → accident confirmed
   ├──► Family app: notification + live location
   └──► Guardian + emergency contacts: Telegram alert with a live location pin
         (optional: reminder + one-tap "Call 112" if nobody responds)
```

## Repository

| Folder | What's inside |
|---|---|
| `app/` | Flutter Android app (live dashboard, accident screen, contacts, trips, alerts, settings) |
| `firmware/Sanketak_ESP8266/` | Arduino sketch for the NodeMCU ESP8266 (the board in our build) |
| `firmware/Sanketak_ESP32/` | Same firmware for an ESP32 DevKit (network on its own core, so detection never pauses) |
| `firmware/Sanketak_ESP32C3/` | Same firmware for the ESP32-C3 Super Mini |
| `docs/` | Device API reference and the project presentation |
| `.github/workflows/` | Builds the Android APK on every push; the latest APK is on the `apk` branch |

The web app and backend run on Floot at https://sanketak.floot.app (same accounts as the app).

## Hardware

| Part | Pins (NodeMCU) |
|---|---|
| MPU6050 (accelerometer + gyro) | SDA → D2, SCL → D1, VCC → 3V3 |
| NEO-6M GPS | GPS TX → D7, GPS RX → D8, VCC → 3V3 |
| 16×2 LCD with I²C backpack | SDA → D2, SCL → D1, VCC → VIN (5 V) |
| Buzzer | + → D5 |
| LED | + → D6 via 220 Ω |

All grounds together. Mount the MPU6050 flat, X axis pointing forward.

**Using an ESP32 DevKit instead?** SDA → GPIO21, SCL → GPIO22, GPS TX → GPIO16, GPS RX → GPIO17,
buzzer → GPIO25, LED → GPIO26. Board: *ESP32 Dev Module*. Use `firmware/Sanketak_ESP32/`.

**Using an ESP32-C3 Super Mini?** SDA → GPIO2, SCL → GPIO1, GPS TX → GPIO7, GPS RX → GPIO8,
buzzer → GPIO9 (optional, no LED). Display: 0.96" SSD1306 OLED (NFP1315-61A, 0x3C) on the same SDA/SCL. MPU6050, GPS and OLED VCC → 3.3V.
Board: *ESP32C3 Dev Module*, Tools → USB CDC On Boot → *Enabled*. Use `firmware/Sanketak_ESP32C3/`.

## Get started

**Android app** – Windows: double-click `app/BUILD_APK.bat`; it finds or installs Flutter, Java and the
Android SDK and produces `Sanketak.apk`. Or download the ready APK from the [`apk` branch](../../tree/apk).

**Firmware**
1. Arduino IDE → install the *esp8266* board package and the libraries **TinyGPSPlus**,
   **LiquidCrystal I2C** (Frank de Brabander) and **ArduinoJson** (v7).
2. In `firmware/Sanketak_ESP8266/` (or `firmware/Sanketak_ESP32/`, `firmware/Sanketak_ESP32C3/`), copy `secrets.h.example` to `secrets.h` and fill in the
   hotspot name/password and the device key from *App → Settings → Connect the ESP8266*.
3. Board: **NodeMCU 1.0 (ESP-12E Module)** (or **ESP32 Dev Module** with the esp32 board package) → Upload. The Serial Monitor (115200) should show
   `POST /_api/device/telemetry -> 200`.

> `secrets.h` is git-ignored. Never commit a real device key.

## Features
- Crash detection (impact in g) and fall detection (tilt held for 3 s)
- 15-second "I'm OK" countdown before contacts are alerted
- Automatic Telegram alerts with a live location pin to the guardian and emergency contacts; SMS / WhatsApp / call shortcuts
- Ride started / finished and overspeed alerts on the guardian's phone, even with the app closed
- Multiple vehicles per account, first-login welcome intro
- Optional escalation if nobody responds (reminders + one-tap Call 112)
- Live speed, lean/pitch, GPS; overspeed alerts
- Trip history with a driving score out of 100
- Parked (anti-theft) mode, find-my-vehicle beep, LCD messages
- Demo ride to try everything without hardware

See [`docs/API.md`](docs/API.md) for the device API.
