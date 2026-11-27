# Sanketak device API

Base URL: `https://sanketak.floot.app`

Every device request sends plain JSON with these headers:

```
Content-Type: application/json
X-Device-Key: <the vehicle's device key from the app's Settings>
```

A missing or unknown key returns **401** `{"error":"Unknown device key"}`; an invalid body returns **400**.

## POST `/_api/device/telemetry`

Send every 2–3 seconds.

```json
{
  "lat": 28.6139, "lng": 77.2090,
  "speedKmh": 42.5,
  "pitch": 3.1, "roll": -12.4,
  "gpsFix": true, "satellites": 8,
  "harshBrakes": 0, "harshAccels": 1, "sharpTurns": 0
}
```

| Field | Type | Notes |
|---|---|---|
| `lat`, `lng` | number or null | Leave out (or null) without a GPS fix |
| `speedKmh` | 0–400 | GPS speed |
| `pitch`, `roll` | −180…180 | Degrees |
| `gpsFix` | bool | |
| `satellites` | 0–64 | |
| `harshBrakes`, `harshAccels`, `sharpTurns` | 0–50 | Counted **since the previous successful call** |

Reply:

```json
{
  "ok": true,
  "buzz": false,
  "lcd": "",
  "parked": false,
  "speedLimit": 60,
  "impactThreshold": 2.5,
  "tiltThreshold": 60,
  "alertPending": false,
  "alarm": false,
  "tripActive": true
}
```

The device should apply the thresholds and parked mode, beep once when `buzz` is true, show `lcd`, and
keep its buzzer/LED alarm on while `alarm` is true (it turns false when the rider taps "I'm OK" or the
alert is marked handled).

## POST `/_api/device/alert`

Send the moment a crash, fall, or parked-mode movement is detected.

```json
{ "kind": "crash", "impactG": 4.2, "pitch": 5.0, "roll": -71.0, "lat": 28.6139, "lng": 77.2090 }
```

`kind` is `crash`, `fall` or `motion`. All other fields are optional; the last known position is used
when `lat`/`lng` are missing.

Reply: `{ "ok": true, "alertId": 123, "cancelWindowSec": 15 }`

### What happens next (server)
1. The alert is stored as **pending**; the app shows a 15-second "I'm OK" countdown.
2. If nobody cancels, it becomes **confirmed**: the guardian gets a notification and emergency contacts
   with linked WhatsApp get the alert and location.
3. Optional escalation: if the alert isn't marked handled within the chosen minutes, reminders are
   sent every 5 minutes (up to 6 times).

While a crash/fall alert is still pending, a second report returns the same `alertId`.
