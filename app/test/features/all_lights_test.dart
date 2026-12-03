import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/app/router/app_router.dart';

import '../widgets/app_widget_test.dart'
    show en, goTo, pumpApp, settle, tapKey, unmount;

void main() {
  testWidgets('room: all lights off and on; home: all on from summary', (
    tester,
  ) async {
    await pumpApp(tester, signedIn: true, size: const Size(800, 1600));
    await settle(tester, 10);
    // Lights on: the "on now" chip counts them, no summary tile.
    expect(find.text(en.onNowLights(2)), findsOneWidget);
    expect(find.byKey(const Key('summaryLights')), findsNothing);

    await goTo(tester, AppRoutes.room('living_room'));
    await settle(tester, 4);
    await tapKey(tester, 'allLightsOff');
    await settle(tester, 6);
    await goTo(tester, AppRoutes.home);
    await settle(tester, 4);
    // All off: the tile is the way to turn them on.
    expect(find.text(en.summaryLightsAllOff), findsOneWidget);

    await tapKey(tester, 'summaryLights');
    await settle(tester, 4);
    await tapKey(tester, 'allLightsOn');
    await settle(tester, 6);
    Navigator.of(tester.element(find.byKey(const Key('allLightsOn')))).pop();
    await settle(tester, 4);
    // Back to the top, where the "on now" chips are.
    await tester.fling(
      find.byType(CustomScrollView).first,
      const Offset(0, 2000),
      3000,
    );
    await settle(tester, 4);
    expect(find.text(en.onNowLights(3)), findsOneWidget);
    expect(find.byKey(const Key('summaryLights')), findsNothing);
    await unmount(tester);
  });
}
