import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/app/app.dart';
import 'package:open_smart_home/app/router/app_router.dart';
import 'package:open_smart_home/features/devices/application/device_groups.dart';
import 'package:open_smart_home/features/devices/application/device_providers.dart';
import 'package:open_smart_home/features/kiosk/application/kiosk_controller.dart';
import 'package:open_smart_home/features/kiosk/application/kiosk_now.dart';
import 'package:open_smart_home/features/kiosk/application/kiosk_people.dart';
import 'package:open_smart_home/features/kiosk/presentation/glass.dart';
import 'package:open_smart_home/features/kiosk/presentation/kiosk_columns.dart';
import 'package:open_smart_home/features/timers/kitchen_timers.dart';
import 'package:open_smart_home/integrations/home_assistant/home_assistant_providers.dart';
import 'package:open_smart_home/integrations/home_assistant/mock/mock_camera_image.dart';

import '../features/kiosk_photo_test.dart' show MemoryPhotoStore;
import '../helpers.dart';
import 'app_widget_test.dart' show goTo, pumpApp, settle, tapKey, unmount;
import 'screen_checks.dart';

/// The wall panel in every state it can be in: each room, each kind of
/// device in the detail column, its dialogs, its idle screens, and what
/// covers it (smoke, the camera at the door).
void main() {
  setUpAll(loadAppFont);
  for (final (name, size, scale, dark) in const [
    ('landscape', Size(1280, 800), 1.0, false),
    ('landscape, dark', Size(1280, 800), 1.0, true),
    ('portrait', Size(800, 1280), 1.0, false),
    ('phone', Size(412, 915), 1.0, false),
    ('landscape, text 150 %', Size(1280, 800), 1.5, false),
  ]) {
    testWidgets('$name: every state', (tester) async {
      screenFindings.clear();
      final d = tester.platformDispatcher
        ..textScaleFactorTestValue = scale
        ..localesTestValue = const [Locale('sr')]
        ..platformBrightnessTestValue = dark
            ? Brightness.dark
            : Brightness.light;
      addTearDown(d.clearAllTestValues);
      final semantics = tester.ensureSemantics();
      final now = NotifierProvider<_Now, DateTime>(_Now.new);
      final photos = MemoryPhotoStore();
      await pumpApp(
        tester,
        signedIn: true,
        size: size,
        speech: FakeSpeechOutput(),
        overrides: [
          kioskNowProvider.overrideWith((ref) => ref.watch(now)),
          kioskPhotoStoreProvider.overrideWithValue(photos),
        ],
      );
      await settle(tester, 10);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(SmartHomeApp)),
      );
      final server = c.read(mockHomeAssistantServerProvider);
      final settings = c.read(kioskSettingsProvider.notifier);
      c.read(kioskActiveProvider.notifier).enter();
      await goTo(tester, AppRoutes.kiosk);
      await settle(tester, 8);
      await checkScrolling(tester, 'home');

      final rooms = c.read(kioskColumnsRoomProvider.notifier);
      final detail = c.read(kioskColumnsDeviceProvider.notifier);
      final snapshot = c.read(homeSnapshotProvider);
      for (final r in [...snapshot.rooms.keys, kioskNoRoom]) {
        rooms.select(r);
        await settle(tester, 8);
        await checkScrolling(tester, 'room $r');
      }
      rooms.select(null);
      final kinds = <Object>{};
      for (final g in groupDevices([
        for (final d in snapshot.devices.values)
          if (!d.isAuxiliary) d,
      ])) {
        if (!kinds.add(g.primary.kind)) continue;
        final room = g.primary.roomId;
        rooms.select(room ?? kioskNoRoom);
        await settle(tester, 4);
        detail.select(g.key);
        await settle(tester, 8);
        await checkScrolling(tester, 'detail ${g.primary.kind.name}');
        await _close(tester);
      }
      detail.select(null);
      rooms.select(null);
      await settle(tester, 4);
      c.read(kioskUserProvider.notifier).select('person.ana');
      await settle(tester, 4);
      await checkScreen(tester, 'person');
      c.read(kioskUserProvider.notifier).select(null);

      await settings.setPin('2468');
      final opened = <String>{};
      for (final key in [
        'kioskExit',
        'kioskTimer',
        'kioskAlarm',
        'kioskLeaving',
        'kioskMessages',
        'kioskExtras',
        'kioskAssist',
        'kioskHomeCardsEdit',
        'kioskCalendarMonth',
      ]) {
        _toTop(tester);
        await settle(tester, 3);
        await _toTool(tester, key);
        if (find.byKey(Key(key)).evaluate().isEmpty) {
          final menu = find.byKey(const Key('kioskColumnsMenu'));
          if (menu.evaluate().isEmpty) continue;
          await tester.tap(menu);
          await settle(tester, 5);
          _toTop(tester);
          await settle(tester, 3);
          await checkScreen(tester, 'drawer');
          await _toTool(tester, key);
          // Not on this layout's overview (e.g. a card further down).
          if (find.byKey(Key(key)).evaluate().isEmpty) {
            await _close(tester);
            continue;
          }
        }
        opened.add(key);
        await tapKey(tester, key);
        await settle(tester, 8);
        await checkScrolling(tester, 'dialog $key');
        await _close(tester);
      }

      // None skipped quietly: each of these was really on screen.
      expect(
        opened,
        containsAll([
          'kioskExit',
          'kioskTimer',
          'kioskAlarm',
          'kioskLeaving',
          'kioskMessages',
          'kioskExtras',
          'kioskAssist',
        ]),
      );
      await c
          .read(kitchenTimersProvider.notifier)
          .start(const Duration(minutes: 8));
      await settle(tester, 4);
      await checkScreen(tester, 'timer running');
      for (final t in c.read(kitchenTimersProvider)) {
        await c.read(kitchenTimersProvider.notifier).cancel(t.id);
      }

      // Someone comes home, with a message waiting.
      server.callService('persistent_notification', 'create', {
        'notification_id': 'osh_msg_ana_1',
        'title': 'Poruka',
        'message': 'Supa je u frižideru',
      });
      server.setStateForTest('person.ana', 'home');
      await settle(tester, 6);
      await checkScreen(tester, 'welcome');
      await tapKey(tester, 'kioskWelcomeClose');
      await settle(tester, 4);

      // Unlocking asks to confirm, then for the PIN.
      await goTo(tester, AppRoutes.device('lock.front_door', kiosk: true));
      await settle(tester, 6);
      await checkScrolling(tester, 'lock');
      await tapKey(tester, 'unlockButton');
      await settle(tester, 3);
      await checkScreen(tester, 'unlock confirm');
      await tapKey(tester, 'confirmCriticalAction');
      await settle(tester, 3);
      await checkScreen(tester, 'unlock PIN');
      await _close(tester);
      await goTo(tester, AppRoutes.kiosk);
      await settle(tester, 6);

      server.setStateForTest('binary_sensor.hallway_smoke', 'on');
      await settle(tester, 6);
      await checkScreen(tester, 'smoke alert');
      await tapKey(tester, 'kioskAlertSeen');
      server.setStateForTest('binary_sensor.hallway_smoke', 'off');
      await settle(tester, 4);

      // Idle: by day, in the morning, at night and as a photo frame.
      for (final (state, hour, photo) in const [
        ('quiet hour', 15, false),
        ('morning', 7, false),
        ('night', 23, false),
        ('photo frame', 15, true),
      ]) {
        c.read(now.notifier).set(DateTime(2026, 12, 15, hour, 20));
        final names = photo
            ? [await photos.save(mockCameraFrame(0, DateTime(2026)))]
            : <String>[];
        await settings.update(
          (s) => s.copyWith(
            morningScreen: true,
            nightClock: true,
            photoFrame: photo,
            framePhotos: names,
            dimAfter: const Duration(seconds: 5),
          ),
        );
        await settle(tester, 4);
        await tester.pump(const Duration(seconds: 6));
        await settle(tester, 8);
        await checkScreen(tester, 'idle $state');
        expect(
          find.byKey(const Key('kioskScreensaver')),
          findsOneWidget,
          reason: state,
        );
        await tester.tapAt(const Offset(5, 5));
        await settle(tester, 6);
        c.read(kioskDimmedProvider.notifier).set(false);
        await settle(tester, 4);
      }
      expect(screenFindings, isEmpty, reason: screenFindings.join('\n'));
      semantics.dispose();
      await unmount(tester);
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}

class _Now extends Notifier<DateTime> {
  @override
  DateTime build() => clock.now();

  void set(DateTime t) => state = t;
}

/// Every column back to its start, so its tools are built again.
void _toTop(WidgetTester tester) {
  for (final s in tester.stateList<ScrollableState>(find.byType(Scrollable))) {
    if (s.position.hasPixels && s.position.pixels > 0) s.position.jumpTo(0);
  }
}

Future<void> _close(WidgetTester tester) async {
  for (final n
      in tester.stateList<NavigatorState>(find.byType(Navigator)).toList()) {
    if (n.mounted) n.popUntil((r) => r.isFirst || r.settings is Page);
  }
  for (final s in tester.stateList<ScaffoldState>(find.byType(Scaffold))) {
    if (s.isDrawerOpen) s.closeDrawer();
  }
  await settle(tester, 5);
}

/// The tools come after the rooms: with large text further down the list.
Future<void> _toTool(WidgetTester tester, String key) async {
  final left = find.descendant(
    of: find.byKey(const Key('kioskColumnsLeft')),
    matching: find.byType(Scrollable),
  );
  for (var i = 0; i < 12; i++) {
    if (find.byKey(Key(key)).evaluate().isNotEmpty) return;
    if (left.evaluate().isEmpty) return;
    final position = tester.state<ScrollableState>(left.first).position;
    if (position.pixels >= position.maxScrollExtent) return;
    position.jumpTo(
      (position.pixels + 200).clamp(0, position.maxScrollExtent).toDouble(),
    );
    await tester.pump();
  }
}
