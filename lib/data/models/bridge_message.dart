import 'dart:convert';
import '../../core/security/crypto_service.dart';

/// Supported WebSocket protocol message types.
enum BridgeMessageType {
  authHello('auth_hello'),
  authOk('auth_ok'),
  authError('auth_error'),
  ping('ping'),
  pong('pong'),
  testMessage('test_message'),
  testResponse('test_response'),
  ack('ack'),
  smsReceived('sms_received'),
  smsHistorySync('sms_history_sync'),
  callEvent('call_event'),
  statusUpdate('status_update'),
  unpair('unpair');

  final String wireName;
  const BridgeMessageType(this.wireName);

  static BridgeMessageType fromWire(String value) {
    return BridgeMessageType.values.firstWhere(
      (t) => t.wireName == value,
      orElse: () => throw FormatException('Unknown message type: $value'),
    );
  }
}

/// Authenticated, replay-protected protocol envelope exchanged over WebSocket.
class BridgeMessage {
  final String id;
  final BridgeMessageType type;
  final int timestampMs;
  final String nonce;
  final String senderDeviceId;
  final Map<String, dynamic> payload;
  final String signature;

  const BridgeMessage({
    required this.id,
    required this.type,
    required this.timestampMs,
    required this.nonce,
    required this.senderDeviceId,
    required this.payload,
    required this.signature,
  });

  /// Creates and signs a new BridgeMessage using HMAC-SHA256.
  factory BridgeMessage.signed({
    required String id,
    required BridgeMessageType type,
    required String senderDeviceId,
    required String secretToken,
    required CryptoService crypto,
    Map<String, dynamic> payload = const {},
    int? timestampMs,
    String? nonce,
  }) {
    final ts = timestampMs ?? DateTime.now().millisecondsSinceEpoch;
    final n = nonce ?? crypto.generateNonce();
    final bodyJson = jsonEncode(payload);
    final sig = crypto.signPayload(
      secretToken: secretToken,
      messageId: id,
      type: type.wireName,
      timestampMs: ts,
      nonce: n,
      bodyJson: bodyJson,
    );
    return BridgeMessage(
      id: id,
      type: type,
      timestampMs: ts,
      nonce: n,
      senderDeviceId: senderDeviceId,
      payload: payload,
      signature: sig,
    );
  }

  bool verify({
    required String secretToken,
    required CryptoService crypto,
  }) {
    return crypto.verifySignature(
      secretToken: secretToken,
      messageId: id,
      type: type.wireName,
      timestampMs: timestampMs,
      nonce: nonce,
      bodyJson: jsonEncode(payload),
      providedSignature: signature,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.wireName,
        'ts': timestampMs,
        'nonce': nonce,
        'senderDeviceId': senderDeviceId,
        'payload': payload,
        'sig': signature,
      };

  String toWireJson() => jsonEncode(toJson());

  factory BridgeMessage.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString();
    final typeStr = (json['type'] ?? '').toString();
    final ts = (json['ts'] as num?)?.toInt();
    final nonce = (json['nonce'] ?? '').toString();
    final sender = (json['senderDeviceId'] ?? '').toString();
    final sig = (json['sig'] ?? '').toString();
    final payloadRaw = json['payload'];

    if (id.isEmpty || typeStr.isEmpty || ts == null || nonce.isEmpty || sender.isEmpty || sig.isEmpty) {
      throw const FormatException('Malformed BridgeMessage: missing required envelope fields.');
    }

    return BridgeMessage(
      id: id,
      type: BridgeMessageType.fromWire(typeStr),
      timestampMs: ts,
      nonce: nonce,
      senderDeviceId: sender,
      payload: payloadRaw is Map<String, dynamic>
          ? payloadRaw
          : (payloadRaw is Map ? Map<String, dynamic>.from(payloadRaw) : <String, dynamic>{}),
      signature: sig,
    );
  }

  factory BridgeMessage.fromWireJson(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('BridgeMessage wire frame must be a JSON object.');
    }
    return BridgeMessage.fromJson(decoded);
  }
}
