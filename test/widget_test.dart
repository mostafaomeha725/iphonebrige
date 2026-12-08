import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iphonebridge/core/security/secure_storage_service.dart';
import 'package:iphonebridge/features/devices/bridge_controller.dart';
import 'package:iphonebridge/main.dart';
import 'package:iphonebridge/services/storage/local_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  testWidgets('PhoneBridgeApp renders navigation tabs and supports mock SMS/Calls',
      (WidgetTester tester) async {
    final controller = BridgeController(
      secureStorage: InMemorySecureStorage(),
      database: LocalDatabase(customDbPath: inMemoryDatabasePath),
    );
    await controller.initialize();
    await controller.setMockMode(true);

    await tester.pumpWidget(PhoneBridgeApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Phone Bridge'), findsOneWidget);
    expect(find.text('Dashboard'), findsOneWidget);

    // Navigate to Messages and trigger a Mock SMS.
    await tester.tap(find.text('Messages'));
    await tester.pumpAndSettle();
    await controller.triggerMockSms();
    await tester.pumpAndSettle();
    expect(find.textContaining('Mock SMS:'), findsOneWidget);

    // Navigate to Calls and trigger a Mock Call.
    await tester.tap(find.text('Calls'));
    await tester.pumpAndSettle();
    await controller.triggerMockCall();
    await tester.pumpAndSettle();
    expect(find.text('Mock Caller'), findsOneWidget);

    // Navigate to Settings and verify Arabic RTL switch works.
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    controller.setLocale(const Locale('ar'));
    await tester.pumpAndSettle();
    expect(find.text('جسر الهاتف'), findsOneWidget);

    controller.dispose();
  });
}
