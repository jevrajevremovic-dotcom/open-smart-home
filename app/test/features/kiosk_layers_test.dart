import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/app/app.dart';
import 'package:open_smart_home/features/cameras/application/camera_providers.dart';
import 'package:open_smart_home/features/kiosk/application/kiosk_controller.dart';
import 'package:open_smart_home/features/kiosk/presentation/kiosk_alert_overlay.dart';
import 'package:open_smart_home/integrations/home_assistant/home_assistant_providers.dart';
import 'package:open_smart_home/integrations/home_assistant/mock/mock_home_assistant.dart';

import '../helpers.dart' show FakeKioskPlatform;
import '../widgets/app_widget_test.dart' show pumpApp, settle, tapKey, unmount;

const _smoke = 'binary_sensor.hallway_smoke';
const _critical = Key('kioskAlertCritical');

/// What may lie over what on the wall panel.
void main() {
  late FakeKioskPlatform platform;
  late ProviderContainer container;
  late MockHomeAssistantServer server;

  Future<void> openKiosk(WidgetTester tester) async {
    await pumpApp(tester, signedIn: true, size: const Size(1280, 800));
    await settle(tester, 10);
    container = ProviderScope.containerOf(
      tester.element(find.byType(SmartHomeApp)),
    );
    platform = container.read(kioskPlatformProvider) as FakeKioskPlatform;
    server = container.read(mockHomeAssistantServerProvider);
    container.read(kioskActiveProvider.notifier).enter();
    await settle(tester, 8);
  }

  testWidgets('an alarm closes an open dialog and sounds until confirmed', (
    tester,
  ) async {
    await openKiosk(tester);
    await container
        .read(kioskSettingsProvider.notifier)
        .update(
          (s) => s.copyWith(nightBrightness: true, nightFrom: 0, nightTo: 1439),
        );
    await settle(tester, 2);
    await tapKey(tester, 'kioskHomeCardsEdit');
    await settle(tester, 3);
    expect(find.byType(Dialog), findsOneWidget);

    server.setStateForTest(_smoke, 'on');
    await settle(tester, 6);
    expect(find.byType(Dialog), findsNothing);
    expect(find.byKey(_critical).hitTestable(), findsOneWidget);
    expect(platform.brightness, 1, reason: 'not at the night level');
    await tester.pump(const Duration(seconds: 12));
    final tones = platform.alarmTones;
    expect(tones, greaterThan(1));

    await tapKey(tester, 'kioskAlertSeen');
    await settle(tester, 3);
    final after = platform.alarmTones;
    await tester.pump(const Duration(seconds: 12));
    expect(platform.alarmTones, after, reason: 'silent once confirmed');
    expect(platform.brightness, isNot(1));
    // The danger is still there: the bar says so, on every page.
    expect(find.byKey(_critical), findsNothing);
    expect(find.byKey(const Key('kioskDangerBar')), findsOneWidget);

    server.setStateForTest(_smoke, 'off');
    await settle(tester, 4);
    expect(find.byKey(const Key('kioskDangerBar')), findsNothing);
    await unmount(tester);
  });

  testWidgets('the alarm covers the doorbell camera', (tester) async {
    await openKiosk(tester);
    await container
        .read(kioskSettingsProvider.notifier)
        .update(
          (s) => s.copyWith(
            popupCameraId: 'camera.front_yard',
            popupTriggerIds: ['binary_sensor.front_door'],
          ),
        );
    await settle(tester, 3);
    server.setStateForTest(_smoke, 'on');
    await settle(tester, 4);
    server.setStateForTest('binary_sensor.front_door', 'on');
    await settle(tester, 4);
    expect(find.byKey(const Key('kioskCameraPopup')), findsOneWidget);
    expect(find.byKey(const Key('kioskAlertSeen')).hitTestable(), findsOne);
    expect(
      find.byKey(const Key('kioskPopupClose')).hitTestable(),
      findsNothing,
    );
    await unmount(tester);
  });

  testWidgets('the idle screen closes dialogs; touching one keeps it open', (
    tester,
  ) async {
    await openKiosk(tester);
    await tapKey(tester, 'kioskHomeCardsEdit');
    await settle(tester, 3);
    await tester.pump(const Duration(seconds: 90));
    await tester.tapAt(tester.getTopLeft(find.byType(Dialog)) + _inside);
    await tester.pump(const Duration(seconds: 90));
    expect(find.byType(Dialog), findsOneWidget);
    expect(container.read(kioskDimmedProvider), isFalse);

    await tester.pump(const Duration(seconds: 31));
    await settle(tester, 6);
    expect(container.read(kioskDimmedProvider), isTrue);
    expect(find.byType(Dialog), findsNothing);
    await unmount(tester);
  });

  testWidgets('cameras rest while the panel is idle', (tester) async {
    await openKiosk(tester);
    final feed = cameraFeedProvider('camera.front_yard');
    final sub = container.listen(feed, (_, _) {});
    await settle(tester, 6);
    await tester.pump(const Duration(seconds: 3));
    expect(container.read(feed).bytes, isNotNull);

    container.read(kioskDimmedProvider.notifier).set(true);
    await tester.pump(const Duration(seconds: 3));
    await settle(tester, 2);
    var frames = 0;
    final count = container.listen(feed, (_, _) => frames++);
    await tester.pump(const Duration(seconds: 20));
    await settle(tester, 2);
    expect(frames, 0);

    container.read(kioskDimmedProvider.notifier).set(false);
    await settle(tester, 6);
    expect(frames, greaterThan(0));
    sub.close();
    count.close();
    await unmount(tester);
  });

  test('a danger that lasts comes back after ten minutes', () {
    expect(KioskAlertOverlay.remindAfter, const Duration(minutes: 10));
  });
}

const _inside = Offset(80, 40);
