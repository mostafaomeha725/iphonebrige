import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import '../../core/constants/app_constants.dart';
import '../../data/models/call_event_model.dart';
import '../../data/models/sms_message_model.dart';

/// Platform-channel bridge to Android Kotlin and iOS Swift native layers.
class NativeBridgeService {
  static const MethodChannel _method = MethodChannel(AppConstants.nativeMethodChannel);
  static const EventChannel _smsChannel = EventChannel(AppConstants.nativeSmsEventChannel);
  static const EventChannel _callChannel = EventChannel(AppConstants.nativeCallEventChannel);

  Stream<SmsMessageModel>? _smsStream;
  Stream<CallEventModel>? _callStream;

  Stream<SmsMessageModel> get smsEvents {
    if (!Platform.isAndroid) {
      return const Stream.empty();
    }
    _smsStream ??= _smsChannel
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map((event) => SmsMessageModel.fromJson(Map<String, dynamic>.from(event as Map)));
    return _smsStream!;
  }

  Stream<CallEventModel> get callEvents {
    if (!Platform.isAndroid) {
      return const Stream.empty();
    }
    _callStream ??= _callChannel
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map((event) => CallEventModel.fromJson(Map<String, dynamic>.from(event as Map)));
    return _callStream!;
  }

  Future<int?> getBatteryLevel() async {
    try {
      return await _method.invokeMethod<int>('getBatteryLevel');
    } catch (_) {
      return null;
    }
  }

  Future<String> getDeviceName() async {
    try {
      final name = await _method.invokeMethod<String>('getDeviceName');
      if (name != null && name.trim().isNotEmpty) return name.trim();
    } catch (_) {}
    return Platform.isAndroid ? 'Samsung Galaxy A20' : (Platform.isIOS ? 'iPhone 11 Pro Max' : 'Phone Bridge Device');
  }

  Future<bool> startForegroundService({required String statusText}) async {
    if (!Platform.isAndroid) return false;
    try {
      final res = await _method.invokeMethod<bool>('startForegroundService', {'statusText': statusText});
      return res == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> stopForegroundService() async {
    if (!Platform.isAndroid) return;
    try {
      await _method.invokeMethod<void>('stopForegroundService');
    } catch (_) {}
  }

  Future<void> requestBatteryOptimizationExemption() async {
    if (!Platform.isAndroid) return;
    try {
      await _method.invokeMethod<void>('requestBatteryOptimizationExemption');
    } catch (_) {}
  }

  Future<List<SmsMessageModel>> fetchSmsHistory({int limit = 50}) async {
    if (!Platform.isAndroid) return [];
    try {
      final raw = await _method.invokeMethod<List<dynamic>>('fetchSmsHistory', {'limit': limit});
      if (raw == null) return [];
      return raw
          .whereType<Map>()
          .map((m) => SmsMessageModel.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> showLocalNotification({
    required String title,
    required String body,
  }) async {
    try {
      await _method.invokeMethod<void>('showLocalNotification', {
        'title': title,
        'body': body,
      });
    } catch (_) {}
  }
}

/// Generates realistic mock SMS and Call events for testing without a physical SIM.
class MockBridgeDataGenerator {
  static const Uuid _uuid = Uuid();

  static SmsMessageModel generateMockSms({
    String? sender,
    String? body,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final addr = sender ?? '+201001234567';
    final text = body ?? 'Mock SMS: Your Phone Bridge verification test at ${DateTime.now().toIso8601String().substring(11, 19)}';
    return SmsMessageModel(
      id: SmsMessageModel.computeDeterministicId(
        senderAddress: addr,
        timestampMs: now,
        body: text,
      ),
      senderAddress: addr,
      senderName: 'Test Contact (EG)',
      body: text,
      timestampMs: now,
      simSlot: 0,
      isMock: true,
    );
  }

  static CallEventModel generateMockCall({
    CallStateType state = CallStateType.ringing,
    String? callerNumber,
  }) {
    return CallEventModel(
      id: _uuid.v4(),
      callerNumber: callerNumber ?? '+201119876543',
      callerName: 'Mock Caller',
      state: state,
      timestampMs: DateTime.now().millisecondsSinceEpoch,
      isMock: true,
    );
  }
}
