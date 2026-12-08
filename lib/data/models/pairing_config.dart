import 'dart:convert';
import 'device_role.dart';

/// Pairing configuration encoded in QR code and stored in Secure Storage.
class PairingConfig {
  final String pairId;
  final String primaryDeviceId;
  final String primaryDeviceName;
  final String? companionDeviceId;
  final String? companionDeviceName;
  final String hostIp;
  final int port;
  final String pairingToken;
  final String protocolVersion;
  final int createdAtMs;

  const PairingConfig({
    required this.pairId,
    required this.primaryDeviceId,
    required this.primaryDeviceName,
    this.companionDeviceId,
    this.companionDeviceName,
    required this.hostIp,
    required this.port,
    required this.pairingToken,
    required this.protocolVersion,
    required this.createdAtMs,
  });

  String get wsUrl => 'ws://$hostIp:$port/ws';

  PairingConfig copyWith({
    String? companionDeviceId,
    String? companionDeviceName,
    String? hostIp,
    int? port,
  }) {
    return PairingConfig(
      pairId: pairId,
      primaryDeviceId: primaryDeviceId,
      primaryDeviceName: primaryDeviceName,
      companionDeviceId: companionDeviceId ?? this.companionDeviceId,
      companionDeviceName: companionDeviceName ?? this.companionDeviceName,
      hostIp: hostIp ?? this.hostIp,
      port: port ?? this.port,
      pairingToken: pairingToken,
      protocolVersion: protocolVersion,
      createdAtMs: createdAtMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'v': protocolVersion,
        'pairId': pairId,
        'primaryDeviceId': primaryDeviceId,
        'primaryDeviceName': primaryDeviceName,
        'companionDeviceId': companionDeviceId,
        'companionDeviceName': companionDeviceName,
        'hostIp': hostIp,
        'port': port,
        'token': pairingToken,
        'createdAtMs': createdAtMs,
        'role': DeviceRole.primaryAndroid.wireName,
      };

  String toQrString() => jsonEncode(toJson());

  factory PairingConfig.fromJson(Map<String, dynamic> json) {
    final hostIp = (json['hostIp'] ?? '').toString().trim();
    final port = (json['port'] as num?)?.toInt() ?? 8765;
    final token = (json['token'] ?? '').toString().trim();
    final pairId = (json['pairId'] ?? '').toString().trim();
    final primaryId = (json['primaryDeviceId'] ?? '').toString().trim();

    if (hostIp.isEmpty || token.isEmpty || pairId.isEmpty || primaryId.isEmpty) {
      throw const FormatException('Invalid pairing QR payload: missing required fields.');
    }

    return PairingConfig(
      pairId: pairId,
      primaryDeviceId: primaryId,
      primaryDeviceName: (json['primaryDeviceName'] ?? 'Samsung Galaxy A20').toString(),
      companionDeviceId: json['companionDeviceId']?.toString(),
      companionDeviceName: json['companionDeviceName']?.toString(),
      hostIp: hostIp,
      port: port,
      pairingToken: token,
      protocolVersion: (json['v'] ?? '1.0.0').toString(),
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }

  factory PairingConfig.fromQrString(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('QR payload is not a JSON object.');
    }
    return PairingConfig.fromJson(decoded);
  }
}
