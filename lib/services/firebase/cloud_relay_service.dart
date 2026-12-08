import '../../data/models/bridge_message.dart';
import '../../data/models/pairing_config.dart';

/// Phase 3: Optional Cloud Relay & Push Wakeup architecture interface.
///
/// Local WebSocket over the Samsung hotspot is always the primary transport.
/// When devices are on different networks or iOS is suspended, this layer:
/// 1. Sends an FCM/APNs wake-up push notification (not a continuous socket).
/// 2. Optionally relays encrypted envelopes over WSS when remote mode is enabled.
abstract class CloudRelayService {
  bool get isConfigured;
  Future<void> initialize();
  Future<void> registerDeviceToken({
    required PairingConfig config,
    required String pushToken,
  });
  Future<void> sendWakeupPush({
    required String targetDeviceId,
    required String eventType,
  });
  Future<void> relayEncryptedEnvelope(BridgeMessage message);
}

/// Default local-first implementation when Firebase is not configured.
class LocalOnlyCloudRelayStub implements CloudRelayService {
  @override
  bool get isConfigured => false;

  @override
  Future<void> initialize() async {
    // No-op: local hotspot WebSocket is active without cloud credentials.
  }

  @override
  Future<void> registerDeviceToken({
    required PairingConfig config,
    required String pushToken,
  }) async {
    // Future: Store APNs/FCM token in Firestore under pairs/{pairId}/devices.
  }

  @override
  Future<void> sendWakeupPush({
    required String targetDeviceId,
    required String eventType,
  }) async {
    // Future: Trigger Cloud Function -> FCM/APNs wakeup push when iOS is suspended.
  }

  @override
  Future<void> relayEncryptedEnvelope(BridgeMessage message) async {
    // Future: Forward HMAC-signed payload over WSS relay (wss://relay.example.com).
  }
}
