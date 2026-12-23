import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/app/app.dart';
import 'package:open_smart_home/app/router/app_router.dart';
import 'package:open_smart_home/features/devices/application/device_providers.dart';
import 'package:open_smart_home/features/kiosk/application/kiosk_controller.dart';
import 'package:open_smart_home/features/kiosk/data/kiosk_settings.dart';
import 'package:open_smart_home/integrations/home_assistant/home_assistant_providers.dart';

import '../widgets/app_widget_test.dart'
    show goTo, pumpApp, reveal, settle, tapKey, unmount;

void main() {
  Future<ProviderContainer> open(WidgetTester tester, String location) async {
    await pumpApp(tester, signedIn: true, size: const Size(1280, 800));
    await settle(tester, 10);
    await goTo(tester, location);
    await settle(tester, 4);
    return ProviderScope.containerOf(tester.element(find.byType(SmartHomeApp)));
  }

  /// Chooses the last (visible) entry whose value is [value].
  Future<void> choose<T>(WidgetTester tester, String key, T value) async {
    await tapKey(tester, key);
    await settle(tester, 5);
    await tester.tap(
      find
          .byWidgetPredicate(
            (w) => w is DropdownMenuItem<T> && w.value == value,
          )
          .last,
    );
    await settle(tester, 5);
  }

  testWidgets('brightness: night hours, level, clock and its light', (
    tester,
  ) async {
    final c = await open(tester, AppRoutes.settingsSection('kiosk'));
    KioskSettings s() => c.read(kioskSettingsProvider);

    final dark = s().darkScreensaver;
    await tapKey(tester, 'kioskDarkScreensaver');
    await settle(tester, 2);
    expect(s().darkScreensaver, !dark);

    await tapKey(tester, 'kioskNight');
    await settle(tester, 2);
    expect(s().nightBrightness, isTrue);
    await reveal(tester, find.byKey(const Key('kioskNightLevel')));
    await tester.ensureVisible(find.byKey(const Key('kioskNightLevel')));
    await tester.pump();
    await tester.drag(
      find.byKey(const Key('kioskNightLevel')),
      const Offset(2000, 0),
    );
    await settle(tester, 2);
    expect(s().nightLevel, closeTo(0.6, 0.001), reason: 'never above 60 %');

    await tapKey(tester, 'kioskNightClock');
    await settle(tester, 2);
    expect(s().nightClock, isTrue);
    await choose(tester, 'kioskNightLight', 'light.living_room_main');
    expect(s().nightLightId, 'light.living_room_main');
    await choose(tester, 'kioskNightLight', '');
    expect(s().nightLightId, isNull);
    await unmount(tester);
  });

  testWidgets('always-on screen: what it shows, and the morning screen', (
    tester,
  ) async {
    final c = await open(tester, AppRoutes.settingsSection('kiosk'));
    KioskSettings s() => c.read(kioskSettingsProvider);

    await choose(tester, 'aodFocus', AodFocus.list);
    expect(s().aodFocus, AodFocus.list);
    await tapKey(tester, 'aodEntity');
    await settle(tester, 4);
    final pick = find.byKey(const ValueKey('kioskPick-todo.shopping_list'));
    expect(pick, findsOneWidget);
    expect(
      find.byKey(const ValueKey('kioskPick-light.living_room_main')),
      findsNothing,
      reason: 'only lists',
    );
    await tester.enterText(find.byKey(const Key('kioskPanelSearch')), 'zzz');
    await settle(tester, 1);
    expect(pick, findsNothing);
    await tester.enterText(find.byKey(const Key('kioskPanelSearch')), '');
    await settle(tester, 1);
    await tester.tap(pick);
    await settle(tester, 4);
    expect(s().aodEntityId, 'todo.shopping_list');

    final morning = s().morningScreen;
    await tapKey(tester, 'morningScreen');
    await settle(tester, 2);
    expect(s().morningScreen, !morning);
    await unmount(tester);
  });

  testWidgets('thermostat: steps, power off and on', (tester) async {
    final c = await open(tester, AppRoutes.home);
    c.read(kioskActiveProvider.notifier).enter();
    await goTo(tester, AppRoutes.kiosk);
    await settle(tester, 8);
    final climate = c
        .read(deviceCatalogProvider)
        .keys
        .firstWhere((id) => id.startsWith('climate.'));
    double? target() =>
        c.read(deviceProvider(climate))!.state.targetTemperature;
    String? mode() => c.read(deviceProvider(climate))!.state.hvacMode;

    final before = target()!;
    await tapKey(tester, 'kioskIncreaseTemperature');
    await settle(tester, 20);
    expect(target(), greaterThan(before));
    await tapKey(tester, 'kioskDecreaseTemperature');
    await settle(tester, 20);
    expect(target(), before);

    await tapKey(tester, 'kioskThermostatPower');
    await settle(tester, 10);
    expect(mode(), 'off');
    await tapKey(tester, 'kioskThermostatPower');
    await settle(tester, 10);
    expect(mode(), isNot('off'));
    await unmount(tester);
  });

  testWidgets('a new reading does not recompute lists; a new state does not '
      'go stale', (tester) async {
    final c = await open(tester, AppRoutes.home);
    var changes = 0;
    final sub = c.listen(deviceCatalogProvider, (_, _) => changes++);
    final id = c
        .read(deviceCatalogProvider)
        .keys
        .firstWhere((id) => id == 'light.living_room_main');
    final on = c.read(deviceProvider(id))!.state.isOn;
    c
        .read(mockHomeAssistantServerProvider)
        .setStateForTest(id, on == true ? 'off' : 'on');
    await settle(tester, 4);
    expect(c.read(deviceProvider(id))!.state.isOn, isNot(on));
    expect(changes, 0);
    c.read(mockHomeAssistantServerProvider).setStateForTest(id, 'unavailable');
    await settle(tester, 4);
    expect(changes, 1, reason: 'whether it answers does count');
    sub.close();
    await unmount(tester);
  });
}
