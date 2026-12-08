import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/l10n/app_localizations.dart';
import '../devices/bridge_controller.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<BridgeController>();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.language_rounded),
                title: Text(l10n.language),
                trailing: DropdownButton<String>(
                  value: ctrl.locale.languageCode,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(value: 'en', child: Text('English')),
                    DropdownMenuItem(value: 'ar', child: Text('العربية')),
                  ],
                  onChanged: (code) {
                    if (code != null) ctrl.setLocale(Locale(code));
                  },
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.brightness_6_rounded),
                title: Text(l10n.themeMode),
                trailing: DropdownButton<ThemeMode>(
                  value: ctrl.themeMode,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(value: ThemeMode.system, child: Text('System')),
                    DropdownMenuItem(value: ThemeMode.light, child: Text('Light')),
                    DropdownMenuItem(value: ThemeMode.dark, child: Text('Dark')),
                  ],
                  onChanged: (mode) {
                    if (mode != null) ctrl.setThemeMode(mode);
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.sms_rounded),
                title: Text(l10n.smsConsentTitle),
                subtitle: const Text('Explicit user consent to read & forward SMS'),
                value: ctrl.smsConsent,
                onChanged: ctrl.setSmsConsent,
              ),
              const Divider(height: 1),
              SwitchListTile(
                secondary: const Icon(Icons.call_rounded),
                title: Text(l10n.callConsentTitle),
                subtitle: const Text('Explicit user consent to detect & forward call alerts'),
                value: ctrl.callConsent,
                onChanged: ctrl.setCallConsent,
              ),
              const Divider(height: 1),
              SwitchListTile(
                secondary: const Icon(Icons.science_rounded),
                title: Text(l10n.mockMode),
                subtitle: const Text('Simulate SMS & calls without a SIM card'),
                value: ctrl.mockMode,
                onChanged: ctrl.setMockMode,
              ),
              if (Platform.isAndroid) ...[
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.battery_saver_rounded),
                  title: const Text('Battery Optimization'),
                  subtitle: const Text('Allow background hotspot server on Android 11'),
                  onTap: ctrl.nativeBridge.requestBatteryOptimizationExemption,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.delete_sweep_rounded),
                title: const Text('Clear Local Message & Call Cache'),
                onTap: () async {
                  await ctrl.database.clearAll();
                  await ctrl.refreshLocalData();
                },
              ),
              if (ctrl.isPaired) ...[
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.link_off_rounded, color: Colors.redAccent),
                  title: Text(l10n.unpairDevice,
                      style: const TextStyle(color: Colors.redAccent)),
                  onTap: () => ctrl.unpair(),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      l10n.diagnosticLogs,
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    TextButton(
                      onPressed: ctrl.logger.clear,
                      child: const Text('Clear'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (ctrl.logger.entries.isEmpty)
                  Text('No log entries yet.', style: theme.textTheme.bodySmall)
                else
                  ...ctrl.logger.entries.take(25).map(
                        (e) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            e.format(),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontFamily: 'monospace',
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
