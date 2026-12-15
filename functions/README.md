# Peeder Cloud Functions (`functions/`)

Firebase Cloud Functions (2nd gen) for Peeder V1 edge-triggered FCM push notifications (`LOW_FOOD`, `TILT`, `WATER_FAULT`) with an atomic 15-minute cooldown stored under `/alert_cooldowns/{deviceId}/{alertType}`.

## Prerequisites (Spec 38)

1. Upgrade your Firebase project to the **Blaze** pay-as-you-go plan in Firebase Console.
2. Configure a Google Cloud Billing **Budget Alert** (e.g., \$5/month with 50% / 90% / 100% email notifications).
3. Ensure `PEEDER_RTDB_REGION` matches your Realtime Database region (defaults to `asia-southeast1`).

## Local Tests

Unit tests use Node's built-in test runner and require zero external credentials:

```bash
cd functions
npm test
```

## Deploy

```bash
cd functions
npm install
cd ..
firebase use --add            # select your Firebase project once
firebase deploy --only functions
```

If your RTDB instance is in a region other than `asia-southeast1`, export `PEEDER_RTDB_REGION=<your-region>` (and optionally `PEEDER_RTDB_INSTANCE=<instance-name>`) before deploying.
