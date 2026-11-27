# Sanketak – Flutter app (v2)

Android app for the Sanketak accident-alert system. It uses the same backend and
accounts as the website (https://sanketak.floot.app).

## Features
- **Live**: speed (with limit), lean/pitch, GPS location (open in Maps), online status, current trip
- **Accident screen** opens by itself: 15-second "I'm OK" countdown, then Call 112, call rider,
  location, SMS / WhatsApp contacts, "Mark as handled"
- **Optional escalation**: if nobody marks the accident handled in 2/5/10 min, the guardian is
  reminded with a one-tap "Call 112" and contacts get a WhatsApp reminder (runs on the server)
- **Emergency contacts**: add up to 5, link each one's WhatsApp for automatic alerts (CallMeBot)
- **Trips**: history, driving score out of 100, route drawing, what lowered the score
- **Alerts**: crash, fall, overspeed and parked-vehicle-moved history
- **Quick actions**: find vehicle (beep), parked mode, LCD message, demo ride
- **Settings**: rider details, speed limit, crash sensitivity, fall angle, ESP8266 key + host

## Make the APK on Windows (one double-click)
Double-click **BUILD_APK.bat**. It finds Flutter, Java and the Android SDK if they are already on
the laptop, installs whatever is missing into `%USERPROFILE%\sanketak-tools` (no admin needed,
first time ~3 GB / 20-40 min), then builds the app. **Sanketak.apk** appears in this folder.
Send it to your phone and install it (allow "Install unknown apps"). Git must be installed.

To run it live on a connected phone instead: `flutter run` (after the .bat has run once).

Or push this folder to GitHub: `.github/workflows/build-apk.yml` builds the APK for you
(Actions tab → latest run → Artifacts).

## Not in this version yet
- Notifications while the app is **closed** need Firebase Cloud Messaging (a free Firebase
  project + `google-services.json`). Today the app checks every 3 s while open; the website's
  notifications and the WhatsApp messages already work with everything closed.
