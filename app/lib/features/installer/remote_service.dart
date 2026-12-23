import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/localization/l10n.dart';
import '../../app/router/app_router.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/storage/credential_store.dart';
import '../../integrations/home_assistant/api/home_assistant_api.dart';
import '../../integrations/home_assistant/auth/ha_auth_client.dart';
import '../../integrations/home_assistant/home_assistant_providers.dart';
import '../alerts/alert_notifications.dart';
import '../authentication/application/access_token_manager.dart';
import '../authentication/data/server_profile.dart';
import 'homes_overview.dart';
import 'homes_overview_screen.dart';
import 'service_book.dart';

/// What the installer can do to a home from afar. Each is a documented
/// Home Assistant action, offered only when that home has it, and needs
/// an administrator sign-in there.
enum RemoteAction {
  /// `backup.create_automatic` (HA 2025.1+): a backup now, with the
  /// home's own automatic-backup settings (where, encryption).
  backup('backup', 'create_automatic'),

  /// `update.install` on the pending updates.
  updates('update', 'install'),

  /// `homeassistant.restart`.
  restart('homeassistant', 'restart');

  const RemoteAction(this.domain, this.service);

  final String domain;
  final String service;
}

/// What it takes to reach any saved home: the API factory, the stored
/// sign-ins and the OAuth clients.
typedef HomesAccess = (
  HomeAssistantApiFactory,
  CredentialStore,
  HaAuthClient Function(ServerProfile),
);

HomesAccess homesAccess(WidgetRef ref) => (
  ref.read(homeAssistantApiFactoryProvider),
  ref.read(credentialStoreProvider),
  ref.read(haAuthClientFactoryProvider),
);

/// The REST client for another saved home, with its own stored sign-in;
/// through the remote address when [remote].
HomeAssistantApi apiForHome(
  HomesAccess access,
  ServerProfile profile, {
  bool remote = false,
}) {
  final (factory, store, auth) = access;
  final via = remote && profile.remoteAddress != null
      ? profile.via(profile.remoteAddress!)
      : profile;
  return factory(
    via,
    AccessTokenManager(
      serverId: profile.id,
      store: store,
      authClient: () => auth(profile),
    ).accessToken,
  );
}

/// Which [RemoteAction]s a home offers (from `GET /api/services`).
final remoteActionsProvider = FutureProvider.autoDispose
    .family<Set<RemoteAction>, HomeHealth>((ref, home) async {
      if (home.failure != null) return const {};
      final api = apiForHome(
        (
          ref.read(homeAssistantApiFactoryProvider),
          ref.read(credentialStoreProvider),
          ref.read(haAuthClientFactoryProvider),
        ),
        home.profile,
        remote: home.viaRemote,
      );
      try {
        final services = await api.fetchServices();
        return {
          for (final a in RemoteAction.values)
            if (services[a.domain]?.contains(a.service) ?? false)
              if (a != RemoteAction.updates || home.updateIds.isNotEmpty) a,
        };
      } finally {
        api.close();
      }
    });

/// Runs [action] on [home] and writes it into the home's service log.
/// Throws `AppFailure` (e.g. not an administrator there).
Future<void> runRemoteAction(
  WidgetRef ref,
  HomeHealth home,
  RemoteAction action, {
  required String logText,
}) async {
  final api = apiForHome(
    homesAccess(ref),
    home.profile,
    remote: home.viaRemote,
  );
  try {
    await api.callService(
      action.domain,
      action.service,
      data: action == RemoteAction.updates
          ? {'entity_id': home.updateIds}
          : const {},
    );
  } finally {
    api.close();
  }
  await ref
      .read(serviceBookProvider.notifier)
      .addEntry(
        home.profile.id,
        ServiceEntry(
          id: '${clock.now().microsecondsSinceEpoch}',
          at: clock.now(),
          kind: ServiceKind.remote,
          text: logText,
        ),
      );
}

/// The month's service report for the home's owner, as plain text to
/// send (mail, Viber…): how the home is doing, what was done, the
/// subscription. Names and counts only.
String serviceReport(
  AppLocalizations l10n, {
  required String homeName,
  required HomeContract contract,
  required HomeHealth? health,
  required DateTime month,
  required String installer,
}) {
  final locale = l10n.localeName;
  final date = DateFormat.yMd(locale);
  final from = DateTime(month.year, month.month);
  final to = DateTime(month.year, month.month + 1);
  final done = [
    for (final e in contract.entries.reversed)
      if (!e.at.isBefore(from) && e.at.isBefore(to)) e,
  ];
  final money = NumberFormat.decimalPatternDigits(
    locale: locale,
    decimalDigits: 0,
  );
  final charges = done.fold<double>(0, (a, e) => a + (e.charge ?? 0));
  final h = health;
  return [
    l10n.reportTitle(homeName, DateFormat.yMMMM(locale).format(month)),
    if (contract.client.isNotEmpty) l10n.reportFor(contract.client),
    '',
    l10n.reportState,
    if (h == null || h.failure != null)
      '- ${l10n.homesUnreachable}'
    else ...[
      '- ${h.unavailable.isEmpty ? l10n.homesAllDevicesOk : l10n.homesUnavailable(h.unavailable.length, h.unavailable.join(', '))}',
      if (h.lowBatteries.isNotEmpty)
        '- ${l10n.homesLowBatteries(h.lowBatteries.join(', '))}',
      '- ${!h.backupKnown
          ? l10n.homesBackupUnknown
          : h.lastBackup == null
          ? l10n.homesBackupNever
          : l10n.homesBackupAt(date.format(h.lastBackup!))}',
      if (h.updates.isNotEmpty)
        '- ${l10n.homesUpdates(h.updates.length, h.updates.join(', '))}',
    ],
    '',
    l10n.reportDone,
    if (done.isEmpty) '- ${l10n.reportNothingDone}',
    for (final e in done)
      '- ${date.format(e.at)} · ${serviceKindLabel(l10n, e.kind)}: ${e.text}'
          '${e.charge != null ? ' (${money.format(e.charge)} ${contract.currency})' : ''}',
    if (charges > 0)
      l10n.reportCharges('${money.format(charges)} ${contract.currency}'),
    if (contract.hasSubscription) ...[
      '',
      l10n.reportSubscription(
        '${money.format(contract.monthlyFee)} ${contract.currency}',
        contract.paidUntil == null ? '—' : date.format(contract.paidUntil!),
      ),
    ],
    '',
    installer,
  ].join('\n');
}

String serviceKindLabel(AppLocalizations l10n, ServiceKind k) => switch (k) {
  ServiceKind.install => l10n.serviceKindInstall,
  ServiceKind.visit => l10n.serviceKindVisit,
  ServiceKind.remote => l10n.serviceKindRemote,
  ServiceKind.repair => l10n.serviceKindRepair,
  ServiceKind.other => l10n.serviceKindOther,
};

/// Payload of a "home needs a look" notification (opens the overview).
const homesWatchPayload = 'osh:homes';

/// Opt-in: every half hour while the app runs, the installer's homes are
/// checked, and a notification says when one stops answering or starts
/// to need a look (once per change, not every half hour).
class HomesWatch extends Notifier<bool> {
  static const _key = 'installer.watch';

  @override
  bool build() =>
      ref.watch(appPreferencesProvider).readJson(_key)?['enabled'] == true;

  Map<String, String> get _last => {
    for (final MapEntry(:key, :value)
        in ((ref.read(appPreferencesProvider).readJson(_key)?['levels']
                    as Map?) ??
                const {})
            .entries)
      '$key': '$value',
  };

  Future<void> set(bool enabled) async {
    state = enabled;
    await ref
        .read(appPreferencesProvider)
        .writeJson(_key, enabled ? {'enabled': true, 'levels': _last} : null);
  }

  /// The homes whose level got worse since the last check, and remembers
  /// the new levels.
  Future<List<HomeHealth>> changed(List<HomeHealth> homes, DateTime now) async {
    final last = _last;
    final worse = [
      for (final h in homes)
        if (h.level(now).index >
            (HomeLevel.values.asNameMap()[last[h.profile.id]]?.index ?? 0))
          h,
    ];
    await ref.read(appPreferencesProvider).writeJson(_key, {
      'enabled': state,
      'levels': {for (final h in homes) h.profile.id: h.level(now).name},
    });
    return worse;
  }
}

final homesWatchProvider = NotifierProvider<HomesWatch, bool>(HomesWatch.new);

/// Below MaterialApp: runs the [HomesWatch] checks.
class HomesWatchHost extends ConsumerStatefulWidget {
  const HomesWatchHost({super.key, required this.child});

  final Widget child;

  static const every = Duration(minutes: 30);

  @override
  ConsumerState<HomesWatchHost> createState() => _HomesWatchHostState();
}

class _HomesWatchHostState extends ConsumerState<HomesWatchHost> {
  Timer? _timer;
  StreamSubscription<NotificationTap>? _taps;
  bool _busy = false;

  void _sync() {
    final on = ref.read(homesWatchProvider);
    if (!on) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (_timer != null) return;
    final notifier = ref.read(alertNotifierProvider);
    unawaited(notifier.initialize());
    _taps ??= notifier.taps.listen((t) {
      if (t.payload != homesWatchPayload) return;
      final navigator = ref
          .read(routerProvider)
          .routerDelegate
          .navigatorKey
          .currentState;
      if (navigator != null) {
        unawaited(
          navigator.push(
            MaterialPageRoute<void>(
              builder: (_) => const HomesOverviewScreen(),
            ),
          ),
        );
      }
    });
    _timer = Timer.periodic(HomesWatchHost.every, (_) => _check());
    unawaited(_check());
  }

  Future<void> _check() async {
    if (_busy || !mounted) return;
    _busy = true;
    try {
      ref.invalidate(homesOverviewProvider);
      final keep = ref.listenManual(homesOverviewProvider, (_, _) {});
      final List<HomeHealth> homes;
      try {
        homes = await ref.read(homesOverviewProvider.future);
      } finally {
        keep.close();
      }
      if (!mounted) return;
      final l10n = context.l10n;
      final now = clock.now();
      for (final h
          in await ref.read(homesWatchProvider.notifier).changed(homes, now)) {
        await ref
            .read(alertNotifierProvider)
            .showMessage(
              'osh_home_${h.profile.id}',
              h.name,
              h.level(now) == HomeLevel.down
                  ? l10n.homesWatchDown
                  : l10n.homesWatchAttention,
              payload: homesWatchPayload,
            );
      }
    } on Object {
      // Next time.
    } finally {
      _busy = false;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sync();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_taps?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(homesWatchProvider, (_, _) => _sync());
    return widget.child;
  }
}
