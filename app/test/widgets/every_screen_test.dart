import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/app/app.dart';
import 'package:open_smart_home/app/router/app_router.dart';
import 'package:open_smart_home/features/assist/presentation/assist_sheet.dart';
import 'package:open_smart_home/features/automations/presentation/ai_automation_screen.dart';
import 'package:open_smart_home/features/automations/presentation/automation_editor_screen.dart';
import 'package:open_smart_home/features/automations/presentation/moods_screen.dart';
import 'package:open_smart_home/features/automations/presentation/scene_editor_screen.dart';
import 'package:open_smart_home/features/cameras/presentation/camera_recordings.dart';
import 'package:open_smart_home/features/connection/presentation/connection_check_screen.dart';
import 'package:open_smart_home/features/devices/application/device_providers.dart';
import 'package:open_smart_home/features/devices/presentation/all_lights.dart';
import 'package:open_smart_home/features/devices/presentation/big_slider.dart';
import 'package:open_smart_home/features/devices/presentation/device_health_view.dart';
import 'package:open_smart_home/features/devices/presentation/zigbee_map_screen.dart';
import 'package:open_smart_home/features/extras/automations_sheet.dart';
import 'package:open_smart_home/features/extras/batteries.dart';
import 'package:open_smart_home/features/extras/bedtime.dart';
import 'package:open_smart_home/features/extras/coming_home.dart';
import 'package:open_smart_home/features/extras/extras_sheet.dart';
import 'package:open_smart_home/features/extras/guest_wifi.dart';
import 'package:open_smart_home/features/extras/party.dart';
import 'package:open_smart_home/features/extras/sunrise_wake.dart';
import 'package:open_smart_home/features/extras/vacation.dart';
import 'package:open_smart_home/features/extras/week_wrapped.dart';
import 'package:open_smart_home/features/household/family_messages.dart';
import 'package:open_smart_home/features/authentication/application/session_controller.dart';
import 'package:open_smart_home/features/installer/home_service_screen.dart';
import 'package:open_smart_home/features/installer/homes_overview.dart';
import 'package:open_smart_home/features/installer/homes_overview_screen.dart';
import 'package:open_smart_home/features/installer/offer_screen.dart';
import 'package:open_smart_home/features/kiosk/application/kiosk_controller.dart';
import 'package:open_smart_home/features/kiosk/presentation/kiosk_alarm.dart';
import 'package:open_smart_home/features/kiosk/presentation/kiosk_leaving.dart';
import 'package:open_smart_home/features/media/presentation/media_sheet.dart';
import 'package:open_smart_home/features/notifications/presentation/notifications.dart';
import 'package:open_smart_home/features/search/command_palette.dart';
import 'package:open_smart_home/features/settings/presentation/settings_screen.dart';
import 'package:open_smart_home/features/rooms/presentation/room_guide_screen.dart';

import 'app_widget_test.dart' show goTo, pumpApp, settle, unmount;
import 'screen_checks.dart';

Future<void> _popAll(WidgetTester tester) async {
  for (final n
      in tester.stateList<NavigatorState>(find.byType(Navigator)).toList()) {
    if (!n.mounted) continue;
    n.popUntil((r) => r.isFirst || r.settings is Page);
  }
  await settle(tester, 5);
}

void main() {
  setUpAll(loadAppFont);

  for (final (name, phone, scale) in const [
    ('phone', Size(412, 915), 1.0),
    ('narrow phone, text 200 %', Size(360, 780), 2.0),
    ('phone on its side', Size(915, 412), 1.0),
    ('tablet', Size(1280, 800), 1.0),
  ]) {
    testWidgets('$name: named, finger-sized, no overflow', (tester) async {
      screenFindings.clear();
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      // Serbian words are the longer ones.
      tester.platformDispatcher.localesTestValue = const [Locale('sr')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      screenFindings.clear();
      final semantics = tester.ensureSemantics();
      await pumpApp(tester, signedIn: true, size: phone);
      await settle(tester, 10);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(SmartHomeApp)),
      );
      for (final r in [
        AppRoutes.home,
        AppRoutes.rooms,
        AppRoutes.favorites,
        AppRoutes.scenes,
        AppRoutes.settings,
        for (final s in SettingsSection.values)
          AppRoutes.settingsSection(s.name),
        AppRoutes.allDevices,
        AppRoutes.energy,
        AppRoutes.weather,
        AppRoutes.calendar,
        AppRoutes.activity,
        AppRoutes.houseCheck,
        AppRoutes.presenceSim,
        AppRoutes.todo,
        AppRoutes.boardList,
        AppRoutes.dashboardLayout,
        AppRoutes.addDevice,
        AppRoutes.installerSetup,
        AppRoutes.firstRun,
        AppRoutes.floorPlan,
        AppRoutes.recipes,
        AppRoutes.room('living_room'),
        AppRoutes.room('bedroom'),
      ]) {
        await goTo(tester, r);
        await settle(tester, 8);
        await checkScrolling(tester, r);
      }
      final kinds = <Object>{};
      for (final d in c.read(homeSnapshotProvider).devices.values.toList()) {
        if (!kinds.add(d.kind)) continue;
        await goTo(tester, AppRoutes.device(d.id));
        await settle(tester, 8);
        await checkScrolling(tester, 'device ${d.kind.name}');
      }
      await goTo(tester, AppRoutes.home);
      await settle(tester, 4);
      Future<void> push(BuildContext ctx, Widget w) =>
          Navigator.of(ctx).push(MaterialPageRoute<void>(builder: (_) => w));
      for (final MapEntry(key: name, value: open)
          in <String, Future<void> Function(BuildContext)>{
            'more': showExtras,
            'batteries': showBatteries,
            'vacation': showVacation,
            'coming home': showComingHome,
            'guest wifi': showGuestWifi,
            'party': showParty,
            'sunrise': showSunriseWake,
            'wrapped': showWeekWrapped,
            'bedtime': showBedtime,
            'search': showCommandPalette,
            'assist': showAssist,
            'messages': showFamilyMessages,
            'all lights': showAllLightsSheet,
            'automations': showAutomations,
            'homes overview': showHomesOverview,
            'kiosk alarm': showKioskAlarm,
            'big slider': (x) => showBigSlider(x, 'light.living_room_main'),
            'leaving': showKioskLeaving,
            'notifications': showNotificationsSheet,
            'zigbee': showZigbeeMap,
            'health': showDeviceHealth,
            'media': showMediaSheet,
            'recordings': openRecordings,
            'connection check': (x) => push(x, const ConnectionCheckScreen()),
            'quote': (x) => push(x, const OfferScreen()),
            'home service': (x) => push(
              x,
              HomeServiceScreen(
                health: summarizeHome(
                  'Demo',
                  c.read(activeProfileProvider)!,
                  const [],
                ),
              ),
            ),
            'ai automation': (x) => push(x, const AiAutomationScreen()),
            'automation editor': (x) => push(x, const AutomationEditorScreen()),
            'scene editor': (x) => push(x, const SceneEditorScreen()),
            'moods': (x) => push(x, const MoodsScreen()),
            'rooms and names': (x) => push(x, const RoomGuideScreen()),
          }.entries) {
        unawaited(open(tester.element(find.byType(Scaffold).first)));
        await settle(tester, 12);
        await checkScrolling(tester, name);
        await _popAll(tester);
      }
      c.read(kioskActiveProvider.notifier).enter();
      for (final size in const [Size(1280, 800), Size(800, 1280)]) {
        tester.view.physicalSize = size;
        for (final r in [
          AppRoutes.kiosk,
          AppRoutes.room('living_room', kiosk: true),
        ]) {
          await goTo(tester, r);
          await settle(tester, 10);
          await checkScrolling(tester, 'kiosk ${size.width.toInt()} $r');
        }
      }
      expect(screenFindings, isEmpty, reason: screenFindings.join('\n'));
      semantics.dispose();
      await unmount(tester);
    }, timeout: const Timeout(Duration(minutes: 10)));
  }
}
