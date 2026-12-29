import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/app/app.dart';
import 'package:open_smart_home/app/router/app_router.dart';
import 'package:open_smart_home/features/automations/domain/moods.dart';
import 'package:open_smart_home/features/devices/application/device_providers.dart';
import 'package:open_smart_home/integrations/home_assistant/home_assistant_providers.dart';

import '../widgets/app_widget_test.dart'
    show en, goTo, pumpApp, settle, tapKey, unmount;

void main() {
  testWidgets('moods touch no sockets, locks, doors or heating', (
    tester,
  ) async {
    await pumpApp(tester, signedIn: true);
    await settle(tester, 10);
    final c = ProviderScope.containerOf(
      tester.element(find.byType(SmartHomeApp)),
    );
    final devices = c.read(homeSnapshotProvider).devices.values;
    for (final m in Mood.values) {
      final set = moodEntities(m, devices, roomId: 'living_room');
      expect(set, isNotEmpty, reason: m.name);
      expect(
        {for (final id in set.keys) id.split('.').first},
        everyElement(isIn(['light', 'cover', 'media_player'])),
        reason: m.name,
      );
      expect(set.keys, isNot(contains('cover.garage_door')));
      expect(set.keys, isNot(contains('cover.driveway_gate')));
      // Lights that are out of reach are not promised either.
      for (final id in set.keys) {
        expect(devices.firstWhere((d) => d.sourceId == id).available, isTrue);
      }
    }
    await unmount(tester);
  });

  testWidgets('a try puts the lights back; saving makes a scene', (
    tester,
  ) async {
    await pumpApp(tester, signedIn: true, size: const Size(800, 1800));
    await settle(tester, 10);
    final server = ProviderScope.containerOf(
      tester.element(find.byType(SmartHomeApp)),
    ).read(mockHomeAssistantServerProvider);
    const light = 'light.living_room_main';
    Object? brightness() => server.attributesForTest(light)['brightness'];
    final before = brightness();

    await goTo(tester, AppRoutes.scenes);
    await settle(tester, 4);
    await tapKey(tester, 'openMoods');
    await settle(tester, 4);
    await tapKey(tester, 'moodRoom-living_room');
    await tapKey(tester, 'moodTry-film');
    await settle(tester, 4);
    expect(brightness(), 26);
    await tester.pump(const Duration(seconds: 10));
    await settle(tester, 4);
    expect(brightness(), before);

    // Leaving in the middle puts them back too.
    await tapKey(tester, 'moodTry-film');
    await settle(tester, 4);
    expect(brightness(), 26);
    await tester.pageBack();
    await settle(tester, 8);
    expect(brightness(), before);

    await tapKey(tester, 'openMoods');
    await settle(tester, 4);
    await tapKey(tester, 'moodRoom-living_room');
    await tapKey(tester, 'moodSave-film');
    await settle(tester, 8);
    final saved = server.scenes.values.singleWhere(
      (s) => '${s['name']}'.startsWith('${en.moodFilm} – '),
    );
    expect((saved['entities']! as Map)[light], containsPair('brightness', 26));
    expect(brightness(), before);
    expect(find.text(en.moodHave), findsOneWidget);
    await unmount(tester);
  });
}
