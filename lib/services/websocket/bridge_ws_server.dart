import 'dart:async';
import 'dart:io';
import 'package:uuid/uuid.dart';
import '../../core/constants/app_constants.dart';
import '../../core/security/crypto_service.dart';
import '../../core/utils/diagnostic_logger.dart';
import '../../data/models/bridge_message.dart';
import '../../data/models/pairing_config.dart';

/// Local WebSocket server running on the Primary Android device.
class BridgeWebSocketServer {
  final CryptoService _crypto;
  final ReplayProtector _replayProtector;
  final DiagnosticLogger _logger;
  final Uuid _uuid = const Uuid();

  HttpServer? _httpServer;
  WebSocket? _activeClient;
  bool _clientAuthenticated = false;
  PairingConfig? _pairingConfig;
  int _boundPort = AppConstants.defaultWsPort;

  final StreamController<BridgeMessage> _incomingController =
      StreamController<BridgeMessage>.broadcast();
  final StreamController<bool> _clientConnectionController =
      StreamController<bool>.broadcast();

  Stream<BridgeMessage> get incomingMessages => _incomingController.stream;
  Stream<bool> get clientConnectedStream => _clientConnectionController.stream;

  bool get isRunning => _httpServer != null;
  bool get hasAuthenticatedClient =>
      _activeClient != null && _clientAuthenticated;
  int get boundPort => _boundPort;

  BridgeWebSocketServer({
    CryptoService? crypto,
    ReplayProtector? replayProtector,
    DiagnosticLogger? logger,
  })  : _crypto = crypto ?? CryptoService(),
        _replayProtector = replayProtector ?? ReplayProtector(),
        _logger = logger ?? DiagnosticLogger();

  void updatePairingConfig(PairingConfig? config) {
    _pairingConfig = config;
  }

  /// Starts the HTTP/WebSocket server on [port] (pass 0 in tests for ephemeral port).
  Future<int> start({
    required PairingConfig config,
    int port = AppConstants.defaultWsPort,
  }) async {
    await stop();
    _pairingConfig = config;
    _replayProtector.clear();

    _httpServer = await HttpServer.bind(InternetAddress.anyIPv4, port);
    _boundPort = _httpServer!.port;
    _logger.info('WS-Server', 'Listening on 0.0.0.0:$_boundPort');

    _httpServer!.listen(
      _handleHttpRequest,
      onError: (Object err) {
        _logger.error('WS-Server', 'Server socket error: $err');
      },
    );

    return _boundPort;
  }

  Future<void> _handleHttpRequest(HttpRequest request) async {
    if (request.uri.path == '/health') {
      request.response
        ..statusCode = HttpStatus.ok
        ..write('PhoneBridge OK')
        ..close();
      return;
    }

    if (WebSocketTransformer.isUpgradeRequest(request)) {
      final socket = await WebSocketTransformer.upgrade(request);
      _attachClient(socket);
    } else {
      request.response
        ..statusCode = HttpStatus.notFound
        ..close();
    }
  }

  void _attachClient(WebSocket socket) {
    // Replace any stale previous client socket.
    _activeClient?.close(WebSocketStatus.normalClosure, 'Replaced by new session');
    _activeClient = socket;
    _clientAuthenticated = false;
    _logger.info('WS-Server', 'Client socket connected, awaiting auth_hello');

    socket.listen(
      (dynamic raw) => _handleRawFrame(socket, raw),
      onDone: () {
        if (_activeClient == socket) {
          _activeClient = null;
          _clientAuthenticated = false;
          _clientConnectionController.add(false);
          _logger.warn('WS-Server', 'Client disconnected');
        }
      },
      onError: (Object err) {
        _logger.error('WS-Server', 'Client stream error: $err');
      },
    );
  }

  Future<void> _handleRawFrame(WebSocket socket, dynamic raw) async {
    final config = _pairingConfig;
    if (config == null) {
      await socket.close(WebSocketStatus.policyViolation, 'Server not paired');
      return;
    }

    BridgeMessage msg;
    try {
      msg = BridgeMessage.fromWireJson(raw.toString());
    } catch (e) {
      _logger.warn('WS-Server', 'Dropped malformed frame');
      return;
    }

    final validSig = msg.verify(secretToken: config.pairingToken, crypto: _crypto);
    final validReplay = _replayProtector.validateAndRecord(
      messageId: msg.id,
      nonce: msg.nonce,
      timestampMs: msg.timestampMs,
    );

    if (!validSig || !validReplay) {
      _logger.warn('WS-Server', 'Rejected frame (${msg.type.wireName}): invalid signature or replay');
      if (msg.type == BridgeMessageType.authHello) {
        final errReply = BridgeMessage.signed(
          id: _uuid.v4(),
          type: BridgeMessageType.authError,
          senderDeviceId: config.primaryDeviceId,
          secretToken: config.pairingToken,
          crypto: _crypto,
          payload: {'reason': !validSig ? 'INVALID_SIGNATURE' : 'REPLAY_DETECTED'},
        );
        socket.add(errReply.toWireJson());
        await socket.close(WebSocketStatus.policyViolation, 'Auth failed');
      }
      return;
    }

    if (msg.type == BridgeMessageType.authHello) {
      final pairId = msg.payload['pairId']?.toString();
      if (pairId != config.pairId) {
        _logger.warn('WS-Server', 'Rejected auth_hello: pairId mismatch');
        await socket.close(WebSocketStatus.policyViolation, 'Pair ID mismatch');
        return;
      }
      _clientAuthenticated = true;
      _clientConnectionController.add(true);
      _logger.info('WS-Server', 'Companion authenticated (${msg.senderDeviceId})');

      final okReply = BridgeMessage.signed(
        id: _uuid.v4(),
        type: BridgeMessageType.authOk,
        senderDeviceId: config.primaryDeviceId,
        secretToken: config.pairingToken,
        crypto: _crypto,
        payload: {
          'pairId': config.pairId,
          'primaryDeviceName': config.primaryDeviceName,
          'protocolVersion': AppConstants.protocolVersion,
        },
      );
      socket.add(okReply.toWireJson());
      return;
    }

    if (!_clientAuthenticated) {
      _logger.warn('WS-Server', 'Dropped unauthenticated ${msg.type.wireName}');
      return;
    }

    if (msg.type == BridgeMessageType.ping) {
      final pong = BridgeMessage.signed(
        id: _uuid.v4(),
        type: BridgeMessageType.pong,
        senderDeviceId: config.primaryDeviceId,
        secretToken: config.pairingToken,
        crypto: _crypto,
        payload: {'echoId': msg.id},
      );
      socket.add(pong.toWireJson());
      return;
    }

    // Send delivery acknowledgement for data messages.
    if (msg.type != BridgeMessageType.ack && msg.type != BridgeMessageType.pong) {
      final ack = BridgeMessage.signed(
        id: _uuid.v4(),
        type: BridgeMessageType.ack,
        senderDeviceId: config.primaryDeviceId,
        secretToken: config.pairingToken,
        crypto: _crypto,
        payload: {'ackForId': msg.id},
      );
      socket.add(ack.toWireJson());
    }

    _incomingController.add(msg);

    // Milestone 1: automatically respond to test_message with test_response.
    if (msg.type == BridgeMessageType.testMessage) {
      final text = msg.payload['text']?.toString() ?? 'ping';
      await sendMessage(
        type: BridgeMessageType.testResponse,
        payload: {
          'replyToId': msg.id,
          'text': 'Samsung received: "$text"',
          'deviceName': config.primaryDeviceName,
        },
      );
    }
  }

  /// Sends a signed message to the connected & authenticated Companion client.
  Future<bool> sendMessage({
    required BridgeMessageType type,
    required Map<String, dynamic> payload,
    String? customId,
  }) async {
    final config = _pairingConfig;
    final client = _activeClient;
    if (config == null || client == null || !_clientAuthenticated) {
      return false;
    }

    final msg = BridgeMessage.signed(
      id: customId ?? _uuid.v4(),
      type: type,
      senderDeviceId: config.primaryDeviceId,
      secretToken: config.pairingToken,
      crypto: _crypto,
      payload: payload,
    );

    client.add(msg.toWireJson());
    return true;
  }

  Future<void> stop() async {
    _clientAuthenticated = false;
    await _activeClient?.close(WebSocketStatus.goingAway, 'Server stopped');
    _activeClient = null;
    await _httpServer?.close(force: true);
    _httpServer = null;
    _clientConnectionController.add(false);
    _logger.info('WS-Server', 'Server stopped');
  }

  void dispose() {
    stop();
    _incomingController.close();
    _clientConnectionController.close();
  }
}
