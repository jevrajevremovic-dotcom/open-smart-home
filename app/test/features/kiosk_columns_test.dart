import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/features/kiosk/application/kiosk_now.dart';
import 'package:open_smart_home/app/app.dart';
import 'package:open_smart_home/app/router/app_router.dart';
import 'package:open_smart_home/features/devices/application/device_providers.dart';
import 'package:open_smart_home/features/kiosk/application/kiosk_controller.dart';
import 'package:open_smart_home/features/kiosk/presentation/kiosk_columns.dart';
import 'package:open_smart_home/features/kiosk/data/kiosk_settings.dart';
import 'package:open_smart_home/features/board/board_screen.dart';
import 'package:open_smart_home/features/todo/todo_screen.dart';
import 'package:open_smart_home/features/weather/presentation/weather_card.dart';
import 'package:open_smart_home/integrations/home_assistant/home_assistant_providers.dart';

import '../widgets/app_widget_test.dart'
    show en, goTo, pumpApp, settle, tapKey, unmount;

void main() {
  Future<ProviderContainer> kiosk(
    WidgetTester tester,
    Size size, {
    DateTime? now,
  }) async {
    // A Wednesday noon: no seasonal or Sunday-evening cards in the way.
    await pumpApp(
      tester,
      signedIn: true,
      size: size,
      overrides: [
        kioskNowProvider.overrideWithValue(now ?? DateTime(2026, 11, 11, 12)),
      ],
    );
    await settle(tester, 10);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SmartHomeApp)),
    );
    container.read(kioskActiveProvider.notifier).enter();
    await goTo(tester, AppRoutes.kiosk);
    await settle(tester, 8);
    return container;
  }

  testWidgets('rooms on the left, devices in the middle, details right', (
    tester,
  ) async {
    final container = await kiosk(tester, const Size(1600, 1000));
    final server = container.read(mockHomeAssistantServerProvider);
    expect(find.byKey(const Key('kioskColumns')), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('kioskColumnsRoom-living_room')),
    );
    await settle(tester, 4);
    expect(
      tester.widget<Text>(find.byKey(const Key('kioskColumnsRoomTitle'))).data,
      'Dnevna soba',
    );
    // The room's climate is shown on the right, with the big dial.
    expect(
      tester.widget<Text>(find.byKey(const Key('kioskColumnsDetailName'))).data,
      'Klima dnevna soba',
    );
    await tapKey(tester, 'kioskIncreaseTemperature');
    await settle(tester, 20);
    final climate = server.states.firstWhere(
      (s) => s['entity_id'] == 'climate.living_room',
    );
    expect((climate['attributes']! as Map)['temperature'], 23.5);

    // A tap on the light's card switches it; its info button shows it on
    // the right.
    expect(server.stateForTest('light.living_room_main'), 'on');
    await tester.tap(
      find.byKey(const ValueKey('kioskColumnsToggle-light.living_room_main')),
    );
    await settle(tester, 4);
    expect(server.stateForTest('light.living_room_main'), 'off');
    // Switched in passing: Undo puts it back.
    expect(find.text(en.onNowTurnedOff('Glavno svetlo')), findsOneWidget);
    await tapKey(tester, 'kioskCardUndo');
    await settle(tester, 4);
    expect(server.stateForTest('light.living_room_main'), 'on');
    await tester.tap(
      find.byKey(const ValueKey('kioskColumnsInfo-light.living_room_main')),
    );
    await settle(tester, 4);
    expect(
      tester.widget<Text>(find.byKey(const Key('kioskColumnsDetailName'))).data,
      'Dnevna soba – glavno svetlo',
    );

    // Another room.
    await tester.tap(find.byKey(const ValueKey('kioskColumnsRoom-kitchen')));
    await settle(tester, 4);
    expect(
      tester.widget<Text>(find.byKey(const Key('kioskColumnsRoomTitle'))).data,
      'Kuhinja',
    );

    // A scene from the left.
    await tester.tap(
      find.byKey(const ValueKey('kioskColumnsScene-scene.movie_night')),
    );
    await settle(tester, 4);

    // Search asks Assist.
    await tapKey(tester, 'kioskAssist');
    await settle(tester, 4);
    expect(find.byKey(const Key('assistSheet')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('calendar: the next days as a list, the month a tap away', (
    tester,
  ) async {
    await kiosk(tester, const Size(1600, 1000));
    final overview = find
        .descendant(
          of: find.byKey(const Key('kioskColumnsOverview')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('kioskCalendarMonth')),
      300,
      scrollable: overview,
    );
    expect(find.byKey(const Key('kioskCalendarDialog')), findsNothing);
    await tapKey(tester, 'kioskCalendarMonth');
    await settle(tester, 4);
    expect(find.byKey(const Key('kioskCalendarDialog')), findsOneWidget);
    await tapKey(tester, 'kioskCalendarClose');
    await settle(tester, 4);
    expect(find.byKey(const Key('kioskCalendarDialog')), findsNothing);
    await unmount(tester);
  });

  testWidgets('automations live under More, not in the left column', (
    tester,
  ) async {
    await kiosk(tester, const Size(1600, 1000));
    expect(find.text(en.automationsTitle), findsNothing);
    await tapKey(tester, 'kioskExtras');
    await settle(tester, 4);
    await tapKey(tester, 'extraAutomations');
    await settle(tester, 4);
    expect(find.byKey(const Key('automationsSheet')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('this week\'s energy on the right', (tester) async {
    await kiosk(tester, const Size(1600, 1000));
    expect(find.byKey(const Key('kioskColumnsWeek')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('portrait: no right column, details in a sheet', (tester) async {
    await kiosk(tester, const Size(1000, 1400));
    expect(find.byKey(const Key('kioskColumns')), findsOneWidget);
    expect(find.byKey(const Key('kioskColumnsDetail')), findsNothing);
    // The quick controls move to the end of the home overview.
    await tester.scrollUntilVisible(
      find.byKey(const Key('kioskQuickControls')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('kioskColumnsOverview')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.byKey(const Key('kioskQuickControls')), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('kioskColumnsRoom-living_room')),
    );
    await settle(tester, 4);
    await tester.tap(
      find.byKey(
        const ValueKey('kioskColumnsDevice-group:d_living_climate_sensor'),
      ),
    );
    await settle(tester, 4);
    expect(find.byKey(const Key('kioskColumnsDetail')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('kioskBundle-group:d_living_climate_sensor')),
      findsOneWidget,
    );
    // Closed: back to the room, nothing chosen.
    await tester.tapAt(const Offset(500, 40));
    await settle(tester, 4);
    expect(find.byKey(const Key('kioskColumnsDetail')), findsNothing);
    expect(find.byKey(const Key('kioskColumnsRoomTitle')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('phone-sized: rooms from the menu', (tester) async {
    await kiosk(tester, const Size(600, 1000));
    expect(find.byKey(const Key('kioskColumnsOverview')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('kioskColumnsRoom-kitchen')),
      findsNothing,
    );
    await tapKey(tester, 'kioskColumnsMenu');
    await settle(tester, 3);
    await tester.tap(find.byKey(const ValueKey('kioskColumnsRoom-kitchen')));
    await settle(tester, 4);
    expect(
      tester.widget<Text>(find.byKey(const Key('kioskColumnsRoomTitle'))).data,
      'Kuhinja',
    );
    // The drawer closed by itself.
    expect(
      find.byKey(const ValueKey('kioskColumnsRoom-kitchen')),
      findsNothing,
    );
    await unmount(tester);
  });

  testWidgets('home overview first: weather, music, calendar; back to it', (
    tester,
  ) async {
    final container = await kiosk(tester, const Size(1600, 1000));
    expect(find.byKey(const Key('kioskColumnsOverview')), findsOneWidget);
    // Weather, the calendar and music first; the cameras, a glance, last.
    final overview = find
        .descendant(
          of: find.byKey(const Key('kioskColumnsOverview')),
          matching: find.byType(Scrollable),
        )
        .first;
    for (final f in [
      find.byType(WeatherSection),
      find.byKey(const Key('nowPlayingCard')),
      find.byKey(const Key('kioskColumnsCalendar')),
    ]) {
      await tester.scrollUntilVisible(f, 300, scrollable: overview);
      expect(f, findsOneWidget);
    }
    await tester.scrollUntilVisible(
      find.byKey(const Key('kioskColumnsCameras')),
      300,
      scrollable: overview,
    );
    expect(
      container.read(kioskSettingsProvider).homeCards.last,
      HomeCard.cameras,
    );
    // The home's thermostat on the right.
    expect(
      tester.widget<Text>(find.byKey(const Key('kioskColumnsDetailName'))).data,
      'Klima dnevna soba',
    );

    await tester.tap(find.byKey(const ValueKey('kioskColumnsRoom-kitchen')));
    await settle(tester, 4);
    expect(find.byKey(const Key('kioskColumnsOverview')), findsNothing);
    await tapKey(tester, 'kioskColumnsHome');
    await settle(tester, 4);
    expect(find.byKey(const Key('kioskColumnsOverview')), findsOneWidget);

    // Left alone in a room, it goes back to the overview.
    await tester.tap(find.byKey(const ValueKey('kioskColumnsRoom-kitchen')));
    await settle(tester, 4);
    await tester.pump(container.read(kioskSettingsProvider).returnHomeAfter);
    await settle(tester, 4);
    expect(find.byKey(const Key('kioskColumnsOverview')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('quick controls: choose a light and a scene, use them', (
    tester,
  ) async {
    final container = await kiosk(tester, const Size(1600, 1000));
    final server = container.read(mockHomeAssistantServerProvider);
    expect(find.byKey(const Key('kioskQuickControls')), findsOneWidget);
    await tapKey(tester, 'kioskQuickControlsEdit');
    await settle(tester, 3);
    await tester.enterText(find.byKey(const Key('kioskQuickSearch')), 'hodnik');
    await settle(tester, 2);
    await tester.tap(
      find.byKey(const ValueKey('kioskQuickPick-light.hallway')),
    );
    await tester.enterText(find.byKey(const Key('kioskQuickSearch')), 'Film');
    await settle(tester, 2);
    await tester.tap(
      find.byKey(const ValueKey('kioskQuickPick-scene.movie_night')),
    );
    await tapKey(tester, 'kioskQuickSave');
    await settle(tester, 3);
    expect(container.read(kioskSettingsProvider).quickControls, [
      'light.hallway',
      'scene.movie_night',
    ]);
    expect(find.byKey(const ValueKey('kioskQuick-light.hallway')), findsOne);
    expect(
      find.byKey(const ValueKey('kioskQuick-scene.movie_night')),
      findsOne,
    );

    expect(server.stateForTest('light.hallway'), 'off');
    await tapKey(tester, 'kioskQuickSwitch-light.hallway');
    await settle(tester, 4);
    expect(server.stateForTest('light.hallway'), 'on');
    await unmount(tester);
  });

  testWidgets('cameras on the home overview, switchable, can be hidden', (
    tester,
  ) async {
    final container = await kiosk(tester, const Size(1600, 1000));
    // Last on the overview.
    await tester.scrollUntilVisible(
      find.byKey(const Key('kioskColumnsCameras')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('kioskColumnsOverview')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    final driveway = find.byKey(
      const ValueKey('kioskColumnsCamera-camera.driveway'),
    );
    await tester.ensureVisible(driveway);
    await tester.tap(driveway);
    await settle(tester, 3);
    expect(tester.widget<ChoiceChip>(driveway).selected, isTrue);

    await container
        .read(kioskSettingsProvider.notifier)
        .update((s) => s.copyWith(showCameras: false));
    await settle(tester, 3);
    expect(find.byKey(const Key('kioskColumnsCameras')), findsNothing);
    await unmount(tester);
  });

  testWidgets('devices without a room are reachable from the left', (
    tester,
  ) async {
    await kiosk(tester, const Size(1600, 1000));
    final none = find.byKey(const ValueKey('kioskColumnsRoom-none'));
    await tester.scrollUntilVisible(
      none,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('kioskColumnsLeft')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(none);
    await settle(tester, 4);
    expect(
      tester.widget<Text>(find.byKey(const Key('kioskColumnsRoomTitle'))).data,
      en.roomNoRoom,
    );
    expect(
      find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith(
              'kioskColumnsDevice-',
            ),
      ),
      findsWidgets,
    );
    await unmount(tester);
  });

  testWidgets('lists and the board open inside the kiosk', (tester) async {
    await kiosk(tester, const Size(1600, 1000));
    final overview = find
        .descendant(
          of: find.byKey(const Key('kioskColumnsOverview')),
          matching: find.byType(Scrollable),
        )
        .first;
    final list = find.text('Spisak za kupovinu');
    await tester.scrollUntilVisible(list, 300, scrollable: overview);
    await tester.tap(list);
    await settle(tester, 6);
    expect(find.byType(TodoScreen), findsOneWidget);

    await goTo(tester, AppRoutes.kiosk);
    await settle(tester, 6);
    final board = find.byKey(const Key('openBoardCard'));
    await tester.scrollUntilVisible(
      board,
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('kioskColumnsOverview')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(board);
    await settle(tester, 6);
    expect(find.byType(BoardListScreen), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a sensor on the right comes with its chart', (tester) async {
    await kiosk(tester, const Size(1600, 1000));
    await tester.tap(
      find.byKey(const ValueKey('kioskColumnsRoom-living_room')),
    );
    await settle(tester, 4);
    // Temperature and humidity are one device (one card): open it, then
    // the temperature row.
    final card = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith(
            'kioskColumnsDevice-group:',
          ) &&
          w is Material,
    );
    final sensorCard = card.evaluate().firstWhere(
      (e) => find
          .descendant(
            of: find.byWidget(e.widget),
            matching: find.textContaining('Temperatura'),
          )
          .evaluate()
          .isNotEmpty,
    );
    await tester.ensureVisible(find.byWidget(sensorCard.widget));
    await tester.tap(find.byWidget(sensorCard.widget));
    await settle(tester, 4);
    final row = find.byKey(
      const ValueKey('kioskBundleState-sensor.living_room_temperature'),
    );
    await tester.ensureVisible(row);
    await tester.tap(row);
    await settle(tester, 6);
    expect(
      find.byKey(
        const ValueKey('kioskColumnsHistory-sensor.living_room_temperature'),
      ),
      findsOneWidget,
    );
    await unmount(tester);
  });

  test('home cards: order and choice survive a round trip', () {
    final s = KioskSettings.fromJson(
      const KioskSettings(homeCards: [HomeCard.calendar, HomeCard.cameras])
          .toJson(),
    );
    expect(s.homeCards, [HomeCard.calendar, HomeCard.cameras]);
    expect(const KioskSettings().homeCards, HomeCard.values);
  });

  testWidgets('home cards can be hidden from the overview', (tester) async {
    final container = await kiosk(tester, const Size(1600, 1000));
    expect(find.byType(WeatherSection), findsOneWidget);
    await tapKey(tester, 'kioskHomeCardsEdit');
    await settle(tester, 3);
    await tester.tap(find.byKey(const ValueKey('kioskHomeCard-weather')));
    await tester.tap(find.byKey(const ValueKey('kioskHomeCard-cameras')));
    await tapKey(tester, 'kioskHomeCardsSave');
    await settle(tester, 3);
    expect(container.read(kioskSettingsProvider).homeCards, [
      HomeCard.calendar,
      HomeCard.media,
      HomeCard.lists,
      HomeCard.floorPlan,
    ]);
    expect(find.byType(WeatherSection), findsNothing);
    expect(find.byKey(const Key('kioskColumnsCameras')), findsNothing);
    expect(find.byKey(const Key('nowPlayingCard')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('swiping the middle goes room by room, Home first', (
    tester,
  ) async {
    final container = await kiosk(tester, const Size(1600, 1000));
    final rooms = container.read(roomsProvider);
    final swipe = find.byKey(const Key('kioskColumnsSwipe'));
    await tester.fling(swipe, const Offset(-400, 0), 1500);
    await settle(tester, 4);
    expect(container.read(kioskColumnsRoomProvider), rooms.first.id);
    await tester.fling(swipe, const Offset(-400, 0), 1500);
    await settle(tester, 4);
    expect(container.read(kioskColumnsRoomProvider), rooms[1].id);
    await tester.fling(swipe, const Offset(400, 0), 1500);
    await settle(tester, 4);
    await tester.fling(swipe, const Offset(400, 0), 1500);
    await settle(tester, 4);
    expect(container.read(kioskColumnsRoomProvider), isNull);
    expect(find.byKey(const Key('kioskColumnsOverview')), findsOneWidget);
    // Nothing before Home.
    await tester.fling(swipe, const Offset(400, 0), 1500);
    await settle(tester, 4);
    expect(container.read(kioskColumnsRoomProvider), isNull);
    await unmount(tester);
  });

  testWidgets('Sunday evening: the week card opens the story', (tester) async {
    await kiosk(
      tester,
      const Size(1600, 1000),
      now: DateTime(2026, 11, 15, 19),
    );
    expect(find.byKey(const Key('kioskWeek')), findsOneWidget);
    await tester.tap(find.byKey(const Key('kioskWeek')));
    await settle(tester, 10);
    expect(find.byKey(const Key('wrappedScreen')), findsOneWidget);
    await unmount(tester);
  });
}
