import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:iphonebridge/data/models/bridge_message.dart';
import 'package:iphonebridge/data/models/call_event_model.dart';
import 'package:iphonebridge/data/models/pairing_config.dart';
import 'package:iphonebridge/data/models/sms_message_model.dart';
import 'package:iphonebridge/services/websocket/bridge_ws_client.dart';
import 'package:iphonebridge/services/websocket/bridge_ws_server.dart';

void main() {
  group('WebSocket Milestone 1 & Sync', () {
    late BridgeWebSocketServer server;
    late BridgeWebSocketClient client;

    setUp(() {
      server = BridgeWebSocketServer();
      client = BridgeWebSocketClient();
    });

    tearDown(() async {
      await client.disconnect();
      await server.stop();
    });

    test('authenticates, exchanges Milestone 1 test message & response, and syncs SMS/Call', () async {
      const baseConfig = PairingConfig(
        pairId: 'pair-test-1',
        primaryDeviceId: 'samsung-a20',
        primaryDeviceName: 'Samsung Galaxy A20',
        hostIp: '127.0.0.1',
        port: 0,
        pairingToken: 'secure-test-token-12345',
        protocolVersion: '1.0.0',
        createdAtMs: 1700000000000,
      );

      final port = await server.start(config: baseConfig, port: 0);
      final liveConfig = baseConfig.copyWith(port: port);

      final connectedCompleter = Completer<void>();
      final subState = client.stateStream.listen((state) {
        if (state == ClientConnectionState.connected && !connectedCompleter.isCompleted) {
          connectedCompleter.complete();
        }
      });

      final clientResponses = <BridgeMessage>[];
      final subIncoming = client.incomingMessages.listen(clientResponses.add);

      await client.connect(config: liveConfig, localDeviceId: 'iphone-11-pro-max');
      await connectedCompleter.future.timeout(const Duration(seconds: 5));

      expect(server.hasAuthenticatedClient, isTrue);

      // Milestone 1: iPhone sends test message -> Samsung receives & responds -> iPhone receives.
      final acked = await client.sendMessage(
        type: BridgeMessageType.testMessage,
        payload: {'text': 'Ping from iPhone'},
      );
      expect(acked, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(
        clientResponses.any((m) =>
            m.type == BridgeMessageType.testResponse &&
            (m.payload['text']?.toString().contains('Ping from iPhone') ?? false)),
        isTrue,
      );

      // Forward SMS & Call event from Primary to Companion.
      final sms = SmsMessageModel(
        id: 'sms-1',
        senderAddress: '+201001234567',
        body: 'Test OTP 998877',
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      );
      final call = CallEventModel(
        id: 'call-1',
        callerNumber: '+201112223334',
        state: CallStateType.ringing,
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      );

      expect(await server.sendMessage(type: BridgeMessageType.smsReceived, payload: sms.toJson()), isTrue);
      expect(await server.sendMessage(type: BridgeMessageType.callEvent, payload: call.toJson()), isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(clientResponses.any((m) => m.type == BridgeMessageType.smsReceived), isTrue);
      expect(clientResponses.any((m) => m.type == BridgeMessageType.callEvent), isTrue);

      await subState.cancel();
      await subIncoming.cancel();
    });

    test('rejects client with wrong pairing token', () async {
      const serverConfig = PairingConfig(
        pairId: 'pair-test-2',
        primaryDeviceId: 'samsung-a20',
        primaryDeviceName: 'Samsung Galaxy A20',
        hostIp: '127.0.0.1',
        port: 0,
        pairingToken: 'correct-token',
        protocolVersion: '1.0.0',
        createdAtMs: 1700000000000,
      );

      final port = await server.start(config: serverConfig, port: 0);
      final wrongConfig = PairingConfig(
        pairId: 'pair-test-2',
        primaryDeviceId: 'samsung-a20',
        primaryDeviceName: 'Samsung Galaxy A20',
        hostIp: '127.0.0.1',
        port: port,
        pairingToken: 'wrong-token',
        protocolVersion: '1.0.0',
        createdAtMs: 1700000000000,
      );

      await client.connect(config: wrongConfig, localDeviceId: 'iphone-11-pro-max');
      await Future<void>.delayed(const Duration(milliseconds: 250));

      expect(server.hasAuthenticatedClient, isFalse);
      expect(client.state, ClientConnectionState.disconnected);
    });
  });
}
