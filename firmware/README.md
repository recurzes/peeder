# Peeder ESP32 firmware

`peeder_feeder/` is the feeder sketch: HC-SR04 food level (TRIG 32, ECHO 35), servo food gate (GPIO 18), analog water sensor (GPIO 34), 28BYJ-48 water valve (IN1 26, IN2 25, IN3 33, IN4 27), connected to the app through Firebase RTDB ([docs/rtdb-contract.md](../docs/rtdb-contract.md)).

This unit has no tilt switch or buzzer; `silenceAlarm` commands are acknowledged but do nothing.

## Flash with Arduino IDE

1. **Board:** Boards Manager → install **esp32** by Espressif. Select **ESP32 Dev Module** and your serial port.
2. **Libraries** (Library Manager):
   - **ESP32Servo** by Kevin Harrington
   - **FirebaseClient** by Mobizt (v2.x, not the deprecated *Firebase-ESP-Client*)
   - **ArduinoJson** by Benoit Blanchon (v7)
   - **Stepper** by Arduino
3. **Secrets:** copy `peeder_feeder/secrets.example.h` to `peeder_feeder/secrets.h` and fill it in. `secrets.h` is gitignored.
4. **Firebase:** the device account, `/devices/{DEVICE_ID}/meta/deviceUid` and your user's `boundDeviceId` must exist. See [docs/firebase-setup.md](../docs/firebase-setup.md).
5. Open `peeder_feeder/peeder_feeder.ino`, click **Upload**, then open the Serial Monitor at **115200**.

## What to expect

- Serial shows Wi-Fi connected, auth events, then a status line every 2 s with `Cloud: online`.
- Until the app saves a schedule, the feeder has no slots and does not feed on its own. Save one in the app's Schedule tab, and it shows **Synced to Feeder**.
- **Feed Now** opens the gate `portionSteps / 2048` times (1–5) and adds a History entry.
<<<<<<< Updated upstream
- **Water:** with auto refill on, a dry bowl opens the valve until the sensor is soaked. With it off, use **Dispense water** in the app. If the bowl isn't full after 30 s the valve closes and the app shows a fault until you tap **Resume Auto Refill**.
=======
- **Water:** the app's water card shows **Low** once the sensor reads dry (`<= lowestLevelAdc`, default 200) and **OK** again once it reads wet (`>= maximumLevelAdc`, default 450). In between, the state holds. Nothing refills the bowl, and the app hides Dispense water and Auto refill (`waterRefillEnabledProvider` in `lib/features/schedule/providers/config_providers.dart`).
>>>>>>> Stashed changes
- Schedules are saved in flash and keep running without Wi-Fi, but the ESP32 has no RTC. After a power loss it needs Wi-Fi once to get the time from NTP before scheduled feeds resume.
- Food serial commands: `T` = one test dispense, `S` = status now, `C0`–`C90` = set the closed angle, `+` / `-` = nudge it 2°.
- Water serial commands: `O` = refill now, `C` = close the valve (during a refill this stops it and sets the fault), `L` / `M` = use the current reading as dry / soaked, `W+` / `W-` = valve travel ±64 steps.
- Values tuned over serial reset on reboot; edit them at the top of the sketch to keep them.
