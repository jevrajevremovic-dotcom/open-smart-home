import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:open_smart_home/app/app.dart';
import 'package:open_smart_home/app/localization/generated/app_localizations_en.dart';
import 'package:open_smart_home/app/router/app_router.dart';
import 'package:open_smart_home/core/network/server_address.dart';
import 'package:open_smart_home/features/authentication/data/server_profile.dart';
import 'package:open_smart_home/features/installer/homes_overview.dart';
import 'package:open_smart_home/core/errors/app_failure.dart';
import 'package:open_smart_home/features/installer/offer_screen.dart';
import 'package:open_smart_home/features/installer/remote_service.dart';
import 'package:open_smart_home/features/installer/service_book.dart';
import 'package:open_smart_home/features/installer/service_section.dart';
import 'package:open_smart_home/integrations/home_assistant/models/ha_models.dart';
import 'package:open_smart_home/integrations/home_assistant/home_assistant_providers.dart';

import '../helpers.dart';
import '../widgets/app_widget_test.dart'
    show goTo, pumpApp, settle, tapKey, unmount;

final _l10n = AppLocalizationsEn();
final _profile = ServerProfile(
  address: (ServerAddress.parse(
    'http://kuca-a.local:8123',
  ) as ValidServerAddress).address,
);

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  test('subscription: paid months, overdue, survives a round trip', () {
    expect(extendPaid(null, 1, DateTime(2026, 12, 21)), DateTime(2027, 1, 21));
    expect(
      extendPaid(DateTime(2027, 1, 31), 1, DateTime(2026, 12, 21)),
      DateTime(2027, 2, 28),
      reason: 'the day is clamped to the month',
    );
    expect(
      extendPaid(DateTime(2026, 10, 1), 3, DateTime(2026, 12, 21)),
      DateTime(2027, 3, 21),
      reason: 'already overdue: from today',
    );
    final c = HomeContract(
      client: 'Petrović',
      monthlyFee: 1500,
      paidUntil: DateTime(2026, 12, 20),
      entries: [
        ServiceEntry(
          id: '1',
          at: DateTime(2026, 12, 3),
          kind: ServiceKind.visit,
          text: 'Zamena baterije u senzoru vrata',
          minutes: 20,
          charge: 800,
        ),
      ],
    );
    expect(c.overdue(DateTime(2026, 12, 20, 23)), isFalse);
    expect(c.overdue(DateTime(2026, 12, 21)), isTrue);
    final back = HomeContract.fromJson(c.toJson());
    expect(back.client, 'Petrović');
    expect(back.entries.single.charge, 800);
    expect(back.paidUntil, DateTime(2026, 12, 20));
  });

  test('the monthly report and the quote, as text', () {
    final report = serviceReport(
      _l10n,
      homeName: 'Kuća A',
      contract: HomeContract(
        client: 'Petrović',
        monthlyFee: 1500,
        paidUntil: DateTime(2027, 1, 20),
        entries: [
          ServiceEntry(
            id: '1',
            at: DateTime(2026, 12, 3),
            kind: ServiceKind.visit,
            text: 'Battery in the door sensor',
            charge: 800,
          ),
          ServiceEntry(
            id: '2',
            at: DateTime(2026, 11, 3),
            kind: ServiceKind.remote,
            text: 'Last month',
          ),
        ],
      ),
      health: summarizeHome('Kuća A', _profile, const []),
      month: DateTime(2026, 12, 21),
      installer: 'Pametna Kuća Jagodina',
    );
    expect(report, contains('Kuća A'));
    expect(report, contains('Battery in the door sensor'));
    expect(report, isNot(contains('Last month')));
    expect(report, contains(_l10n.reportCharges('800 RSD')));
    expect(report, contains('Pametna Kuća Jagodina'));

    final offer = offerText(
      _l10n,
      prices: const PriceList(
        items: [PriceItem('Server', 25000), PriceItem('Door sensor', 1500)],
        hourly: 3000,
        monthly: 1500,
      ),
      quantities: const {'Server': 1, 'Door sensor': 3},
      hours: 4,
      client: 'Petrović',
      date: DateTime(2026, 12, 21),
      installer: 'X',
    );
    expect(offer, contains('Door sensor: 3 × 1,500 RSD = 4,500 RSD'));
    expect(offer, contains(_l10n.offerTotal('41,500 RSD')));
    expect(offer, contains(_l10n.offerMonthly('1,500 RSD')));
  });

  testWidgets('overview → service: agreement, payment, backup from afar, '
      'log, report; then a quote', (tester) async {
    final shared = <(String, String)>[];
    await pumpApp(
      tester,
      signedIn: true,
      size: const Size(800, 1600),
      overrides: [
        diagnosticsSharerProvider.overrideWithValue(
          (subject, text) async => shared.add((subject, text)),
        ),
      ],
    );
    await settle(tester, 10);
    final c = ProviderScope.containerOf(
      tester.element(find.byType(SmartHomeApp)),
    );
    final server = c.read(mockHomeAssistantServerProvider);
    await goTo(tester, AppRoutes.settingsSection('server'));
    await tapKey(tester, 'homesOverview');
    await settle(tester, 10);
    final home = c.read(homesOverviewProvider).value!.single;
    await tapKey(tester, 'homeService-${home.profile.id}');
    await settle(tester, 8);

    await tapKey(tester, 'contractEdit');
    await settle(tester, 3);
    await tester.enterText(find.byKey(const Key('contractClient')), 'Petrović');
    await tester.enterText(find.byKey(const Key('contractFeeField')), '1500');
    await tapKey(tester, 'contractSave');
    await settle(tester, 3);
    expect(find.text('Petrović'), findsOneWidget);
    await tapKey(tester, 'contractPay-3');
    await settle(tester, 2);
    final paid = c.read(serviceBookProvider)[home.profile.id]!.paidUntil!;
    expect(paid.isAfter(clock.now().add(const Duration(days: 85))), isTrue);

    await tapKey(tester, 'remote-backup');
    await settle(tester, 2);
    await tapKey(tester, 'remoteConfirm');
    await settle(tester, 8);
    expect(server.remoteCalls, ['backup.create_automatic']);
    expect(find.text(_l10n.remoteBackup), findsWidgets, reason: 'in the log');

    await tapKey(tester, 'serviceLogAdd');
    await settle(tester, 3);
    await tester.enterText(
      find.byKey(const Key('serviceLogText')),
      'Replaced the door sensor battery',
    );
    await tester.enterText(find.byKey(const Key('serviceLogCharge')), '800');
    await tapKey(tester, 'serviceLogSave');
    await settle(tester, 3);
    await tapKey(tester, 'serviceReport');
    await settle(tester, 3);
    final (subject, text) = shared.last;
    expect(subject, _l10n.reportSubject(home.name));
    expect(text, contains('Replaced the door sensor battery'));
    expect(text, contains('Petrović'));

    // Back to the overview: the client is on the card.
    await tester.pageBack();
    await settle(tester, 4);
    expect(find.textContaining('Petrović'), findsWidgets);

    await tapKey(tester, 'homesOffer');
    await settle(tester, 4);
    await tester.tap(find.text(_l10n.offerNoPrices));
    await settle(tester, 3);
    await tester.enterText(
      find.byKey(const Key('offerPriceLines')),
      'Server; 25000\nDoor sensor; 1500',
    );
    await tester.enterText(find.byKey(const Key('offerHourly')), '3000');
    await tapKey(tester, 'offerPricesSave');
    await settle(tester, 3);
    await tapKey(tester, 'offerMore-Server');
    await tapKey(tester, 'offerMore-Door sensor');
    await tapKey(tester, 'offerMore-Door sensor');
    await settle(tester, 2);
    await tapKey(tester, 'offerSend');
    await settle(tester, 3);
    expect(shared.last.$2, contains(_l10n.offerTotal('28,000 RSD')));
    await unmount(tester);
  });

  test('the watch tells only what got worse', () async {
    final c = ProviderContainer.test(overrides: await testOverrides());
    final watch = c.read(homesWatchProvider.notifier);
    await watch.set(true);
    final now = clock.now();
    final fine = summarizeHome('A', _profile, [
      HaEntityState(
        entityId: 'sensor.backup_last_successful_automatic_backup',
        state: now.toUtc().toIso8601String(),
        attributes: const {},
      ),
    ]);
    final down = HomeHealth(
      name: 'A',
      profile: _profile,
      failure: FailureKind.network,
    );
    expect(fine.level(now), HomeLevel.ok);
    expect(await watch.changed([fine], now), isEmpty);
    expect((await watch.changed([down], now)).single.name, 'A');
    expect(await watch.changed([down], now), isEmpty, reason: 'once');
    expect(await watch.changed([fine], now), isEmpty, reason: 'better');
  });
}
