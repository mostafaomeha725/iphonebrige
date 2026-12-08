import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:uuid/uuid.dart';
import '../../core/constants/app_constants.dart';
import '../../core/security/crypto_service.dart';
import '../../core/utils/diagnostic_logger.dart';
import '../../data/models/bridge_message.dart';
import '../../data/models/pairing_config.dart';

enum ClientConnectionState {
  disconnected,
  connecting,
  authenticating,
  connected,
}

/// WebSocket client running on the Companion iOS device (with heartbeat & auto-reconnect).
class BridgeWebSocketClient {
  final CryptoService _crypto;
  final ReplayProtector _replayProtector;
  final DiagnosticLogger _logger;
  final Uuid _uuid = const Uuid();

  WebSocket? _socket;
  PairingConfig? _config;
  String _localDeviceId = 'companion-ios';
  ClientConnectionState _state = ClientConnectionState.disconnected;

  bool _manualDisconnect = false;
  int _reconnectAttempt = 0;
  Timer? _reconnectTimer;
  Timer? _heartbeatTimer;
  DateTime? _lastPongOrTrafficAt;

  final Map<String, Completer<bool>> _pendingAcks = {};

  final StreamController<ClientConnectionState> _stateController =
      StreamController<ClientConnectionState>.broadcast();
  final StreamController<BridgeMessage> _incomingController =
      StreamController<BridgeMessage>.broadcast();

  Stream<ClientConnectionState> get stateStream => _stateController.stream;
  Stream<BridgeMessage> get incomingMessages => _incomingController.stream;
  ClientConnectionState get state => _state;

  BridgeWebSocketClient({
    CryptoService? crypto,
    ReplayProtector? replayProtector,
    DiagnosticLogger? logger,
  })  : _crypto = crypto ?? CryptoService(),
        _replayProtector = replayProtector ?? ReplayProtector(),
        _logger = logger ?? DiagnosticLogger();

  void _setState(ClientConnectionState next) {
    if (_state != next) {
      _state = next;
      _stateController.add(next);
    }
  }

  /// Connects to the Primary Android WebSocket server and authenticates.
  Future<void> connect({
    required PairingConfig config,
    required String localDeviceId,
  }) async {
    _config = config;
    _localDeviceId = localDeviceId;
    _manualDisconnect = false;
    _reconnectTimer?.cancel();
    await _connectInternal();
  }

  Future<void> _connectInternal() async {
    final config = _config;
    if (config == null || _manualDisconnect) return;

    _cleanupSocket();
    _replayProtector.clear();
    _setState(ClientConnectionState.connecting);
    _logger.info('WS-Client', 'Connecting to ${config.wsUrl}');

    try {
      final socket = await WebSocket.connect(config.wsUrl).timeout(
        const Duration(seconds: 8),
      );
      _socket = socket;
      _lastPongOrTrafficAt = DateTime.now();
      _setState(ClientConnectionState.authenticating);

      socket.listen(
        _handleFrame,
        onDone: () {
          _logger.warn('WS-Client', 'Connection closed');
          _handleDisconnect();
        },
        onError: (Object err) {
          _logger.error('WS-Client', 'Socket error: $err');
          _handleDisconnect();
        },
      );

      // Send signed auth_hello immediately.
      final hello = BridgeMessage.signed(
        id: _uuid.v4(),
        type: BridgeMessageType.authHello,
        senderDeviceId: _localDeviceId,
        secretToken: config.pairingToken,
        crypto: _crypto,
        payload: {
          'pairId': config.pairId,
          'protocolVersion': AppConstants.protocolVersion,
        },
      );
      socket.add(hello.toWireJson());
    } catch (e) {
      _logger.error('WS-Client', 'Connect failed: $e');
      _handleDisconnect();
    }
  }

  void _handleFrame(dynamic raw) {
    final config = _config;
    if (config == null) return;
    _lastPongOrTrafficAt = DateTime.now();

    BridgeMessage msg;
    try {
      msg = BridgeMessage.fromWireJson(raw.toString());
    } catch (_) {
      _logger.warn('WS-Client', 'Dropped malformed frame');
      return;
    }

    final validSig = msg.verify(secretToken: config.pairingToken, crypto: _crypto);
    final validReplay = _replayProtector.validateAndRecord(
      messageId: msg.id,
      nonce: msg.nonce,
      timestampMs: msg.timestampMs,
    );

    if (!validSig || !validReplay) {
      _logger.warn('WS-Client', 'Rejected invalid or replayed frame (${msg.type.wireName})');
      return;
    }

    if (msg.type == BridgeMessageType.authOk) {
      _reconnectAttempt = 0;
      _setState(ClientConnectionState.connected);
      _startHeartbeat();
      _logger.info('WS-Client', 'Authenticated with Primary Android');
      return;
    }

    if (msg.type == BridgeMessageType.authError) {
      _logger.error('WS-Client', 'Authentication rejected by Primary');
      _manualDisconnect = true;
      _cleanupSocket();
      _setState(ClientConnectionState.disconnected);
      return;
    }

    if (msg.type == BridgeMessageType.pong) {
      return;
    }

    if (msg.type == BridgeMessageType.ack) {
      final ackForId = msg.payload['ackForId']?.toString();
      if (ackForId != null && _pendingAcks.containsKey(ackForId)) {
        _pendingAcks.remove(ackForId)?.complete(true);
      }
      return;
    }

    // Send ACK for received data messages.
    final ack = BridgeMessage.signed(
      id: _uuid.v4(),
      type: BridgeMessageType.ack,
      senderDeviceId: _localDeviceId,
      secretToken: config.pairingToken,
      crypto: _crypto,
      payload: {'ackForId': msg.id},
    );
    _socket?.add(ack.toWireJson());

    _incomingController.add(msg);
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(
      const Duration(seconds: AppConstants.heartbeatIntervalSeconds),
      (_) {
        final config = _config;
        final socket = _socket;
        if (config == null || socket == null || _state != ClientConnectionState.connected) {
          return;
        }
        final last = _lastPongOrTrafficAt;
        if (last != null &&
            DateTime.now().difference(last).inSeconds > AppConstants.heartbeatTimeoutSeconds) {
          _logger.warn('WS-Client', 'Heartbeat timeout, reconnecting...');
          _handleDisconnect();
          return;
        }
        final ping = BridgeMessage.signed(
          id: _uuid.v4(),
          type: BridgeMessageType.ping,
          senderDeviceId: _localDeviceId,
          secretToken: config.pairingToken,
          crypto: _crypto,
        );
        socket.add(ping.toWireJson());
      },
    );
  }

  void _handleDisconnect() {
    _cleanupSocket();
    _setState(ClientConnectionState.disconnected);
    for (final completer in _pendingAcks.values) {
      if (!completer.isCompleted) completer.complete(false);
    }
    _pendingAcks.clear();

    if (_manualDisconnect || _config == null) return;

    final delaySeconds = min(
      AppConstants.maxReconnectDelaySeconds,
      AppConstants.initialReconnectDelaySeconds * pow(2, _reconnectAttempt).toInt(),
    );
    _reconnectAttempt++;
    _logger.info('WS-Client', 'Scheduling reconnect in ${delaySeconds}s (attempt $_reconnectAttempt)');

    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: delaySeconds), _connectInternal);
  }

  /// Sends a signed message and optionally awaits delivery ACK.
  Future<bool> sendMessage({
    required BridgeMessageType type,
    required Map<String, dynamic> payload,
    bool awaitAck = true,
    Duration ackTimeout = const Duration(seconds: 5),
  }) async {
    final config = _config;
    final socket = _socket;
    if (config == null || socket == null || _state != ClientConnectionState.connected) {
      return false;
    }

    final id = _uuid.v4();
    final msg = BridgeMessage.signed(
      id: id,
      type: type,
      senderDeviceId: _localDeviceId,
      secretToken: config.pairingToken,
      crypto: _crypto,
      payload: payload,
    );

    Completer<bool>? completer;
    if (awaitAck) {
      completer = Completer<bool>();
      _pendingAcks[id] = completer;
    }

    socket.add(msg.toWireJson());

    if (completer == null) return true;
    try {
      return await completer.future.timeout(ackTimeout, onTimeout: () {
        _pendingAcks.remove(id);
        return false;
      });
    } catch (_) {
      _pendingAcks.remove(id);
      return false;
    }
  }

  void _cleanupSocket() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    try {
      _socket?.close();
    } catch (_) {}
    _socket = null;
  }

  Future<void> disconnect() async {
    _manualDisconnect = true;
    _reconnectTimer?.cancel();
    _cleanupSocket();
    _setState(ClientConnectionState.disconnected);
    _logger.info('WS-Client', 'Disconnected by user');
  }

  void dispose() {
    disconnect();
    _stateController.close();
    _incomingController.close();
  }
}
