import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../../data/models/call_event_model.dart';
import '../../data/models/sms_message_model.dart';

/// SQLite storage for synchronized SMS messages and call notifications with deduplication.
class LocalDatabase {
  Database? _db;
  final String? customDbPath;

  LocalDatabase({this.customDbPath});

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    final dbPath = customDbPath ?? p.join(await getDatabasesPath(), 'phone_bridge.db');
    _db = await openDatabase(
      dbPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE sms_messages (
            id TEXT PRIMARY KEY,
            sender_address TEXT NOT NULL,
            sender_name TEXT,
            body TEXT NOT NULL,
            timestamp_ms INTEGER NOT NULL,
            sim_slot INTEGER,
            is_mock INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_sms_timestamp ON sms_messages (timestamp_ms DESC)',
        );
        await db.execute('''
          CREATE TABLE call_events (
            id TEXT PRIMARY KEY,
            caller_number TEXT NOT NULL,
            caller_name TEXT,
            state TEXT NOT NULL,
            timestamp_ms INTEGER NOT NULL,
            is_mock INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_call_timestamp ON call_events (timestamp_ms DESC)',
        );
      },
    );
    return _db!;
  }

  /// Inserts an SMS message, returning true if inserted or false if duplicate.
  Future<bool> insertSmsIfNew(SmsMessageModel sms) async {
    final db = await database;
    final rowId = await db.insert(
      'sms_messages',
      sms.toDbRow(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return rowId > 0;
  }

  /// Inserts multiple SMS messages in a transaction, returning count of newly inserted rows.
  Future<int> insertSmsBatch(List<SmsMessageModel> messages) async {
    final db = await database;
    var inserted = 0;
    await db.transaction((txn) async {
      for (final sms in messages) {
        final rowId = await txn.insert(
          'sms_messages',
          sms.toDbRow(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        if (rowId > 0) inserted++;
      }
    });
    return inserted;
  }

  Future<List<SmsMessageModel>> getSmsMessages({String? query, int limit = 200}) async {
    final db = await database;
    final trimmed = query?.trim() ?? '';
    final List<Map<String, Object?>> rows;
    if (trimmed.isEmpty) {
      rows = await db.query(
        'sms_messages',
        orderBy: 'timestamp_ms DESC',
        limit: limit,
      );
    } else {
      final like = '%$trimmed%';
      rows = await db.query(
        'sms_messages',
        where: 'sender_address LIKE ? OR sender_name LIKE ? OR body LIKE ?',
        whereArgs: [like, like, like],
        orderBy: 'timestamp_ms DESC',
        limit: limit,
      );
    }
    return rows.map(SmsMessageModel.fromDbRow).toList();
  }

  /// Inserts a call event, returning true if inserted or false if duplicate.
  Future<bool> insertCallEventIfNew(CallEventModel event) async {
    final db = await database;
    final rowId = await db.insert(
      'call_events',
      event.toDbRow(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    return rowId > 0;
  }

  Future<List<CallEventModel>> getCallEvents({
    CallStateType? stateFilter,
    int limit = 200,
  }) async {
    final db = await database;
    final rows = await db.query(
      'call_events',
      where: stateFilter != null ? 'state = ?' : null,
      whereArgs: stateFilter != null ? [stateFilter.wireName] : null,
      orderBy: 'timestamp_ms DESC',
      limit: limit,
    );
    return rows.map(CallEventModel.fromDbRow).toList();
  }

  Future<void> clearAll() async {
    final db = await database;
    await db.delete('sms_messages');
    await db.delete('call_events');
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
