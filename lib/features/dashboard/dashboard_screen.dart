import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_theme.dart';
import '../../core/l10n/app_localizations.dart';
import '../../services/websocket/bridge_ws_client.dart';
import '../devices/bridge_controller.dart';

class DashboardScreen extends StatelessWidget {
  final ValueChanged<int> onNavigateTab;

  const DashboardScreen({super.key, required this.onNavigateTab});

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<BridgeController>();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    final statusColor = ctrl.isConnected
        ? AppTheme.successGreen
        : (ctrl.clientState == ClientConnectionState.connecting ||
                ctrl.clientState == ClientConnectionState.authenticating)
            ? AppTheme.warningAmber
            : AppTheme.errorRed;

    final statusLabel = ctrl.isPrimary
        ? (ctrl.isServerRunning
            ? (ctrl.isConnected ? l10n.connected : l10n.serverRunning)
            : l10n.serverStopped)
        : (ctrl.isConnected
            ? l10n.connected
            : ctrl.clientState == ClientConnectionState.connecting
                ? l10n.connecting
                : l10n.disconnected);

    return RefreshIndicator(
      onRefresh: ctrl.refreshDeviceTelemetry,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _StatusHeroCard(
            title: l10n.connectionStatus,
            statusLabel: statusLabel,
            statusColor: statusColor,
            subtitle: ctrl.isPaired
                ? '${l10n.pairedWith}: ${ctrl.isPrimary ? (ctrl.pairingConfig?.companionDeviceName ?? "iPhone") : ctrl.pairingConfig!.primaryDeviceName}'
                : l10n.notPaired,
            lastSync: ctrl.lastSyncAt != null
                ? ctrl.lastSyncAt!.toLocal().toString().substring(11, 19)
                : l10n.never,
            lastSyncLabel: l10n.lastSync,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  icon: Icons.smartphone_rounded,
                  label: ctrl.isPrimary ? l10n.primaryDevice : l10n.companionDevice,
                  value: ctrl.deviceName,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MetricCard(
                  icon: Icons.battery_charging_full_rounded,
                  label: l10n.batteryLevel,
                  value: ctrl.batteryLevel != null ? '${ctrl.batteryLevel}%' : 'N/A',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.wifi_tethering_rounded, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'Local Network Interfaces',
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (ctrl.localInterfaces.isEmpty)
                    Text('No non-loopback IPv4 interfaces detected.',
                        style: theme.textTheme.bodySmall)
                  else
                    ...ctrl.localInterfaces.map(
                      (iface) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          iface.toString(),
                          style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.quickActions,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: ctrl.isConnected
                            ? () async {
                                final ok = await ctrl.sendTestMessage(
                                  'Hello from ${ctrl.deviceName}',
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(ok
                                          ? 'Test message delivered & acknowledged!'
                                          : 'Delivery failed or timed out.'),
                                    ),
                                  );
                                }
                              }
                            : null,
                        icon: const Icon(Icons.send_rounded, size: 18),
                        label: Text(l10n.sendTestPing),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => onNavigateTab(2),
                        icon: const Icon(Icons.sms_rounded, size: 18),
                        label: Text('${l10n.messages} (${ctrl.messages.length})'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => onNavigateTab(3),
                        icon: const Icon(Icons.call_rounded, size: 18),
                        label: Text('${l10n.calls} (${ctrl.calls.length})'),
                      ),
                    ],
                  ),
                  if (ctrl.lastTestResponse != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryBlue.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        ctrl.lastTestResponse!,
                        style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusHeroCard extends StatelessWidget {
  final String title;
  final String statusLabel;
  final Color statusColor;
  final String subtitle;
  final String lastSync;
  final String lastSyncLabel;

  const _StatusHeroCard({
    required this.title,
    required this.statusLabel,
    required this.statusColor,
    required this.subtitle,
    required this.lastSync,
    required this.lastSyncLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(title, style: theme.textTheme.labelLarge),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        statusLabel,
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(subtitle, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text('$lastSyncLabel: $lastSync', style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _MetricCard({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: AppTheme.primaryBlue),
            const SizedBox(height: 8),
            Text(label, style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Text(
              value,
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
