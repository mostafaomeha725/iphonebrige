import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'core/constants/app_theme.dart';
import 'core/l10n/app_localizations.dart';
import 'features/calls/calls_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/devices/bridge_controller.dart';
import 'features/messages/messages_screen.dart';
import 'features/pairing/pairing_screen.dart';
import 'features/settings/settings_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = BridgeController();
  await controller.initialize();
  runApp(PhoneBridgeApp(controller: controller));
}

class PhoneBridgeApp extends StatelessWidget {
  final BridgeController controller;

  const PhoneBridgeApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<BridgeController>.value(
      value: controller,
      child: Consumer<BridgeController>(
        builder: (context, ctrl, _) {
          return MaterialApp(
            title: 'Phone Bridge',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme(),
            darkTheme: AppTheme.darkTheme(),
            themeMode: ctrl.themeMode,
            locale: ctrl.locale,
            supportedLocales: const [Locale('en'), Locale('ar')],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: const PhoneBridgeShell(),
          );
        },
      ),
    );
  }
}

class PhoneBridgeShell extends StatefulWidget {
  const PhoneBridgeShell({super.key});

  @override
  State<PhoneBridgeShell> createState() => _PhoneBridgeShellState();
}

class _PhoneBridgeShellState extends State<PhoneBridgeShell> {
  int _selectedIndex = 0;
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        if (mounted) {
          context.read<BridgeController>().onAppResumed();
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pages = [
      DashboardScreen(onNavigateTab: (i) => setState(() => _selectedIndex = i)),
      const PairingScreen(),
      const MessagesScreen(),
      const CallsScreen(),
      const SettingsScreen(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appTitle, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(child: pages[_selectedIndex]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.dashboard_outlined),
            selectedIcon: const Icon(Icons.dashboard_rounded),
            label: l10n.dashboard,
          ),
          NavigationDestination(
            icon: const Icon(Icons.qr_code_2_outlined),
            selectedIcon: const Icon(Icons.qr_code_2_rounded),
            label: l10n.pairing,
          ),
          NavigationDestination(
            icon: const Icon(Icons.sms_outlined),
            selectedIcon: const Icon(Icons.sms_rounded),
            label: l10n.messages,
          ),
          NavigationDestination(
            icon: const Icon(Icons.call_outlined),
            selectedIcon: const Icon(Icons.call_rounded),
            label: l10n.calls,
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings_rounded),
            label: l10n.settings,
          ),
        ],
      ),
    );
  }
}
