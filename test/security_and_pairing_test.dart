import 'package:flutter_test/flutter_test.dart';
import 'package:iphonebridge/core/security/crypto_service.dart';
import 'package:iphonebridge/data/models/bridge_message.dart';
import 'package:iphonebridge/data/models/pairing_config.dart';

void main() {
  group('Security & Pairing', () {
    test('generates unique high-entropy pairing tokens', () {
      final crypto = CryptoService();
      final t1 = crypto.generateSecureToken();
      final t2 = crypto.generateSecureToken();
      expect(t1.length, greaterThanOrEqualTo(40));
      expect(t1, isNot(equals(t2)));
    });

    test('signs and verifies BridgeMessage and rejects tampering', () {
      final crypto = CryptoService();
      const token = 'super-secret-pairing-token';
      final msg = BridgeMessage.signed(
        id: 'msg-1',
        type: BridgeMessageType.testMessage,
        senderDeviceId: 'iphone-11-pro-max',
        secretToken: token,
        crypto: crypto,
        payload: {'text': 'Hello Samsung'},
      );

      expect(msg.verify(secretToken: token, crypto: crypto), isTrue);
      expect(msg.verify(secretToken: 'wrong-token', crypto: crypto), isFalse);

      final tampered = BridgeMessage(
        id: msg.id,
        type: msg.type,
        timestampMs: msg.timestampMs,
        nonce: msg.nonce,
        senderDeviceId: msg.senderDeviceId,
        payload: const {'text': 'Tampered'},
        signature: msg.signature,
      );
      expect(tampered.verify(secretToken: token, crypto: crypto), isFalse);
    });

    test('ReplayProtector blocks duplicate nonces and stale timestamps', () {
      final protector = ReplayProtector(windowMs: 60000);
      const now = 1700000000000;

      expect(
        protector.validateAndRecord(
          messageId: 'm1',
          nonce: 'n1',
          timestampMs: now,
          nowMs: now,
        ),
        isTrue,
      );
      // Replay of same messageId + nonce must fail.
      expect(
        protector.validateAndRecord(
          messageId: 'm1',
          nonce: 'n1',
          timestampMs: now,
          nowMs: now + 1000,
        ),
        isFalse,
      );
      // Stale timestamp outside 60s window must fail.
      expect(
        protector.validateAndRecord(
          messageId: 'm2',
          nonce: 'n2',
          timestampMs: now - 120000,
          nowMs: now,
        ),
        isFalse,
      );
    });

    test('PairingConfig serializes to QR JSON and parses back', () {
      const config = PairingConfig(
        pairId: 'pair-123',
        primaryDeviceId: 'samsung-a20',
        primaryDeviceName: 'Samsung Galaxy A20',
        hostIp: '192.168.180.42',
        port: 8765,
        pairingToken: 'tok_abc123',
        protocolVersion: '1.0.0',
        createdAtMs: 1700000000000,
      );

      final qr = config.toQrString();
      final decoded = PairingConfig.fromQrString(qr);

      expect(decoded.pairId, config.pairId);
      expect(decoded.hostIp, '192.168.180.42');
      expect(decoded.port, 8765);
      expect(decoded.pairingToken, 'tok_abc123');
      expect(decoded.wsUrl, 'ws://192.168.180.42:8765/ws');
    });
  });
}
