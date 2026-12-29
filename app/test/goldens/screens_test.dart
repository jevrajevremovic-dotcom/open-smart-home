import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/app/app.dart';
import 'package:open_smart_home/app/router/app_router.dart';
import 'package:open_smart_home/features/floor_plan/floor_plan.dart';
import 'package:open_smart_home/features/floor_plan/home_map.dart';
import 'package:open_smart_home/features/kiosk/application/kiosk_controller.dart';
import 'package:open_smart_home/features/kiosk/presentation/kiosk_columns.dart';
import 'package:open_smart_home/integrations/home_assistant/home_assistant_providers.dart';

import '../widgets/app_widget_test.dart'
    show goTo, pumpApp, settle, tapKey, unmount;

Future<void> _loadFonts() async {
  final app = FontLoader('AtkinsonHyperlegibleNext');
  for (final w in ['Light', 'Regular', 'Medium', 'SemiBold', 'Bold']) {
    app.addFont(
      rootBundle.load('assets/fonts/AtkinsonHyperlegibleNext-$w.ttf'),
    );
  }
  await app.load();
  // The icons come with Flutter itself.
  final root = Platform.environment['FLUTTER_ROOT']!;
  final icons = File(
    '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ).readAsBytes();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(icons.then((b) => ByteData.sublistView(b)))).load();
}

/// Pictures of the main screens. After a change that is meant to be seen:
/// `flutter test --update-goldens test/goldens`, then look at the new ones.
///
/// Always the same Wednesday morning, so greetings, dates and charts stay.
final _now = Clock.fixed(DateTime(2026, 3, 11, 10, 30));

/// Lets a few pixels of text smoothing differ between machines.
class _Tolerant extends LocalFileComparator {
  _Tolerant(super.testFile);

  static const _allowed = 0.005;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    if (result.passed || result.diffPercent <= _allowed) {
      result.dispose();
      return true;
    }
    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
}

const _phone = Size(400, 860);
const _landscape = Size(1280, 800);
const _portrait = Size(800, 1280);

void main() {
  setUpAll(() async {
    await _loadFonts();
    final previous = goldenFileComparator as LocalFileComparator;
    goldenFileComparator = _Tolerant(
      previous.basedir.resolve('screens_test.dart'),
    );
    addTearDown(() => goldenFileComparator = previous);
  });

  Future<ProviderContainer> open(
    WidgetTester tester,
    Size size, {
    bool dark = false,
  }) async {
    tester.platformDispatcher.platformBrightnessTestValue = dark
        ? Brightness.dark
        : Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await pumpApp(tester, signedIn: true, size: size);
    await settle(tester, 14);
    return ProviderScope.containerOf(tester.element(find.byType(SmartHomeApp)));
  }

  Future<void> shot(WidgetTester tester, String name) => expectLater(
    find.byType(SmartHomeApp),
    matchesGoldenFile('images/$name.png'),
  );

  for (final dark in [false, true]) {
    final tone = dark ? 'dark' : 'light';
    for (final (shape, size) in [
      ('landscape', _landscape),
      ('portrait', _portrait),
    ]) {
      testWidgets(
        'kiosk, $shape, $tone',
        (tester) => withClock(_now, () async {
          final c = await open(tester, size, dark: dark);
          c.read(kioskActiveProvider.notifier).enter();
          await goTo(tester, AppRoutes.kiosk);
          await settle(tester, 14);
          await shot(tester, 'kiosk_home_${shape}_$tone');
          c.read(kioskColumnsRoomProvider.notifier).select('living_room');
          await settle(tester, 14);
          await shot(tester, 'kiosk_room_${shape}_$tone');
          await c.read(kioskSettingsProvider.notifier).setPin('2468');
          await tapKey(tester, 'kioskExit');
          await settle(tester, 6);
          await shot(tester, 'kiosk_pin_${shape}_$tone');
          await tester.tapAt(const Offset(4, 4));
          await settle(tester, 4);
          c
              .read(mockHomeAssistantServerProvider)
              .setStateForTest('binary_sensor.hallway_smoke', 'on');
          await settle(tester, 8);
          await shot(tester, 'kiosk_alarm_${shape}_$tone');
          await unmount(tester);
        }),
      );
    }
    for (final (shape, size) in [('phone', _phone), ('tablet', _landscape)]) {
      testWidgets(
        'app, $shape, $tone',
        (tester) => withClock(_now, () async {
          final c = await open(tester, size, dark: dark);
          for (final (name, path) in [
            ('home', AppRoutes.home),
            ('rooms', AppRoutes.rooms),
            ('room', '${AppRoutes.rooms}/living_room'),
            ('energy', AppRoutes.energy),
            ('settings', AppRoutes.settings),
            ('favorites', AppRoutes.favorites),
          ]) {
            await goTo(tester, path);
            await settle(tester, 14);
            await shot(tester, 'app_${name}_${shape}_$tone');
          }
          // The home map: rooms as they are laid out, some devices on it.
          final map = c.read(floorPlanProvider.notifier);
          await map.addAllRooms();
          final rooms = c.read(floorPlanProvider).rooms;
          for (final (id, room, n) in [
            ('light.living_room_main', 'living_room', 0),
            ('binary_sensor.hallway_smoke', 'hallway', 0),
            ('cover.garage_door', 'garage', 0),
            ('sensor.living_room_temperature', 'living_room', 1),
          ]) {
            await map.place(id, spotIn(rooms[room], n));
          }
          await goTo(tester, AppRoutes.floorPlan);
          await settle(tester, 14);
          await shot(tester, 'app_map_${shape}_$tone');
          await unmount(tester);
        }),
      );
    }
  }
}
