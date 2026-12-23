import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/brand.dart';
import '../../app/localization/l10n.dart';
import '../../app/theme/app_theme.dart';
import '../../core/errors/app_failure.dart';
import '../../core/errors/failure_messages.dart';
import '../../core/widgets/responsive.dart';
import 'homes_overview.dart';
import 'remote_service.dart';
import 'service_book.dart';
import 'service_section.dart' show diagnosticsSharerProvider;

/// One home's file for the installer: the agreement with its owner, the
/// subscription, work done from afar and on site, and the month's report.
class HomeServiceScreen extends ConsumerWidget {
  const HomeServiceScreen({super.key, required this.health});

  final HomeHealth health;

  String get _id => health.profile.id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final contract =
        ref.watch(serviceBookProvider)[_id] ?? const HomeContract();
    final locale = l10n.localeName;
    final date = DateFormat.yMd(locale);
    final money = NumberFormat.decimalPatternDigits(
      locale: locale,
      decimalDigits: 0,
    );
    final now = clock.now();
    final actions = ref.watch(remoteActionsProvider(health)).value ?? const {};

    Widget section(String title, {Widget? trailing}) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: theme.textTheme.titleMedium),
            ),
          ),
          ?trailing,
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(health.name),
        actions: [
          IconButton(
            key: const Key('serviceReport'),
            tooltip: l10n.reportSend,
            icon: const Icon(Icons.summarize_outlined),
            onPressed: () => _sendReport(context, ref, contract),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          ConstrainedContent(
            maxWidth: 720,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  [
                    health.profile.address.host,
                    if (health.haVersion != null)
                      'Home Assistant ${health.haVersion}',
                  ].join(' · '),
                  style: theme.textTheme.bodySmall,
                ),
                section(
                  l10n.contractTitle,
                  trailing: TextButton.icon(
                    key: const Key('contractEdit'),
                    onPressed: () => _editContract(context, ref, contract),
                    icon: const Icon(Icons.edit_outlined),
                    label: Text(l10n.contractEdit),
                  ),
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(
                          contract.client.isEmpty
                              ? l10n.contractNoClient
                              : contract.client,
                          style: theme.textTheme.titleMedium,
                        ),
                        if (contract.contact.isNotEmpty) Text(contract.contact),
                        if (contract.since != null)
                          Text(
                            l10n.contractSince(date.format(contract.since!)),
                          ),
                        if (contract.hasSubscription) ...[
                          Text(
                            l10n.contractFee(
                              '${money.format(contract.monthlyFee)} ${contract.currency}',
                            ),
                          ),
                          Row(
                            children: [
                              Icon(
                                contract.overdue(now)
                                    ? Icons.error_outline
                                    : Icons.check_circle_outline,
                                size: 18,
                                color: contract.overdue(now)
                                    ? context.statusColors.critical
                                    : context.statusColors.ok,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  contract.paidUntil == null
                                      ? l10n.contractNotPaid
                                      : contract.overdue(now)
                                      ? l10n.contractOverdue(
                                          date.format(contract.paidUntil!),
                                        )
                                      : l10n.contractPaidUntil(
                                          date.format(contract.paidUntil!),
                                        ),
                                  key: const Key('contractPaid'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final m in const [1, 3, 12])
                                OutlinedButton(
                                  key: ValueKey('contractPay-$m'),
                                  onPressed: () => ref
                                      .read(serviceBookProvider.notifier)
                                      .markPaid(_id, m),
                                  child: Text(l10n.contractPaidMonths(m)),
                                ),
                            ],
                          ),
                        ] else
                          Text(l10n.contractNoSubscription),
                        if (contract.notes.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            contract.notes,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                section(l10n.remoteTitle),
                if (health.failure != null)
                  Text(l10n.homesUnreachable)
                else if (actions.isEmpty)
                  Text(l10n.remoteNone, style: theme.textTheme.bodySmall)
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final a in RemoteAction.values)
                        if (actions.contains(a))
                          FilledButton.tonalIcon(
                            key: ValueKey('remote-${a.name}'),
                            onPressed: () => _remote(context, ref, a),
                            icon: Icon(switch (a) {
                              RemoteAction.backup => Icons.backup_outlined,
                              RemoteAction.updates => Icons.system_update_alt,
                              RemoteAction.restart => Icons.restart_alt,
                            }),
                            label: Text(_remoteLabel(l10n, a)),
                          ),
                    ],
                  ),
                section(
                  l10n.serviceLogTitle,
                  trailing: TextButton.icon(
                    key: const Key('serviceLogAdd'),
                    onPressed: () => _addEntry(context, ref, contract),
                    icon: const Icon(Icons.add),
                    label: Text(l10n.serviceLogAdd),
                  ),
                ),
                if (contract.entries.isEmpty)
                  Text(l10n.serviceLogEmpty, style: theme.textTheme.bodySmall),
                for (final e in contract.entries)
                  ListTile(
                    key: ValueKey('serviceEntry-${e.id}'),
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(switch (e.kind) {
                      ServiceKind.install => Icons.handyman_outlined,
                      ServiceKind.visit => Icons.directions_car_outlined,
                      ServiceKind.remote => Icons.cloud_sync_outlined,
                      ServiceKind.repair => Icons.build_outlined,
                      ServiceKind.other => Icons.notes,
                    }),
                    title: Text(e.text),
                    subtitle: Text(
                      [
                        date.format(e.at),
                        serviceKindLabel(l10n, e.kind),
                        if (e.minutes > 0) l10n.serviceLogMinutes(e.minutes),
                        if (e.charge != null)
                          '${money.format(e.charge)} ${contract.currency}',
                      ].join(' · '),
                    ),
                    trailing: IconButton(
                      tooltip: l10n.delete,
                      onPressed: () => ref
                          .read(serviceBookProvider.notifier)
                          .removeEntry(_id, e.id),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ),
                const SizedBox(height: 16),
                Text(
                  l10n.serviceBookPrivacy,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _remoteLabel(AppLocalizations l10n, RemoteAction a) => switch (a) {
    RemoteAction.backup => l10n.remoteBackup,
    RemoteAction.updates => l10n.remoteUpdates(health.updateIds.length),
    RemoteAction.restart => l10n.remoteRestart,
  };

  Future<void> _remote(
    BuildContext context,
    WidgetRef ref,
    RemoteAction a,
  ) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(_remoteLabel(l10n, a)),
        content: Text(switch (a) {
          RemoteAction.backup => l10n.remoteBackupBody(health.name),
          RemoteAction.updates => l10n.remoteUpdatesBody(
            health.name,
            health.updates.join(', '),
          ),
          RemoteAction.restart => l10n.remoteRestartBody(health.name),
        }),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const Key('remoteConfirm'),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(_remoteLabel(l10n, a)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await runRemoteAction(ref, health, a, logText: _remoteLabel(l10n, a));
      messenger.showSnackBar(SnackBar(content: Text(l10n.remoteDone)));
    } on AppFailure catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e.kind == FailureKind.authorization
                ? l10n.presenceNeedsAdmin
                : failureMessage(l10n, e),
          ),
        ),
      );
    }
  }

  Future<void> _sendReport(
    BuildContext context,
    WidgetRef ref,
    HomeContract contract,
  ) async {
    final l10n = context.l10n;
    final text = serviceReport(
      l10n,
      homeName: health.name,
      contract: contract,
      health: health,
      month: clock.now(),
      installer: Brand.support.isEmpty
          ? Brand.name(l10n)
          : '${Brand.name(l10n)} · ${Brand.support}',
    );
    try {
      await ref.read(diagnosticsSharerProvider)(
        l10n.reportSubject(health.name),
        text,
      );
    } on Object {
      await Clipboard.setData(ClipboardData(text: text));
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.serviceCopied)));
      }
    }
  }

  Future<void> _editContract(
    BuildContext context,
    WidgetRef ref,
    HomeContract c,
  ) async {
    final result = await showDialog<HomeContract>(
      context: context,
      builder: (_) => _ContractDialog(contract: c),
    );
    if (result != null) {
      await ref.read(serviceBookProvider.notifier).setContract(_id, result);
    }
  }

  Future<void> _addEntry(
    BuildContext context,
    WidgetRef ref,
    HomeContract c,
  ) async {
    final entry = await showDialog<ServiceEntry>(
      context: context,
      builder: (_) => const _EntryDialog(),
    );
    if (entry != null) {
      await ref.read(serviceBookProvider.notifier).addEntry(_id, entry);
    }
  }
}

double? _number(String text) {
  final t = text.trim().replaceAll(' ', '').replaceAll(',', '.');
  return t.isEmpty ? null : double.tryParse(t);
}

class _ContractDialog extends StatefulWidget {
  const _ContractDialog({required this.contract});

  final HomeContract contract;

  @override
  State<_ContractDialog> createState() => _ContractDialogState();
}

class _ContractDialogState extends State<_ContractDialog> {
  late final _client = TextEditingController(text: widget.contract.client);
  late final _contact = TextEditingController(text: widget.contract.contact);
  late final _fee = TextEditingController(
    text: widget.contract.monthlyFee?.toStringAsFixed(0) ?? '',
  );
  late final _currency = TextEditingController(text: widget.contract.currency);
  late final _notes = TextEditingController(text: widget.contract.notes);

  @override
  void dispose() {
    for (final c in [_client, _contact, _fee, _currency, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget field(
      TextEditingController c,
      String label, {
      Key? key,
      TextInputType? type,
      int lines = 1,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        key: key,
        controller: c,
        keyboardType: type,
        maxLines: lines,
        decoration: InputDecoration(labelText: label),
      ),
    );
    return AlertDialog(
      title: Text(l10n.contractTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            field(
              _client,
              l10n.contractClient,
              key: const Key('contractClient'),
            ),
            field(_contact, l10n.contractContact),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: field(
                    _fee,
                    l10n.contractFeeLabel,
                    key: const Key('contractFeeField'),
                    type: const TextInputType.numberWithOptions(decimal: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: field(_currency, l10n.contractCurrency)),
              ],
            ),
            field(_notes, l10n.contractNotes, lines: 3),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('contractSave'),
          onPressed: () => Navigator.of(context).pop(
            widget.contract.copyWith(
              client: _client.text.trim(),
              contact: _contact.text.trim(),
              monthlyFee: () => _number(_fee.text),
              currency: _currency.text.trim().isEmpty
                  ? 'RSD'
                  : _currency.text.trim(),
              notes: _notes.text.trim(),
              since: () => widget.contract.since ?? clock.now(),
            ),
          ),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

class _EntryDialog extends StatefulWidget {
  const _EntryDialog();

  @override
  State<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<_EntryDialog> {
  ServiceKind _kind = ServiceKind.visit;
  final _text = TextEditingController();
  final _minutes = TextEditingController();
  final _charge = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    _minutes.dispose();
    _charge.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.serviceLogAdd),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            DropdownButtonFormField<ServiceKind>(
              initialValue: _kind,
              decoration: InputDecoration(labelText: l10n.serviceLogKind),
              items: [
                for (final k in ServiceKind.values)
                  DropdownMenuItem(
                    value: k,
                    child: Text(serviceKindLabel(l10n, k)),
                  ),
              ],
              onChanged: (k) => setState(() => _kind = k ?? _kind),
            ),
            TextField(
              key: const Key('serviceLogText'),
              controller: _text,
              maxLines: 3,
              decoration: InputDecoration(labelText: l10n.serviceLogText),
            ),
            TextField(
              controller: _minutes,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l10n.serviceLogMinutesLabel,
              ),
            ),
            TextField(
              key: const Key('serviceLogCharge'),
              controller: _charge,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(labelText: l10n.serviceLogCharge),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('serviceLogSave'),
          onPressed: () {
            if (_text.text.trim().isEmpty) return;
            Navigator.of(context).pop(
              ServiceEntry(
                id: '${clock.now().microsecondsSinceEpoch}',
                at: clock.now(),
                kind: _kind,
                text: _text.text.trim(),
                minutes: int.tryParse(_minutes.text.trim()) ?? 0,
                charge: _number(_charge.text),
              ),
            );
          },
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
