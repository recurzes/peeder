# Peeder ESP32 firmware

`peeder_feeder/` is the feeder sketch: HC-SR04 food level (TRIG 32, ECHO 35), servo gate (GPIO 18), connected to the app through Firebase RTDB ([docs/rtdb-contract.md](../docs/rtdb-contract.md)).

This unit has **food hardware only**. It always reports `waterState: "OK"` with no tilt and no buzzer; `manualWater` and `silenceAlarm` commands are acknowledged but move nothing.

## Flash with Arduino IDE

1. **Board:** Boards Manager → install **esp32** by Espressif. Select **ESP32 Dev Module** and your serial port.
2. **Libraries** (Library Manager):
   - **ESP32Servo** by Kevin Harrington
   - **FirebaseClient** by Mobizt (v2.x, not the deprecated *Firebase-ESP-Client*)
   - **ArduinoJson** by Benoit Blanchon (v7)
3. **Secrets:** copy `peeder_feeder/secrets.example.h` to `peeder_feeder/secrets.h` and fill it in. `secrets.h` is gitignored.
4. **Firebase:** the device account, `/devices/{DEVICE_ID}/meta/deviceUid` and your user's `boundDeviceId` must exist. See [docs/firebase-setup.md](../docs/firebase-setup.md).
5. Open `peeder_feeder/peeder_feeder.ino`, click **Upload**, then open the Serial Monitor at **115200**.

## What to expect

- Serial shows Wi-Fi connected, auth events, then a status line every 2 s with `Cloud: online`.
- Until the app saves a schedule, the feeder has no slots and does not feed on its own. Save one in the app's Schedule tab, and it shows **Synced to Feeder**.
- **Feed Now** opens the gate `portionSteps / 2048` times (1–5) and adds a History entry.
- Schedules are saved in flash and keep running without Wi-Fi, but the ESP32 has no RTC. After a power loss it needs Wi-Fi once to get the time from NTP before scheduled feeds resume.
- Serial commands: `T` = one test dispense, `S` = status now, `C0`–`C90` = set the closed angle, `+` / `-` = nudge it 2°. The angle resets on reboot; edit `closedAngle` in the sketch to keep it.
