import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/l10n/app_localizations.dart';
import '../devices/bridge_controller.dart';

class MessagesScreen extends StatelessWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<BridgeController>();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    hintText: l10n.searchMessages,
                    prefixIcon: const Icon(Icons.search_rounded),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    isDense: true,
                  ),
                  onChanged: ctrl.setSmsSearchQuery,
                ),
              ),
              if (ctrl.isPrimary) ...[
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: l10n.syncHistory,
                  onPressed: () async {
                    final count = await ctrl.syncSmsHistory();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Synced $count new SMS messages')),
                      );
                    }
                  },
                  icon: const Icon(Icons.sync_rounded),
                ),
              ],
              if (ctrl.mockMode) ...[
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: l10n.simulateSms,
                  onPressed: ctrl.triggerMockSms,
                  icon: const Icon(Icons.add_comment_rounded),
                ),
              ],
            ],
          ),
        ),
        if (ctrl.isPrimary && !ctrl.smsConsent && !ctrl.mockMode)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: MaterialBanner(
              content: const Text(
                'SMS access requires your explicit consent in Settings before syncing.',
              ),
              actions: [
                TextButton(
                  onPressed: () => ctrl.setSmsConsent(true),
                  child: const Text('Grant Consent'),
                ),
              ],
            ),
          ),
        Expanded(
          child: ctrl.messages.isEmpty
              ? Center(
                  child: Text(l10n.noMessages, style: theme.textTheme.bodyMedium),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: ctrl.messages.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final sms = ctrl.messages[index];
                    final timeStr = DateTime.fromMillisecondsSinceEpoch(sms.timestampMs)
                        .toLocal()
                        .toString()
                        .substring(0, 16);
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          child: Text(
                            (sms.senderName ?? sms.senderAddress).characters.first.toUpperCase(),
                          ),
                        ),
                        title: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                sms.senderName ?? sms.senderAddress,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(timeStr, style: theme.textTheme.labelSmall),
                          ],
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(sms.body),
                        ),
                        trailing: sms.isMock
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
