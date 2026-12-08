# Architecture, Permissions, Security & Voice Calling Analysis

## 1. Android Permissions & Play Store Restrictions
- **Declared Permissions**: `RECEIVE_SMS`, `READ_SMS`, `READ_PHONE_STATE`, `READ_CALL_LOG`, `FOREGROUND_SERVICE`, `POST_NOTIFICATIONS`, `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`, `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `CAMERA`.
- **Google Play Policy**: Google Play restricts `READ_SMS`, `RECEIVE_SMS`, and `READ_CALL_LOG` to apps that are the user's default SMS or Phone handler (or approved companion/accessibility categories). For personal sideloaded use via ADB/APK, Android 11 allows granting these runtime permissions normally, provided the user gives explicit consent in the app.
- **Android 11 Background Execution**: Android 11 aggressively throttles background sockets. Phone Bridge uses `BridgeForegroundService` (`dataSync`) with a persistent notification while the server is active, plus a Settings shortcut to request battery optimization exemption. Even with a foreground service, OEMs (Samsung One UI) may restrict background network if battery saver is active.

## 2. iOS Permissions & Background Execution
- **Local Network Privacy (`NSLocalNetworkUsageDescription`)**: Required on iOS 14+ to connect to the Samsung hotspot WebSocket server.
- **Background Suspension**: iOS suspends background WebSocket connections shortly after the app leaves the foreground. Phone Bridge does **not** rely on an always-running iOS background socket; it reconnects automatically in `AppLifecycleListener.onResume` and uses `CloudRelayService` (APNs/FCM) for future wake-up notifications when suspended.
- **SMS & CallKit Boundaries**:
  - Third-party iOS apps cannot write into Apple's Messages database or auto-inject OTPs into iOS system autofill. Synced SMS messages are displayed strictly inside Phone Bridge.
  - `CallKit` is reserved for legitimate VoIP calls managed by the app. Phone Bridge does **not** use CallKit to pretend to answer or control ordinary cellular calls occurring on the Android device.

## 3. Security Notes (Local Dev vs Production)
- **Current Local Hotspot Transport**: Uses `ws://` (`android:usesCleartextTraffic="true"` and iOS `NSAllowsLocalNetworking`) over the private Samsung hotspot subnet, authenticated with a 256-bit random pairing token, HMAC-SHA256 frame signatures, and a 5-minute nonce+timestamp replay window.
- **Production / Remote Requirement**: Before enabling remote relay over the internet, replace `ws://` with `wss://` (TLS 1.2/1.3) and remove `usesCleartextTraffic="true"` from `AndroidManifest.xml`.
- **Logging**: `DiagnosticLogger` logs only message IDs, event types, and connection state — never SMS bodies or full phone numbers.

## 4. Phase 6: Voice Calling Architecture Evaluation
It is critical to distinguish four separate concepts:

1. **Forwarding Call Notifications (Implemented)**:
   - Android `PhoneStateListener` detects `RINGING` / `OFFHOOK` / `IDLE` (`missed`) and sends an alert to the iPhone.
2. **Answering an Ordinary Cellular Call Remotely (Blocked by Android/Hardware)**:
   - Standard Android 11 APIs (`TelecomManager` / `InCallService`) do **not** allow third-party apps to capture or inject live cellular uplink/downlink audio streams into a third-party socket (especially on non-rooted Samsung Galaxy A20 hardware). Any UI claiming to directly bridge GSM voice audio over WebSocket would be fake.
3. **Creating a New VoIP Call (WebRTC / SIP)**:
   - Legitimate when both devices join a WebRTC/SIP audio session over IP, but that is an internet/IP call — it does not use the Samsung's Egyptian cellular SIM voice channel unless bridged by a carrier/SIP-PSTN trunk.
4. **Carrier Call Forwarding / SIP-PSTN Gateway (Legitimate Alternative)**:
   - **GSM Call Forwarding**: Using carrier USSD codes (`*21*<number>#` / `*67*<number>#`) to forward unanswered/all cellular calls to a VoIP/SIP DID number registered on the iPhone (e.g., via a SIP client or CallKit-backed VoIP account).
   - **SIP/PSTN Gateway**: Where legally permitted, routing through an authorized SIP trunk or VoIP provider rather than attempting to tap Android's cellular audioHAL.
