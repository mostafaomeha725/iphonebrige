import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Represents a synchronized SMS message with deterministic deduplication ID.
class SmsMessageModel {
  final String id;
  final String senderAddress;
  final String? senderName;
  final String body;
  final int timestampMs;
  final int? simSlot;
  final bool isMock;

  const SmsMessageModel({
    required this.id,
    required this.senderAddress,
    this.senderName,
    required this.body,
    required this.timestampMs,
    this.simSlot,
    this.isMock = false,
  });

  /// Deterministic ID from sender + timestamp + body hash to prevent duplicates.
  static String computeDeterministicId({
    required String senderAddress,
    required int timestampMs,
    required String body,
  }) {
    final digest = sha256.convert(utf8.encode('$senderAddress|$timestampMs|$body'));
    return digest.toString().substring(0, 24);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'senderAddress': senderAddress,
        'senderName': senderName,
        'body': body,
        'timestampMs': timestampMs,
        'simSlot': simSlot,
        'isMock': isMock,
      };

  factory SmsMessageModel.fromJson(Map<String, dynamic> json) {
    final sender = (json['senderAddress'] ?? 'Unknown').toString();
    final body = (json['body'] ?? '').toString();
    final ts = (json['timestampMs'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;
    final id = (json['id'] ?? '').toString().isNotEmpty
        ? json['id'].toString()
        : computeDeterministicId(senderAddress: sender, timestampMs: ts, body: body);

    return SmsMessageModel(
      id: id,
      senderAddress: sender,
      senderName: json['senderName']?.toString(),
      body: body,
      timestampMs: ts,
      simSlot: (json['simSlot'] as num?)?.toInt(),
      isMock: json['isMock'] == true,
    );
  }

  Map<String, Object?> toDbRow() => {
        'id': id,
        'sender_address': senderAddress,
        'sender_name': senderName,
        'body': body,
        'timestamp_ms': timestampMs,
        'sim_slot': simSlot,
        'is_mock': isMock ? 1 : 0,
      };

  factory SmsMessageModel.fromDbRow(Map<String, Object?> row) {
    return SmsMessageModel(
      id: row['id'] as String,
      senderAddress: row['sender_address'] as String,
      senderName: row['sender_name'] as String?,
      body: row['body'] as String,
      timestampMs: row['timestamp_ms'] as int,
      simSlot: row['sim_slot'] as int?,
      isMock: (row['is_mock'] as int? ?? 0) == 1,
    );
  }
}
