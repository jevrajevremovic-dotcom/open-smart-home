import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/app/app.dart';
import 'package:open_smart_home/app/router/app_router.dart';
import 'package:open_smart_home/features/devices/application/device_providers.dart';
import 'package:open_smart_home/features/devices/domain/smart_home_device.dart';
import 'package:open_smart_home/features/rooms/domain/room_guide.dart';
import 'package:open_smart_home/integrations/home_assistant/home_assistant_providers.dart';
import 'package:open_smart_home/integrations/home_assistant/mappers/ha_device_mapper.dart';
import 'package:open_smart_home/integrations/home_assistant/models/ha_models.dart';
import 'package:open_smart_home/integrations/home_assistant/models/ha_registry.dart';

import '../widgets/app_widget_test.dart'
    show en, goTo, pumpApp, settle, tapKey, unmount;

SmartHomeDevice _named(String name) => const HaDeviceMapper().map(
  HaEntityState(
    entityId: 'light.a',
    state: 'on',
    attributes: {'friendly_name': name},
  ),
  HaRegistries.empty,
);

void main() {
  test('a name speaks of its room, also without the accents', () {
    const rooms = [
      Room(id: 'k', name: 'Kupatilo'),
      Room(id: 'mk', name: 'Malo kupatilo'),
      Room(id: 'd', name: 'Dečja soba'),
    ];
    expect(suggestedRoom('Lampa malo kupatilo', rooms)?.id, 'mk');
    expect(suggestedRoom('decja_soba_plafon', rooms)?.id, 'd');
    expect(suggestedRoom('Kupatilski ventilator', rooms), isNull);
    expect(suggestedRoom('Lampa', rooms), isNull);
  });

  test('a price or the alarm is not asked for a room', () {
    SmartHomeDevice of(String id) => const HaDeviceMapper().map(
      HaEntityState(entityId: id, state: '1', attributes: const {}),
      HaRegistries.empty,
    );
    expect(belongsInRoom(of('sensor.price')), isFalse);
    expect(belongsInRoom(of('alarm_control_panel.home')), isFalse);
    expect(belongsInRoom(of('input_number.night')), isFalse);
    expect(belongsInRoom(of('light.group')), isTrue);
  });

  test('codes are told from names', () {
    for (final n in [
      '0x00158d0001020304',
      '_TZ3000_abcd1234',
      'TS0601 switch',
      'lumi_weather_2',
      '00:15:8d:00:01',
    ]) {
      expect(hasTechnicalName(_named(n)), isTrue, reason: n);
    }
    for (final n in ['Lampa kod kauča', 'TV', 'Svetlo 2', 'Klima']) {
      expect(hasTechnicalName(_named(n)), isFalse, reason: n);
    }
  });

  testWidgets('a light blinks, ends as it was and gets its room', (
    tester,
  ) async {
    await pumpApp(tester, signedIn: true, size: const Size(800, 1600));
    await settle(tester, 10);
    final c = ProviderScope.containerOf(
      tester.element(find.byType(SmartHomeApp)),
    );
    final server = c.read(mockHomeAssistantServerProvider);
    const light = 'light.living_room_main';
    String? room() => c.read(homeSnapshotProvider).devices[light]!.roomId;
    server.updateDevice('d_living_main', setArea: true);
    server.updateDevice('d_hall_motion', setArea: true);
    await settle(tester, 8);
    expect(room(), isNull);

    await goTo(tester, AppRoutes.rooms);
    await settle(tester, 4);
    await tapKey(tester, 'openRoomGuide');
    await settle(tester, 4);

    // Somebody walks past: that is the one.
    expect(find.textContaining(en.guideReacted), findsNothing);
    server.setStateForTest('binary_sensor.hallway_motion', 'on');
    await settle(tester, 4);
    expect(find.textContaining(en.guideReacted), findsOneWidget);

    expect(server.stateForTest(light), 'on');
    await tester.tap(find.byKey(const ValueKey('guideBlink-d_living_main')));
    final seen = <String?>{};
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      seen.add(server.stateForTest(light));
    }
    expect(seen, {'on', 'off'});
    expect(server.stateForTest(light), 'on');

    // "Dnevna soba" is not in its name: chosen from the list.
    await tester.tap(find.byKey(const ValueKey('guideRoom-d_living_main')));
    await settle(tester, 4);
    await tester.tap(find.text('Kuhinja').last);
    await settle(tester, 8);
    expect(room(), 'kitchen');
    expect(find.byKey(const ValueKey('guide-d_living_main')), findsNothing);
    await unmount(tester);
  });
}
