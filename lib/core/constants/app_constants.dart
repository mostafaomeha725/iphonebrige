/// Application-wide constants for Phone Bridge.
class AppConstants {
  AppConstants._();

  static const String appName = 'Phone Bridge';
  static const int defaultWsPort = 8765;
  static const String protocolVersion = '1.0.0';

  /// Maximum allowed clock skew / replay window in milliseconds (5 minutes).
  static const int replayWindowMs = 5 * 60 * 1000;

  /// Heartbeat ping interval in seconds.
  static const int heartbeatIntervalSeconds = 15;

  /// Connection health timeout in seconds.
  static const int heartbeatTimeoutSeconds = 40;

  /// Initial reconnect delay in seconds (exponential backoff).
  static const int initialReconnectDelaySeconds = 2;
  static const int maxReconnectDelaySeconds = 30;

  /// Platform channel names.
  static const String nativeMethodChannel = 'com.example.iphonebridge/native';
  static const String nativeSmsEventChannel = 'com.example.iphonebridge/sms_events';
  static const String nativeCallEventChannel = 'com.example.iphonebridge/call_events';

  /// Secure storage keys.
  static const String keyPairingConfig = 'pb_pairing_config';
  static const String keyDeviceRole = 'pb_device_role';
  static const String keyDeviceId = 'pb_device_id';
  static const String keySmsConsent = 'pb_sms_consent';
  static const String keyCallConsent = 'pb_call_consent';
  static const String keyMockMode = 'pb_mock_mode';
}
