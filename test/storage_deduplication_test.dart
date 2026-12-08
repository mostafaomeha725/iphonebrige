import 'package:flutter_test/flutter_test.dart';
import 'package:iphonebridge/data/models/call_event_model.dart';
import 'package:iphonebridge/data/models/sms_message_model.dart';
import 'package:iphonebridge/services/storage/local_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('LocalDatabase Deduplication & Search', () {
    late LocalDatabase db;

    setUp(() {
      db = LocalDatabase(customDbPath: inMemoryDatabasePath);
    });

    tearDown(() async {
      await db.close();
    });

    test('prevents duplicate SMS inserts and supports search', () async {
      final sms1 = SmsMessageModel(
        id: SmsMessageModel.computeDeterministicId(
          senderAddress: '+201001234567',
          timestampMs: 1700000001000,
          body: 'Bank OTP 123456',
        ),
        senderAddress: '+201001234567',
        body: 'Bank OTP 123456',
        timestampMs: 1700000001000,
      );
      final sms2 = SmsMessageModel(
        id: SmsMessageModel.computeDeterministicId(
          senderAddress: 'Vodafone',
          timestampMs: 1700000002000,
          body: 'Your bundle was renewed',
        ),
        senderAddress: 'Vodafone',
        body: 'Your bundle was renewed',
        timestampMs: 1700000002000,
      );

      expect(await db.insertSmsIfNew(sms1), isTrue);
      // Duplicate insert must return false.
      expect(await db.insertSmsIfNew(sms1), isFalse);
      expect(await db.insertSmsBatch([sms1, sms2]), 1);

      final all = await db.getSmsMessages();
      expect(all.length, 2);

      final filtered = await db.getSmsMessages(query: 'OTP');
      expect(filtered.length, 1);
      expect(filtered.first.senderAddress, '+201001234567');
    });

    test('prevents duplicate CallEvent inserts', () async {
      const call = CallEventModel(
        id: 'call-unique-1',
        callerNumber: '+201119876543',
        state: CallStateType.missed,
        timestampMs: 1700000005000,
      );

      expect(await db.insertCallEventIfNew(call), isTrue);
      expect(await db.insertCallEventIfNew(call), isFalse);

      final calls = await db.getCallEvents(stateFilter: CallStateType.missed);
      expect(calls.length, 1);
      expect(calls.first.callerNumber, '+201119876543');
    });
  });
}
