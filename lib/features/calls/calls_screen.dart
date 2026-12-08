import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_theme.dart';
import '../../core/l10n/app_localizations.dart';
import '../../data/models/call_event_model.dart';
import '../devices/bridge_controller.dart';

class CallsScreen extends StatelessWidget {
  const CallsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<BridgeController>();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Card(
            color: AppTheme.primaryBlue.withValues(alpha: 0.08),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, size: 20, color: AppTheme.primaryBlue),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l10n.voiceArchitectureNote,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  if (ctrl.mockMode)
                    IconButton.filledTonal(
                      tooltip: l10n.simulateCall,
                      onPressed: () => ctrl.triggerMockCall(state: CallStateType.ringing),
                      icon: const Icon(Icons.add_call),
                    ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: ctrl.calls.isEmpty
              ? Center(child: Text(l10n.noCalls, style: theme.textTheme.bodyMedium))
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: ctrl.calls.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final call = ctrl.calls[index];
                    final isMissed = call.state == CallStateType.missed;
                    final icon = isMissed
                        ? Icons.call_missed_rounded
                        : call.state == CallStateType.ringing
                            ? Icons.ring_volume_rounded
                            : Icons.call_rounded;
                    final color = isMissed ? AppTheme.errorRed : AppTheme.primaryBlue;
                    final timeStr = DateTime.fromMillisecondsSinceEpoch(call.timestampMs)
                        .toLocal()
                        .toString()
                        .substring(0, 16);

                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: color.withValues(alpha: 0.14),
                          child: Icon(icon, color: color),
                        ),
                        title: Text(
                          call.callerName ?? call.callerNumber,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text('${call.state.wireName.toUpperCase()} • $timeStr'),
                        trailing: call.isMock
                            ? const Chip(
                                label: Text('MOCK', style: TextStyle(fontSize: 10)),
                                visualDensity: VisualDensity.compact,
                              )
                            : null,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
