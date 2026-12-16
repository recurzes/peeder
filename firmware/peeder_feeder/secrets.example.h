// Copy this file to secrets.h (gitignored) and fill in real values.
#pragma once

#define WIFI_SSID "REPLACE_WITH_WIFI_SSID"
#define WIFI_PASSWORD "REPLACE_WITH_WIFI_PASSWORD"

// Firebase console > Project settings > General (Web API key) and Realtime Database URL.
#define FIREBASE_API_KEY "REPLACE_WITH_WEB_API_KEY"
#define FIREBASE_DATABASE_URL "https://REPLACE_WITH_PROJECT-default-rtdb.asia-southeast1.firebasedatabase.app"

// The dedicated device account whose UID is in /devices/{DEVICE_ID}/meta/deviceUid.
#define DEVICE_EMAIL "device-001@peeder.test"
#define DEVICE_PASSWORD "REPLACE_WITH_DEVICE_PASSWORD"
#define DEVICE_ID "feeder-001"

// POSIX timezone used for the feeding schedule. "PHT-8" = UTC+8 (Philippines).
#define TZ_INFO "PHT-8"
