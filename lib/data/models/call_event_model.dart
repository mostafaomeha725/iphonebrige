/// Cellular call state forwarded from Primary Android device.
enum CallStateType {
  ringing('ringing'),
  offhook('offhook'),
  idle('idle'),
  missed('missed');

  final String wireName;
  const CallStateType(this.wireName);

  static CallStateType fromWire(String? value) {
    return CallStateType.values.firstWhere(
      (s) => s.wireName == value,
      orElse: () => CallStateType.ringing,
    );
  }
}

/// Represents a call notification event (never a fake cellular bridge).
class CallEventModel {
  final String id;
  final String callerNumber;
  final String? callerName;
  final CallStateType state;
  final int timestampMs;
  final bool isMock;

  const CallEventModel({
    required this.id,
    required this.callerNumber,
    this.callerName,
    required this.state,
    required this.timestampMs,
    this.isMock = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'callerNumber': callerNumber,
        'callerName': callerName,
        'state': state.wireName,
        'timestampMs': timestampMs,
        'isMock': isMock,
      };

  factory CallEventModel.fromJson(Map<String, dynamic> json) {
    return CallEventModel(
      id: (json['id'] ?? '').toString(),
      callerNumber: (json['callerNumber'] ?? 'Private / Restricted').toString(),
      callerName: json['callerName']?.toString(),
      state: CallStateType.fromWire(json['state']?.toString()),
      timestampMs: (json['timestampMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      isMock: json['isMock'] == true,
    );
  }

  Map<String, Object?> toDbRow() => {
        'id': id,
        'caller_number': callerNumber,
        'caller_name': callerName,
        'state': state.wireName,
        'timestamp_ms': timestampMs,
        'is_mock': isMock ? 1 : 0,
      };

  factory CallEventModel.fromDbRow(Map<String, Object?> row) {
    return CallEventModel(
      id: row['id'] as String,
      callerNumber: row['caller_number'] as String,
      callerName: row['caller_name'] as String?,
      state: CallStateType.fromWire(row['state'] as String?),
      timestampMs: row['timestamp_ms'] as int,
      isMock: (row['is_mock'] as int? ?? 0) == 1,
    );
  }
}
