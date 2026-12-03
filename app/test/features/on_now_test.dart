import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/app/app.dart';
import 'package:open_smart_home/features/dashboard/presentation/weather_sky.dart';
import 'package:open_smart_home/features/weather/domain/weather.dart';
import 'package:open_smart_home/integrations/home_assistant/home_assistant_providers.dart';

import '../widgets/app_widget_test.dart' show pumpApp, settle, unmount;

void main() {
  test('sky: warm in sun, grey-blue in rain, deep blue at night', () {
    expect(
      skyColor(WeatherCondition.clearDay, night: false),
      const Color(0xFFFFB74D),
    );
    expect(
      skyColor(WeatherCondition.rain, night: false),
      const Color(0xFF5B8DB8),
    );
    expect(
      skyColor(WeatherCondition.clearDay, night: true),
      const Color(0xFF2B3A67),
    );
    expect(skyColor(null, night: false).a, 0);
  });

  testWidgets('on now: lights and devices that are on; long press offs', (
    tester,
  ) async {
    await pumpApp(tester, signedIn: true, size: const Size(800, 1600));
    await settle(tester, 10);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SmartHomeApp)),
    );
    final server = container.read(mockHomeAssistantServerProvider);
    expect(find.byKey(const Key('onNowStrip')), findsOneWidget);
    expect(find.byKey(const Key('onNowLights')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('onNow-switch.tv_outlet')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('weatherSky')), findsOneWidget);

    final tv = find.byKey(const ValueKey('onNow-switch.tv_outlet'));
    await tester.ensureVisible(tv);
    await settle(tester, 1);
    await tester.longPress(tv);
    await settle(tester, 4);
    expect(server.stateForTest('switch.tv_outlet'), 'off');
    expect(find.byKey(const ValueKey('onNow-switch.tv_outlet')), findsNothing);

    // Undo turns the device back on.
    await tester.tap(find.byKey(const Key('onNowUndo')));
    await settle(tester, 4);
    expect(server.stateForTest('switch.tv_outlet'), 'on');
    expect(tv, findsOneWidget);

    // The visible power button does the same as the long press.
    await tester.ensureVisible(find.byKey(const Key('onNowLights')));
    await settle(tester, 1);
    await tester.tap(find.byKey(const Key('onNowLightsOff')));
    await settle(tester, 6);
    expect(server.stateForTest('light.living_room_main'), 'off');
    expect(find.byKey(const Key('onNowLights')), findsNothing);

    // Undo brings back exactly the lights that were on.
    await tester.tap(find.byKey(const Key('onNowUndo')));
    await settle(tester, 6);
    expect(server.stateForTest('light.living_room_main'), 'on');
    expect(find.byKey(const Key('onNowLights')), findsOneWidget);
    await unmount(tester);
  });
}
