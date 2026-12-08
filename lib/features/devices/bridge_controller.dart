import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';
import '../../core/constants/app_constants.dart';
import '../../core/network/network_info_service.dart';
import '../../core/security/crypto_service.dart';
import '../../core/security/secure_storage_service.dart';
import '../../core/utils/diagnostic_logger.dart';
import '../../data/models/bridge_message.dart';
import '../../data/models/call_event_model.dart';
import '../../data/models/device_role.dart';
import '../../data/models/pairing_config.dart';
import '../../data/models/sms_message_model.dart';
import '../../services/firebase/cloud_relay_service.dart';
import '../../services/notifications/native_bridge_service.dart';
import '../../services/storage/local_database.dart';
import '../../services/websocket/bridge_ws_client.dart';
import '../../services/websocket/bridge_ws_server.dart';

/// Central application coordinator for Phone Bridge.
class BridgeController extends ChangeNotifier {
  final SecureStorageService secureStorage;
  final LocalDatabase database;
  final CryptoService crypto;
  final NetworkInfoService networkInfo;
  final NativeBridgeService nativeBridge;
  final DiagnosticLogger logger;
  final CloudRelayService cloudRelay;
  final BridgeWebSocketServer wsServer;
  final BridgeWebSocketClient wsClient;

  final Uuid _uuid = const Uuid();

  DeviceRole _role = Platform.isAndroid ? DeviceRole.primaryAndroid : DeviceRole.companionIos;
  String _deviceId = '';
  String _deviceName = '';
  PairingConfig? _pairingConfig;
  List<LocalNetworkInterface> _localInterfaces = [];
  int? _batteryLevel;
  DateTime? _lastSyncAt;

  bool _smsConsent = false;
  bool _callConsent = false;
  bool _mockMode = false;
  ThemeMode _themeMode = ThemeMode.system;
  Locale _locale = const Locale('en');

  String? _lastTestResponse;
  List<SmsMessageModel> _messages = [];
  List<CallEventModel> _calls = [];
  String _smsSearchQuery = '';

  StreamSubscription<BridgeMessage>? _serverMsgSub;
  StreamSubscription<bool>? _serverConnSub;
  StreamSubscription<BridgeMessage>? _clientMsgSub;
  StreamSubscription<ClientConnectionState>? _clientStateSub;
  StreamSubscription<SmsMessageModel>? _nativeSmsSub;
  StreamSubscription<CallEventModel>? _nativeCallSub;

  BridgeController({
    SecureStorageService? secureStorage,
    LocalDatabase? database,
    CryptoService? crypto,
    NetworkInfoService? networkInfo,
    NativeBridgeService? nativeBridge,
    DiagnosticLogger? logger,
    CloudRelayService? cloudRelay,
    BridgeWebSocketServer? wsServer,
    BridgeWebSocketClient? wsClient,
  })  : secureStorage = secureStorage ?? FlutterSecureStorageAdapter(),
        database = database ?? LocalDatabase(),
        crypto = crypto ?? CryptoService(),
        networkInfo = networkInfo ?? NetworkInfoService(),
        nativeBridge = nativeBridge ?? NativeBridgeService(),
        logger = logger ?? DiagnosticLogger(),
        cloudRelay = cloudRelay ?? LocalOnlyCloudRelayStub(),
        wsServer = wsServer ?? BridgeWebSocketServer(),
        wsClient = wsClient ?? BridgeWebSocketClient();

  DeviceRole get role => _role;
  String get deviceId => _deviceId;
  String get deviceName => _deviceName;
  PairingConfig? get pairingConfig => _pairingConfig;
  List<LocalNetworkInterface> get localInterfaces => _localInterfaces;
  int? get batteryLevel => _batteryLevel;
  DateTime? get lastSyncAt => _lastSyncAt;
  bool get smsConsent => _smsConsent;
  bool get callConsent => _callConsent;
  bool get mockMode => _mockMode;
  ThemeMode get themeMode => _themeMode;
  Locale get locale => _locale;
  String? get lastTestResponse => _lastTestResponse;
  List<SmsMessageModel> get messages => _messages;
  List<CallEventModel> get calls => _calls;
  String get smsSearchQuery => _smsSearchQuery;

  bool get isPrimary => _role == DeviceRole.primaryAndroid;
  bool get isPaired => _pairingConfig != null;
  bool get isServerRunning => wsServer.isRunning;
  bool get isConnected =>
      isPrimary ? wsServer.hasAuthenticatedClient : wsClient.state == ClientConnectionState.connected;
  ClientConnectionState get clientState => wsClient.state;

  Future<void> initialize() async {
    _deviceId = await secureStorage.read(AppConstants.keyDeviceId) ?? _uuid.v4();
    await secureStorage.write(AppConstants.keyDeviceId, _deviceId);

    final storedRole = await secureStorage.read(AppConstants.keyDeviceRole);
    if (storedRole != null) {
      _role = DeviceRole.fromWire(storedRole);
    }

    _smsConsent = (await secureStorage.read(AppConstants.keySmsConsent)) == 'true';
    _callConsent = (await secureStorage.read(AppConstants.keyCallConsent)) == 'true';
    _mockMode = (await secureStorage.read(AppConstants.keyMockMode)) == 'true';

    final rawPairing = await secureStorage.read(AppConstants.keyPairingConfig);
    if (rawPairing != null && rawPairing.isNotEmpty) {
      try {
        _pairingConfig = PairingConfig.fromJson(
          jsonDecode(rawPairing) as Map<String, dynamic>,
        );
      } catch (e) {
        logger.warn('Init', 'Failed to parse stored pairing config');
      }
    }

    _deviceName = await nativeBridge.getDeviceName();
    await refreshDeviceTelemetry();
    await refreshLocalData();
    await cloudRelay.initialize();

    _wireStreams();
    logger.info('Init', 'Initialized as ${_role.displayName} ($_deviceName)');

    if (!isPrimary && _pairingConfig != null) {
      await connectCompanion();
    }
    notifyListeners();
  }

  void _wireStreams() {
    _serverMsgSub?.cancel();
    _serverConnSub?.cancel();
    _clientMsgSub?.cancel();
    _clientStateSub?.cancel();
    _nativeSmsSub?.cancel();
    _nativeCallSub?.cancel();

    _serverConnSub = wsServer.clientConnectedStream.listen((connected) {
      if (connected) {
        _lastSyncAt = DateTime.now();
      }
      notifyListeners();
    });

    _serverMsgSub = wsServer.incomingMessages.listen((msg) async {
      _lastSyncAt = DateTime.now();
      if (msg.type == BridgeMessageType.testMessage) {
        final text = msg.payload['text']?.toString() ?? '';
        _lastTestResponse = 'Received from iPhone: $text';
        logger.info('Test', 'Handled test_message (${msg.id})');
      } else if (msg.type == BridgeMessageType.unpair) {
        await unpair(notifyPeer: false);
      }
      notifyListeners();
    });

    _clientStateSub = wsClient.stateStream.listen((_) {
      notifyListeners();
    });

    _clientMsgSub = wsClient.incomingMessages.listen(_handleCompanionIncoming);

    if (Platform.isAndroid) {
      _nativeSmsSub = nativeBridge.smsEvents.listen((sms) async {
        if (!isPrimary || !_smsConsent) return;
        await _handleNewPrimarySms(sms);
      });
      _nativeCallSub = nativeBridge.callEvents.listen((callEvent) async {
        if (!isPrimary || !_callConsent) return;
        await _handleNewPrimaryCall(callEvent);
      });
    }
  }

  Future<void> _handleCompanionIncoming(BridgeMessage msg) async {
    _lastSyncAt = DateTime.now();
    switch (msg.type) {
      case BridgeMessageType.testResponse:
        _lastTestResponse = msg.payload['text']?.toString() ?? 'ACK';
        logger.info('Test', 'Received test_response from Samsung');
        break;
      case BridgeMessageType.smsReceived:
        final sms = SmsMessageModel.fromJson(msg.payload);
        final inserted = await database.insertSmsIfNew(sms);
        if (inserted) {
          await refreshLocalData();
          await nativeBridge.showLocalNotification(
            title: sms.senderName ?? sms.senderAddress,
            body: sms.body,
          );
          logger.info('SMS', 'Synced incoming SMS (${sms.id})');
        }
        break;
      case BridgeMessageType.smsHistorySync:
        final rawList = msg.payload['messages'];
        if (rawList is List) {
          final items = rawList
              .whereType<Map>()
              .map((m) => SmsMessageModel.fromJson(Map<String, dynamic>.from(m)))
              .toList();
          final count = await database.insertSmsBatch(items);
          await refreshLocalData();
          logger.info('SMS', 'History sync stored $count new messages');
        }
        break;
      case BridgeMessageType.callEvent:
        final call = CallEventModel.fromJson(msg.payload);
        final inserted = await database.insertCallEventIfNew(call);
        if (inserted) {
          await refreshLocalData();
          final label = call.state == CallStateType.missed
              ? 'Missed Call'
              : 'Incoming Call';
          await nativeBridge.showLocalNotification(
            title: label,
            body: call.callerName ?? call.callerNumber,
          );
          logger.info('Call', 'Synced call event (${call.state.wireName})');
        }
        break;
      case BridgeMessageType.statusUpdate:
        final remoteBattery = (msg.payload['batteryLevel'] as num?)?.toInt();
        if (remoteBattery != null) {
          _batteryLevel = remoteBattery;
        }
        break;
      case BridgeMessageType.unpair:
        await unpair(notifyPeer: false);
        break;
      default:
        break;
    }
    notifyListeners();
  }

  Future<void> refreshDeviceTelemetry() async {
    _localInterfaces = await networkInfo.getLocalIpAddresses();
    _batteryLevel = await nativeBridge.getBatteryLevel();
    notifyListeners();
  }

  Future<void> refreshLocalData() async {
    _messages = await database.getSmsMessages(query: _smsSearchQuery);
    _calls = await database.getCallEvents();
    notifyListeners();
  }

  Future<void> setSmsSearchQuery(String query) async {
    _smsSearchQuery = query;
    _messages = await database.getSmsMessages(query: query);
    notifyListeners();
  }

  Future<void> setRole(DeviceRole nextRole) async {
    if (_role == nextRole) return;
    await wsServer.stop();
    await wsClient.disconnect();
    _role = nextRole;
    await secureStorage.write(AppConstants.keyDeviceRole, nextRole.wireName);
    logger.info('Role', 'Switched role to ${nextRole.displayName}');
    notifyListeners();
  }

  void setThemeMode(ThemeMode mode) {
    _themeMode = mode;
    notifyListeners();
  }

  void setLocale(Locale locale) {
    _locale = locale;
    notifyListeners();
  }

  Future<void> setSmsConsent(bool granted) async {
    _smsConsent = granted;
    await secureStorage.write(AppConstants.keySmsConsent, granted.toString());
    if (granted && Platform.isAndroid) {
      await Permission.sms.request();
    }
    notifyListeners();
  }

  Future<void> setCallConsent(bool granted) async {
    _callConsent = granted;
    await secureStorage.write(AppConstants.keyCallConsent, granted.toString());
    if (granted && Platform.isAndroid) {
      await Permission.phone.request();
    }
    notifyListeners();
  }

  Future<void> setMockMode(bool enabled) async {
    _mockMode = enabled;
    await secureStorage.write(AppConstants.keyMockMode, enabled.toString());
    logger.info('Mock', 'Mock mode ${enabled ? "enabled" : "disabled"}');
    notifyListeners();
  }

  /// Primary Android: Generates a fresh secure pairing config and starts the local WebSocket server.
  Future<PairingConfig> generatePairingAndStartServer({String? overrideIp}) async {
    await refreshDeviceTelemetry();
    final discoveredIp = overrideIp ?? await networkInfo.getPrimaryLocalIp() ?? '127.0.0.1';

    final config = _pairingConfig ??
        PairingConfig(
          pairId: _uuid.v4(),
          primaryDeviceId: _deviceId,
          primaryDeviceName: _deviceName.isEmpty ? 'Samsung Galaxy A20' : _deviceName,
          hostIp: discoveredIp,
          port: AppConstants.defaultWsPort,
          pairingToken: crypto.generateSecureToken(),
          protocolVersion: AppConstants.protocolVersion,
          createdAtMs: DateTime.now().millisecondsSinceEpoch,
        );

    final updated = config.copyWith(hostIp: discoveredIp);
    await _savePairingConfig(updated);

    final boundPort = await wsServer.start(config: updated);
    if (boundPort != updated.port) {
      await _savePairingConfig(updated.copyWith(port: boundPort));
    }

    if (Platform.isAndroid) {
      await nativeBridge.startForegroundService(
        statusText: 'Listening on $discoveredIp:${updated.port}',
      );
    }

    notifyListeners();
    return _pairingConfig!;
  }

  Future<void> stopPrimaryServer() async {
    await wsServer.stop();
    if (Platform.isAndroid) {
      await nativeBridge.stopForegroundService();
    }
    notifyListeners();
  }

  /// Companion iOS: Saves scanned QR pairing config and connects to Primary Android.
  Future<void> pairWithQrString(String qrRaw) async {
    final parsed = PairingConfig.fromQrString(qrRaw);
    final updated = parsed.copyWith(
      companionDeviceId: _deviceId,
      companionDeviceName: _deviceName.isEmpty ? 'iPhone 11 Pro Max' : _deviceName,
    );
    await _savePairingConfig(updated);
    logger.info('Pairing', 'Paired with ${updated.primaryDeviceName} at ${updated.hostIp}:${updated.port}');
    await connectCompanion();
  }

  Future<void> connectCompanion() async {
    final config = _pairingConfig;
    if (config == null || isPrimary) return;
    await wsClient.connect(config: config, localDeviceId: _deviceId);
  }

  /// Handle iOS/Android app lifecycle resume: reconnect if Companion iOS is paired.
  Future<void> onAppResumed() async {
    await refreshDeviceTelemetry();
    if (!isPrimary && _pairingConfig != null && wsClient.state == ClientConnectionState.disconnected) {
      logger.info('Lifecycle', 'App resumed, reconnecting WebSocket client');
      await connectCompanion();
    }
  }

  /// Milestone 1: Companion sends test message -> Primary receives -> Primary responds -> Companion receives.
  Future<bool> sendTestMessage(String text) async {
    if (isPrimary) {
      return wsServer.sendMessage(
        type: BridgeMessageType.testResponse,
        payload: {'text': text, 'deviceName': _deviceName},
      );
    }
    return wsClient.sendMessage(
      type: BridgeMessageType.testMessage,
      payload: {'text': text},
    );
  }

  /// Syncs SMS history from Android to iOS (or simulates in Mock Mode).
  Future<int> syncSmsHistory() async {
    if (!isPrimary) return 0;
    if (!_smsConsent && !_mockMode) return 0;

    final list = _mockMode
        ? [
            MockBridgeDataGenerator.generateMockSms(
              sender: '+201001112233',
              body: 'Mock Bank Alert: OTP 482910 (Test Mode)',
            ),
            MockBridgeDataGenerator.generateMockSms(
              sender: 'Vodafone EG',
              body: 'Mock Bundle: 50% remaining on your mobile data.',
            ),
          ]
        : await nativeBridge.fetchSmsHistory(limit: 50);

    final inserted = await database.insertSmsBatch(list);
    await refreshLocalData();

    if (wsServer.hasAuthenticatedClient && list.isNotEmpty) {
      await wsServer.sendMessage(
        type: BridgeMessageType.smsHistorySync,
        payload: {'messages': list.map((e) => e.toJson()).toList()},
      );
    }
    _lastSyncAt = DateTime.now();
    notifyListeners();
    return inserted;
  }

  /// Triggers a mock SMS event (useful on both Primary & Companion for testing).
  Future<void> triggerMockSms() async {
    final sms = MockBridgeDataGenerator.generateMockSms();
    if (isPrimary) {
      await _handleNewPrimarySms(sms);
    } else {
      await database.insertSmsIfNew(sms);
      await refreshLocalData();
    }
  }

  /// Triggers a mock Call event (ringing or missed).
  Future<void> triggerMockCall({CallStateType state = CallStateType.ringing}) async {
    final call = MockBridgeDataGenerator.generateMockCall(state: state);
    if (isPrimary) {
      await _handleNewPrimaryCall(call);
    } else {
      await database.insertCallEventIfNew(call);
      await refreshLocalData();
    }
  }

  Future<void> _handleNewPrimarySms(SmsMessageModel sms) async {
    final inserted = await database.insertSmsIfNew(sms);
    if (!inserted) return; // Deduplicated.
    await refreshLocalData();
    await wsServer.sendMessage(
      type: BridgeMessageType.smsReceived,
      payload: sms.toJson(),
    );
    _lastSyncAt = DateTime.now();
    logger.info('SMS', 'Forwarded SMS (${sms.id}) to companion');
    notifyListeners();
  }

  Future<void> _handleNewPrimaryCall(CallEventModel call) async {
    final inserted = await database.insertCallEventIfNew(call);
    if (!inserted) return;
    await refreshLocalData();
    await wsServer.sendMessage(
      type: BridgeMessageType.callEvent,
      payload: call.toJson(),
    );
    _lastSyncAt = DateTime.now();
    logger.info('Call', 'Forwarded call event (${call.state.wireName})');
    notifyListeners();
  }

  Future<void> unpair({bool notifyPeer = true}) async {
    if (notifyPeer) {
      if (isPrimary) {
        await wsServer.sendMessage(type: BridgeMessageType.unpair, payload: {});
      } else {
        await wsClient.sendMessage(type: BridgeMessageType.unpair, payload: {}, awaitAck: false);
      }
    }
    await wsServer.stop();
    await wsClient.disconnect();
    if (Platform.isAndroid) {
      await nativeBridge.stopForegroundService();
    }
    _pairingConfig = null;
    _lastTestResponse = null;
    await secureStorage.delete(AppConstants.keyPairingConfig);
    logger.info('Pairing', 'Device unpaired and pairing secret cleared');
    notifyListeners();
  }

  Future<void> _savePairingConfig(PairingConfig config) async {
    _pairingConfig = config;
    await secureStorage.write(
      AppConstants.keyPairingConfig,
      jsonEncode(config.toJson()),
    );
  }

  @override
  void dispose() {
    _serverMsgSub?.cancel();
    _serverConnSub?.cancel();
    _clientMsgSub?.cancel();
    _clientStateSub?.cancel();
    _nativeSmsSub?.cancel();
    _nativeCallSub?.cancel();
    wsServer.dispose();
    wsClient.dispose();
    super.dispose();
  }
}
