import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/l10n/app_localizations.dart';
import '../../data/models/device_role.dart';
import '../devices/bridge_controller.dart';

class PairingScreen extends StatefulWidget {
  const PairingScreen({super.key});

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  String? _selectedIp;

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<BridgeController>();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    final ips = ctrl.localInterfaces.map((e) => e.ipAddress).toList();
    if (_selectedIp != null && !ips.contains(_selectedIp)) {
      _selectedIp = null;
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.selectRole,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                SegmentedButton<DeviceRole>(
                  segments: [
                    ButtonSegment(
                      value: DeviceRole.primaryAndroid,
                      icon: const Icon(Icons.android_rounded),
                      label: Text(l10n.primaryDevice),
                    ),
                    ButtonSegment(
                      value: DeviceRole.companionIos,
                      icon: const Icon(Icons.phone_iphone_rounded),
                      label: Text(l10n.companionDevice),
                    ),
                  ],
                  selected: {ctrl.role},
                  onSelectionChanged: (selection) => ctrl.setRole(selection.first),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (ctrl.isPrimary) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Primary Hotspot Server',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  if (ips.isNotEmpty)
                    DropdownButtonFormField<String>(
                      initialValue: _selectedIp ?? ips.first,
                      decoration: const InputDecoration(
                        labelText: 'Detected Local IPv4',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: ips
                          .map((ip) => DropdownMenuItem(value: ip, child: Text(ip)))
                          .toList(),
                      onChanged: (val) => setState(() => _selectedIp = val),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: ctrl.isServerRunning
                              ? null
                              : () => ctrl.generatePairingAndStartServer(overrideIp: _selectedIp),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: Text(l10n.startServer),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: ctrl.isServerRunning ? ctrl.stopPrimaryServer : null,
                          icon: const Icon(Icons.stop_rounded),
                          label: Text(l10n.stopServer),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (ctrl.pairingConfig != null) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text('Scan on iPhone Companion',
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: QrImageView(
                        data: ctrl.pairingConfig!.toQrString(),
                        size: 210,
                        backgroundColor: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      ctrl.pairingConfig!.wsUrl,
                      style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(text: ctrl.pairingConfig!.toQrString()),
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Pairing payload copied to clipboard')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('Copy Pairing JSON'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ] else ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Pair with Primary Android',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => _openQrScanner(context, ctrl),
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                    label: Text(l10n.scanQr),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => _openManualPairDialog(context, ctrl),
                    icon: const Icon(Icons.keyboard_rounded),
                    label: Text(l10n.manualPair),
                  ),
                  if (ctrl.isPaired) ...[
                    const Divider(height: 24),
                    Text('${l10n.pairedWith}: ${ctrl.pairingConfig!.primaryDeviceName}'),
                    Text(
                      ctrl.pairingConfig!.wsUrl,
                      style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: ctrl.connectCompanion,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Reconnect'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => ctrl.unpair(),
                            icon: const Icon(Icons.link_off_rounded),
                            label: Text(l10n.unpairDevice),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _openQrScanner(BuildContext context, BridgeController ctrl) async {
    final scanned = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.65,
        child: Column(
          children: [
            AppBar(
              title: const Text('Scan Pairing QR'),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            Expanded(
              child: MobileScanner(
                onDetect: (capture) {
                  final code = capture.barcodes.firstOrNull?.rawValue;
                  if (code != null && code.isNotEmpty) {
                    Navigator.pop(ctx, code);
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );

    if (scanned != null && context.mounted) {
      try {
        await ctrl.pairWithQrString(scanned);
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Invalid QR payload: $e')),
          );
        }
      }
    }
  }

  Future<void> _openManualPairDialog(BuildContext context, BridgeController ctrl) async {
    final textController = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Paste Pairing JSON'),
        content: TextField(
          controller: textController,
          maxLines: 5,
          decoration: const InputDecoration(
            hintText: '{"v":"1.0.0","pairId":...}',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, textController.text.trim()),
            child: const Text('Pair'),
          ),
        ],
      ),
    );

    if (raw != null && raw.isNotEmpty && context.mounted) {
      try {
        await ctrl.pairWithQrString(raw);
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Pairing failed: $e')),
          );
        }
      }
    }
  }
}
