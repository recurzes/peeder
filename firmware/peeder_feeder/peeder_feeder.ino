// Peeder ESP32 feeder firmware (food + water).
// Talks to the app through Firebase RTDB as specified in docs/rtdb-contract.md.
// Copy secrets.example.h to secrets.h and fill it in before flashing.

#define ENABLE_USER_AUTH
#define ENABLE_DATABASE
#define ARDUINOJSON_USE_LONG_LONG 1 // RTDB timestamps are epoch ms and overflow 32 bits

#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <FirebaseClient.h>
#include <ArduinoJson.h>
#include <Preferences.h>
#include <ESP32Servo.h>
#include <Stepper.h>
#include <time.h>
#include "secrets.h"

// --- Pin Configuration ---
const int TRIG_PIN  = 32;
const int ECHO_PIN  = 35;
const int SERVO_PIN = 18;
const int WATER_SENSOR_PIN = 34;
const int IN1_PIN = 26;
const int IN2_PIN = 25;
const int IN3_PIN = 33;
const int IN4_PIN = 27;

// --- Hopper Calibration ---
const float CONTAINER_HEIGHT_CM   = 16.0f; // Distance from sensor face to empty floor (16.0 cm)
const float LOW_FOOD_THRESHOLD_CM = 3.0f;  // Send STATUS: LOW & lock servo below 3.0 cm food left

// --- Servo Gate Calibration ---
int closedAngle                    = 0;   // Default 0 deg home position (adjustable live via Serial)
const int OPEN_ANGLE               = 100; // Opening angle fixed at 100 degrees
const unsigned long DISPENSE_OPEN_MS = 800; // Duration gate stays open per portion

<<<<<<< Updated upstream
// --- Water Valve (28BYJ-48) & Sensor Calibration (inverted: higher = dry) ---
const int STEPS_PER_REV   = 2048;
const int MOTOR_SPEED_RPM = 12;
int travelSteps           = 512;  // Steps between CLOSED and OPEN
int lowestLevelAdc        = 380;  // Dry (>= 380)    -> LOW, open valve
int maximumLevelAdc       = 220;  // Soaked (<= 220) -> OK, close valve
const unsigned long MAX_REFILL_MS = 30000; // Close and go to FAULT if the bowl is not full by then
const int WATER_CONFIRM_REQ       = 3;     // Consecutive reads, to ignore ripples
// Pin order (IN1, IN3, IN2, IN4) is required for the 28BYJ-48 to reverse cleanly
Stepper valveStepper(STEPS_PER_REV, IN1_PIN, IN3_PIN, IN2_PIN, IN4_PIN);
=======
// --- Water Level Sensor Calibration (normal: lower = dry, higher = wet). Status only, the valve is not driven. ---
int lowestLevelAdc        = 200;  // Dry (<= 200) -> LOW
int maximumLevelAdc       = 450;  // Wet (>= 450) -> back to OK; in between holds the current state
const int WATER_CONFIRM_REQ = 3;  // Consecutive reads, to ignore ripples
>>>>>>> Stashed changes

// --- App contract (docs/rtdb-contract.md) ---
const int STEPS_PER_PORTION            = 2048;  // portionSteps / 2048 = gate openings (1-5)
const int MAX_SLOTS                    = 6;
const int64_t COMMAND_EXPIRY_SEC       = 30;
const unsigned long HEARTBEAT_MS       = 15000;
const time_t MIN_VALID_EPOCH           = 1700000000; // before this, NTP has not synced yet

// --- State Tracking ---
Servo dispenserServo;
unsigned long lastStatusMs   = 0;
unsigned long lastTelemetryMs = 0;
bool forceTelemetry          = false;

int lowFoodConfirmCount      = 0;
const int LOW_CONFIRM_REQ    = 3; // Require 3 consecutive low reads to avoid kibble-drop glitches
bool isLowFoodLocked         = false;
bool sensorOk                = false; // no dispensing until the first valid reading
float lastAirGapCm           = 0.0f;
float lastFoodLeftCm         = 0.0f;

int waterAdc             = 0;
const char *waterState   = "OK";
int waterConfirmCount    = 0;
bool autoWaterEnabled    = false;
bool faultResetArmed     = false;

struct Slot { uint8_t hour; uint8_t minute; bool enabled; };
Slot slots[MAX_SLOTS];
uint8_t slotCount        = 0;
int portionSteps         = STEPS_PER_PORTION;
uint32_t lastTriggeredMinute = 0; // minutes since epoch, so a slot never double-fires after a reboot

struct Channel { const char *key; const char *type; String lastId; };
Channel channels[] = {
  {"manualFeed", "MANUAL_FEED", ""},
  {"manualWater", "MANUAL_WATER", ""},
  {"silenceAlarm", "SILENCE_ALARM", ""},   // no buzzer hardware: acknowledged only
};

// --- Firebase ---
WiFiClientSecure sslMain, sslCfg, sslCmd;
AsyncClientClass aClient(sslMain), cfgStream(sslCfg), cmdStream(sslCmd);
UserAuth userAuth(FIREBASE_API_KEY, DEVICE_EMAIL, DEVICE_PASSWORD, 3000);
FirebaseApp app;
RealtimeDatabase Database;
Preferences prefs;

// Firebase callbacks run inside app.loop(); they only stash data for loop() to act on.
bool configDirty = false, commandsDirty = false;
bool hasPendingConfig = false, hasPendingCommands = false;
String pendingConfig, pendingCommands;

String devPath(const char *sub) { return String("/devices/") + DEVICE_ID + sub; }
bool timeValid() { return time(nullptr) > MIN_VALID_EPOCH; }

String rtcIso() {
  time_t now = time(nullptr);
  struct tm t;
  localtime_r(&now, &t);
  char buf[20];
  strftime(buf, sizeof(buf), "%Y-%m-%dT%H:%M:%S", &t);
  return buf;
}

void onFirebase(AsyncResult &r) {
  if (!r.isResult()) return;
  if (r.isEvent()) Serial.printf("[FB] %s: %s\n", r.uid().c_str(), r.eventLog().message().c_str());
  if (r.isError()) Serial.printf("[FB] %s error: %s (%d)\n", r.uid().c_str(), r.error().message().c_str(), r.error().code());
  if (!r.available()) return;

  RealtimeDatabaseResult &db = r.to<RealtimeDatabaseResult>();
  String uid = r.uid();
  // Stream events can be partial patches; re-read the whole node instead of merging them.
  if (db.isStream()) {
    if (uid == "cfgStream") configDirty = true;
    else if (uid == "cmdStream") commandsDirty = true;
  } else if (uid == "cfgGet") {
    pendingConfig = r.c_str();
    hasPendingConfig = true;
  } else if (uid == "cmdGet") {
    pendingCommands = r.c_str();
    hasPendingCommands = true;
  }
}

void rtdbUpdate(const char *sub, JsonDocument &doc) {
  // shortcut: writes made while offline are dropped (scheduled feeds still run), queue them if history gaps matter
  if (!app.ready()) return;
  String body;
  serializeJson(doc, body);
  Database.update<object_t>(aClient, devPath(sub), object_t(body), onFirebase, "write");
}

void writeLog(const char *type, const String &message) {
  if (!app.ready()) return;
  JsonDocument doc;
  doc["type"] = type;
  doc["message"] = message;
  doc["timestamp"][".sv"] = "timestamp";
  String body;
  serializeJson(doc, body);
  Database.push<object_t>(aClient, devPath("/logs"), object_t(body), onFirebase, "write");
}

void reportCommand(const String &commandId, const char *status) {
  JsonDocument doc;
  doc["lastCommand"]["commandId"] = commandId;
  doc["lastCommand"]["status"] = status;
  doc["rtcTimeIso"] = rtcIso();
  rtdbUpdate("/reported_state", doc);
  Serial.printf("[CMD] %s -> %s\n", commandId.c_str(), status);
}

void setMotorBusy(bool busy) {
  JsonDocument doc;
  doc["motorBusy"] = busy;
  rtdbUpdate("/reported_state", doc);
}

void publishTelemetry() {
  JsonDocument doc;
  doc["isOnline"] = true;
  doc["lastSeenAt"][".sv"] = "timestamp";
  if (sensorOk) {
    float pct = (lastFoodLeftCm / CONTAINER_HEIGHT_CM) * 100.0f;
    doc["foodLevelPct"] = constrain((int)lroundf(pct), 0, 100);
    doc["foodDistanceCm"] = roundf(lastAirGapCm * 10.0f) / 10.0f;
  }
  doc["waterState"] = waterState;
  doc["waterRawAdc"] = waterAdc;
  doc["tiltAlertActive"] = false;  // no tilt switch on this unit
  doc["buzzerActive"] = false;     // no buzzer on this unit
  rtdbUpdate("/telemetry", doc);
}

// Like delay(), but keeps Firebase streams and auth alive while the gate moves.
void waitMs(unsigned long ms) {
  unsigned long start = millis();
  while (millis() - start < ms) {
    app.loop();
    delay(5);
  }
}

float readMedianDistanceCm() {
  const int SAMPLES = 5;
  float valid[SAMPLES];
  int count = 0;
  // Allow +3.0 cm tolerance past the 16.0 cm bottom so an empty hopper does not trigger a timeout error
  const float maxValidRange = CONTAINER_HEIGHT_CM + 3.0f;

  for (int i = 0; i < SAMPLES; i++) {
    digitalWrite(TRIG_PIN, LOW);
    delayMicroseconds(2);
    digitalWrite(TRIG_PIN, HIGH);
    delayMicroseconds(10);
    digitalWrite(TRIG_PIN, LOW);

    long duration = pulseIn(ECHO_PIN, HIGH, 25000);
    float cm = (duration * 0.0343f) / 2.0f;

    if (duration > 0 && cm >= 2.0f && cm <= maxValidRange) {
      valid[count++] = cm;
    }
    delay(20); // Let container echoes settle
  }

  if (count == 0) return -1.0f;

  for (int i = 0; i < count - 1; i++) {
    for (int j = i + 1; j < count; j++) {
      if (valid[j] < valid[i]) {
        float tmp = valid[i];
        valid[i] = valid[j];
        valid[j] = tmp;
      }
    }
  }
  return valid[count / 2];
}

void dispensePortion() {
  Serial.printf(">> DISPENSING: Opening gate (%d deg)...\n", OPEN_ANGLE);
  dispenserServo.write(OPEN_ANGLE);
  waitMs(DISPENSE_OPEN_MS);

  Serial.printf(">> DISPENSING: Closing gate (%d deg)...\n", closedAngle);
  dispenserServo.write(closedAngle);
  waitMs(600); // Allow mechanical vibration and power rail to settle
}

// --- water control ---
bool waterIs(const char *s) { return strcmp(waterState, s) == 0; }

void moveValve(int steps) {
  valveStepper.step(steps);
  digitalWrite(IN1_PIN, LOW);
  digitalWrite(IN2_PIN, LOW);
  digitalWrite(IN3_PIN, LOW);
  digitalWrite(IN4_PIN, LOW);
}

// The open travel is saved first, so a reboot mid-refill knows to close the valve and by how much.
void openValve() {
  prefs.putInt("valveOpen", travelSteps);
  moveValve(travelSteps);
}

void closeValve() {
  int steps = prefs.getInt("valveOpen", 0);
  if (steps == 0) return;
  moveValve(-steps);
  prefs.remove("valveOpen");
}

int readWaterAdc() {
  long sum = 0;
  const int SAMPLES = 40;
  for (int i = 0; i < SAMPLES; i++) {
    sum += analogRead(WATER_SENSOR_PIN);
    delay(2); // ~80 ms total window cancels AC/USB ripple
  }
  return (int)(sum / SAMPLES);
}

<<<<<<< Updated upstream
// Fills until soaked. A timeout or a serial 'C' ends in FAULT, which blocks auto refill until it is resumed.
// Blocks on purpose: this is the actuator mutex, so no feed can start while the valve is open.
// shortcut: a TLS reconnect inside app.loop() can delay the close, move this to its own task if the bowl overflows
void refillBowl() {
  Serial.printf(">> REFILL: Opening valve (%d steps)...\n", travelSteps);
  setMotorBusy(true);
  waterState = "REFILLING";
  publishTelemetry();
  openValve();

  unsigned long start = millis();
  int fullReads = 0;
  bool full = false;
  while (millis() - start < MAX_REFILL_MS) {
    waitMs(200);
    waterAdc = readWaterAdc();
    fullReads = waterAdc <= maximumLevelAdc ? fullReads + 1 : 0;
    if (fullReads >= WATER_CONFIRM_REQ) { full = true; break; }
    if (Serial.available() > 0 && toupper(Serial.read()) == 'C') break;
  }
  closeValve();

  waterState = full ? "OK" : "FAULT";
  waterConfirmCount = 0;
  faultResetArmed = false;
  prefs.putBool("fault", !full);
  Serial.printf(">> REFILL: Valve closed, water %s\n", waterState);
  if (full) writeLog("WATER_REFILLED", "Water bowl refilled");
  else writeLog("ALERT_VALVE_TIMEOUT", "Water refill did not finish - check the reservoir");
  publishTelemetry(); // before motorBusy/lastCommand, the app reads waterState when those arrive
  setMotorBusy(false);
}

// Two-point latch: LOW at >= lowestLevelAdc, back to OK at <= maximumLevelAdc.
void checkWater() {
  waterAdc = readWaterAdc();
  if (waterIs("FAULT")) return;
  bool low = waterIs("LOW");
  bool crossed = low ? waterAdc <= maximumLevelAdc : waterAdc >= lowestLevelAdc;
=======
// Two-point latch: LOW at <= lowestLevelAdc, back to OK at >= maximumLevelAdc.
// Inclusive, so an 'L' calibration on a dry sensor reading 0 can still trigger LOW.
void checkWater() {
  waterAdc = readWaterAdc();
  bool low = strcmp(waterState, "LOW") == 0;
  bool crossed = low ? waterAdc >= maximumLevelAdc : waterAdc <= lowestLevelAdc;
>>>>>>> Stashed changes
  waterConfirmCount = crossed ? waterConfirmCount + 1 : 0;
  if (waterConfirmCount >= WATER_CONFIRM_REQ) {
    waterState = low ? "OK" : "LOW";
    waterConfirmCount = 0;
    forceTelemetry = true;
  }
  if (waterIs("LOW") && autoWaterEnabled) refillBowl();
}

// FAULT clears only on the app's off -> on handshake (contract 5.4).
void applyAutoWater(bool enabled) {
  autoWaterEnabled = enabled;
  prefs.putBool("autoWater", enabled);
  if (!waterIs("FAULT")) return;
  if (!enabled) {
    faultResetArmed = true;
  } else if (faultResetArmed) {
    faultResetArmed = false;
    waterState = "OK";
    prefs.putBool("fault", false);
    forceTelemetry = true;
  }
}
// --- end water control ---

bool canDispense() { return sensorOk && !isLowFoodLocked; }

int portionCount() { return constrain(portionSteps / STEPS_PER_PORTION, 1, 5); }

// Dispenses the configured portion and logs it. Returns false if blocked by low food or sensor error.
bool runFeed(const char *logType, const char *label) {
  if (!canDispense()) {
    Serial.println(">> BLOCKED: STATUS: LOW or SENSOR ERROR (Cannot dispense)");
    return false;
  }
  int n = portionCount();
  setMotorBusy(true);
  for (int i = 0; i < n; i++) dispensePortion();
  setMotorBusy(false);
  writeLog(logType, String(label) + " dispensed " + n + (n == 1 ? " portion" : " portions"));
  forceTelemetry = true;
  return true;
}

// Validates desired_config, saves it to NVS, then acknowledges it via reported_state/configSyncedAt.
void applyConfig(const String &json) {
  JsonDocument doc;
  if (deserializeJson(doc, json) || !doc.is<JsonObject>()) {
    Serial.println("[CFG] desired_config is empty or not JSON");
    return;
  }
  int64_t updatedAt = doc["updatedAt"] | (int64_t)0;
  int steps = doc["portionSteps"] | 0;

  Slot parsed[MAX_SLOTS];
  int n = 0;
  bool ok = updatedAt > 0 && steps >= 2048 && steps <= 10240 && doc["autoWaterEnabled"].is<bool>();
  // RTDB may return the schedules array as a JSON array (with null gaps) or a map with "0","1",... keys.
  auto addSlot = [&](JsonVariant s) {
    if (s.isNull()) return;
    int h = s["hour"] | -1, m = s["minute"] | -1;
    if (n >= MAX_SLOTS || h < 0 || h > 23 || m < 0 || m > 59) { ok = false; return; }
    for (int i = 0; i < n; i++) {
      if (parsed[i].hour == h && parsed[i].minute == m) { ok = false; return; }
    }
    parsed[n++] = {(uint8_t)h, (uint8_t)m, s["enabled"] | false};
  };
  JsonVariant raw = doc["schedules"];
  if (raw.is<JsonArray>()) for (JsonVariant s : raw.as<JsonArray>()) addSlot(s);
  else if (raw.is<JsonObject>()) for (JsonPair p : raw.as<JsonObject>()) addSlot(p.value());

  if (!ok || n < 1) {
    Serial.println("[CFG] Rejected desired_config (bounds check failed); not acknowledging");
    return;
  }

  memcpy(slots, parsed, sizeof(Slot) * n);
  slotCount = n;
  portionSteps = steps;
  prefs.putBytes("slots", slots, sizeof(Slot) * n);
  prefs.putUChar("slotCount", slotCount);
  prefs.putInt("portion", portionSteps);
  applyAutoWater(doc["autoWaterEnabled"].as<bool>());

  JsonDocument ack;
  ack["configSyncedAt"] = updatedAt;
  ack["rtcTimeIso"] = rtcIso();
  rtdbUpdate("/reported_state", ack);
  Serial.printf("[CFG] Synced %d slot(s), %d portion(s)\n", slotCount, portionCount());
}

// Runs each command channel once per commandId (persisted, so a reboot never replays a feed).
void handleCommands(const String &json) {
  JsonDocument doc;
  if (deserializeJson(doc, json) || !doc.is<JsonObject>()) return;

  for (Channel &ch : channels) {
    JsonObject c = doc[ch.key];
    String id = c["commandId"] | "";
    int64_t createdAt = c["createdAt"] | (int64_t)0;
    if (id.isEmpty() || id == ch.lastId || createdAt <= 0 || strcmp(c["type"] | "", ch.type) != 0) continue;

    ch.lastId = id;
    prefs.putString(ch.key, id);

    int64_t ageSec = (int64_t)time(nullptr) - createdAt / 1000;
    if (ageSec > COMMAND_EXPIRY_SEC) {
      reportCommand(id, "EXPIRED");
      continue;
    }
    if (strcmp(ch.type, "MANUAL_FEED") == 0) {
      Serial.println("\n[CMD] Manual feed from app...");
      runFeed("FEED_MANUAL", "Manual feed"); // contract has no BLOCKED status, so a lockout still reports EXECUTED
    } else if (strcmp(ch.type, "MANUAL_WATER") == 0 && waterIs("LOW")) {
      Serial.println("\n[CMD] Manual refill from app...");
      refillBowl();
    }
    reportCommand(id, "EXECUTED"); // after the log, so the app sees the final state
  }
}

// Fires each enabled schedule slot once in its local minute.
void checkSchedule() {
  if (!timeValid() || slotCount == 0) return;
  time_t now = time(nullptr);
  uint32_t minuteKey = now / 60;
  if (minuteKey == lastTriggeredMinute) return;

  struct tm t;
  localtime_r(&now, &t);
  for (int i = 0; i < slotCount; i++) {
    if (slots[i].enabled && slots[i].hour == t.tm_hour && slots[i].minute == t.tm_min) {
      lastTriggeredMinute = minuteKey;
      prefs.putULong("lastMin", lastTriggeredMinute);
      Serial.printf("\n[SCHED] %02d:%02d slot due\n", t.tm_hour, t.tm_min);
      runFeed("FEED_SCHEDULED", "Scheduled feed");
      return;
    }
  }
}

void printStatus() {
  float fillPct = (lastFoodLeftCm / CONTAINER_HEIGHT_CM) * 100.0f;
  if (fillPct > 100.0f) fillPct = 100.0f;

  Serial.print("Gap: ");
  Serial.print(lastAirGapCm, 1);
  Serial.print(" cm | Food Left: ");
  Serial.print(lastFoodLeftCm, 1);
  Serial.print(" cm (");
  Serial.print(fillPct, 0);
  Serial.print("%) | Closed: ");
  Serial.print(closedAngle);
  Serial.print(" deg | ");
  Serial.print(timeValid() ? rtcIso() : String("clock not set"));
  Serial.print(" | Slots: ");
  Serial.print(slotCount);
  Serial.print(app.ready() ? " | Cloud: online | " : " | Cloud: offline | ");

  if (!sensorOk) {
    Serial.println("STATUS: SENSOR ERROR (No valid echo - Dispense paused)");
  } else if (isLowFoodLocked) {
    Serial.println("STATUS: LOW (Food below 3.0 cm - Dispense Locked)");
  } else {
    Serial.println("STATUS: OK");
  }
<<<<<<< Updated upstream
  Serial.printf("Water ADC: %d | Low >= %d | Full <= %d | State: %s | Auto refill: %s\n",
                waterAdc, lowestLevelAdc, maximumLevelAdc, waterState, autoWaterEnabled ? "on" : "off");
=======
  Serial.printf("Water ADC: %d | Low <= %d | Full >= %d | State: %s\n",
                waterAdc, lowestLevelAdc, maximumLevelAdc, waterState);
>>>>>>> Stashed changes
}

void loadNvs() {
  prefs.begin("peeder", false);
  slotCount = prefs.getUChar("slotCount", 0);
  if (slotCount > MAX_SLOTS) slotCount = 0;
  if (slotCount) prefs.getBytes("slots", slots, sizeof(Slot) * slotCount);
  portionSteps = prefs.getInt("portion", STEPS_PER_PORTION);
  lastTriggeredMinute = prefs.getULong("lastMin", 0);
  for (Channel &ch : channels) ch.lastId = prefs.getString(ch.key, "");
  autoWaterEnabled = prefs.getBool("autoWater", false);
  if (prefs.getBool("fault", false)) waterState = "FAULT";
}

void connectCloud() {
  WiFi.mode(WIFI_STA);
  WiFi.setAutoReconnect(true);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  Serial.print("Connecting to Wi-Fi");
  unsigned long start = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - start < 15000) { // offline? keep feeding from NVS
    Serial.print('.');
    delay(300);
  }
  Serial.println(WiFi.status() == WL_CONNECTED ? " connected" : " not connected (will keep retrying)");

  configTzTime(TZ_INFO, "pool.ntp.org", "time.google.com");

  // shortcut: TLS certificates are not verified, pin the Google root CA if MITM on the LAN is a concern
  sslMain.setInsecure();
  sslCfg.setInsecure();
  sslCmd.setInsecure();

  initializeApp(aClient, app, getAuth(userAuth), onFirebase, "auth");
  app.getApp<RealtimeDatabase>(Database);
  Database.url(FIREBASE_DATABASE_URL);

  // Streams reconnect by themselves once auth succeeds or Wi-Fi comes back.
  cfgStream.setSSEFilters("get,put,patch,cancel,auth_revoked");
  cmdStream.setSSEFilters("get,put,patch,cancel,auth_revoked");
  Database.get(cfgStream, devPath("/desired_config"), onFirebase, true, "cfgStream");
  Database.get(cmdStream, devPath("/commands"), onFirebase, true, "cmdStream");
  // shortcut: FirebaseClient has no onDisconnect(); the app marks the feeder offline when lastSeenAt is >45 s old
}

void setup() {
  Serial.begin(115200);
  Serial.setTimeout(50);
  delay(300);

  pinMode(TRIG_PIN, OUTPUT);
  pinMode(ECHO_PIN, INPUT);

  ESP32PWM::allocateTimer(0);
  dispenserServo.setPeriodHertz(50);
  dispenserServo.attach(SERVO_PIN, 500, 2400);
  dispenserServo.write(closedAngle);
  delay(400);

  loadNvs();
  pinMode(WATER_SENSOR_PIN, INPUT);
  analogReadResolution(12);
<<<<<<< Updated upstream
  valveStepper.setSpeed(MOTOR_SPEED_RPM);
  closeValve(); // no-op unless power was lost while the valve was open
=======
  analogSetPinAttenuation(WATER_SENSOR_PIN, ADC_11db); // full 0-3.3 V range
>>>>>>> Stashed changes
  Serial.println("\n=== PEEDER FEEDER (16.0 cm Container | < 3.0 cm Low Threshold) ===");
  Serial.printf("Device: %s | Saved slots: %d | Portion: %d\n", DEVICE_ID, slotCount, portionCount());
  Serial.println("Food:  'T' = Test Dispense | 'S' = Status | 'C0'-'C90' = Set Closed Angle | '+' / '-' = Nudge 2 deg");
  Serial.println("Water: 'O' = Refill | 'C' = Close/Stop | 'L' = Set Dry | 'M' = Set Soaked | 'W+' / 'W-' = Valve travel");
  connectCloud();
}

void loop() {
  app.loop();

  // Serial commands for testing and gate calibration
  if (Serial.available() > 0) {
    String input = Serial.readStringUntil('\n');
    input.trim();
    input.toUpperCase();

    int newAngle = -1;
    if (input == "T") {
      Serial.println("\n[CMD] Manual test dispense requested...");
      if (canDispense()) dispensePortion();
      else Serial.println(">> BLOCKED: STATUS: LOW or SENSOR ERROR (Cannot dispense)");
    } else if (input == "S") {
      lastStatusMs = 0; // Force immediate status print
    } else if (input == "O") {
      refillBowl();
    } else if (input == "C") {
      closeValve();
    } else if (input == "L") {
      lowestLevelAdc = waterAdc;
      Serial.printf(">> LOWEST (Dry) = %d\n", lowestLevelAdc);
    } else if (input == "M") {
      maximumLevelAdc = waterAdc;
      Serial.printf(">> MAXIMUM (Soaked) = %d\n", maximumLevelAdc);
    } else if (input == "W+" || input == "W-") {
      travelSteps = constrain(travelSteps + (input == "W+" ? 64 : -64), 64, 2048);
      Serial.printf(">> Travel steps = %d\n", travelSteps);
    } else if (input == "+") {
      newAngle = closedAngle + 2;
    } else if (input == "-") {
      newAngle = max(0, closedAngle - 2);
    } else if (input.startsWith("C") && input.length() > 1) {
      newAngle = max(0L, input.substring(1).toInt());
    }
    if (newAngle >= 0) {
      closedAngle = constrain(newAngle, 0, OPEN_ANGLE - 10);
      dispenserServo.write(closedAngle);
      Serial.printf(">> Closed angle: %d deg (update 'closedAngle' at top of code to keep after reboot)\n", closedAngle);
    }
  }

  // 3. Measure food level and update debounced LOW state
  float airGapCm = readMedianDistanceCm();
  if (airGapCm < 0) {
    sensorOk = false;
  } else {
    sensorOk = true;
    lastAirGapCm = airGapCm;
    lastFoodLeftCm = max(0.0f, CONTAINER_HEIGHT_CM - airGapCm);

    bool wasLocked = isLowFoodLocked;
    if (lastFoodLeftCm < LOW_FOOD_THRESHOLD_CM) {
      if (lowFoodConfirmCount < LOW_CONFIRM_REQ) lowFoodConfirmCount++;
      if (lowFoodConfirmCount >= LOW_CONFIRM_REQ) isLowFoodLocked = true;
    } else {
      lowFoodConfirmCount = 0;
      isLowFoodLocked = false;
    }
    if (isLowFoodLocked != wasLocked) {
      forceTelemetry = true;
      if (isLowFoodLocked) writeLog("ALERT_LOW_FOOD", "Food below 3.0 cm - dispensing locked");
    }
  }

  checkWater();

  // 4. Print periodic status every 2 seconds (or immediately on 'S' command)
  if (millis() - lastStatusMs >= 2000) {
    printStatus();
    lastStatusMs = millis();
  }

  // 5. Sync with the app: fetch changed config/commands, then act on them here (not in callbacks)
  if (app.ready()) {
    static bool clearedBusy = false; // a reboot mid-feed or mid-refill would otherwise leave the app locked
    if (!clearedBusy) { setMotorBusy(false); clearedBusy = true; }
    if (configDirty) {
      configDirty = false;
      Database.get(aClient, devPath("/desired_config"), onFirebase, false, "cfgGet");
    }
    if (commandsDirty && timeValid()) { // command expiry needs the real clock
      commandsDirty = false;
      Database.get(aClient, devPath("/commands"), onFirebase, false, "cmdGet");
    }
    if (forceTelemetry || millis() - lastTelemetryMs >= HEARTBEAT_MS) {
      forceTelemetry = false;
      lastTelemetryMs = millis();
      publishTelemetry();
    }
  }
  if (hasPendingConfig) {
    hasPendingConfig = false;
    applyConfig(pendingConfig);
  }
  if (hasPendingCommands) {
    hasPendingCommands = false;
    handleCommands(pendingCommands);
  }

  // 6. Scheduled feeding from the app's schedule (saved in NVS, so it keeps working offline)
  checkSchedule();

  delay(100);
}
