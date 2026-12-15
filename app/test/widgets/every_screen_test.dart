import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/app/app.dart';
import 'package:open_smart_home/app/router/app_router.dart';
import 'package:open_smart_home/features/assist/presentation/assist_sheet.dart';
import 'package:open_smart_home/features/automations/presentation/ai_automation_screen.dart';
import 'package:open_smart_home/features/automations/presentation/automation_editor_screen.dart';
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
import 'package:open_smart_home/features/installer/homes_overview_screen.dart';
import 'package:open_smart_home/features/kiosk/application/kiosk_controller.dart';
import 'package:open_smart_home/features/kiosk/presentation/kiosk_alarm.dart';
import 'package:open_smart_home/features/kiosk/presentation/kiosk_leaving.dart';
import 'package:open_smart_home/features/media/presentation/media_sheet.dart';
import 'package:open_smart_home/features/notifications/presentation/notifications.dart';
import 'package:open_smart_home/features/search/command_palette.dart';
import 'package:open_smart_home/features/settings/presentation/settings_screen.dart';

import 'app_widget_test.dart' show goTo, pumpApp, settle, unmount;

/// Every screen and sheet, scrolled to its end, on a phone and on the wall
/// panel: whatever can be tapped has a name for TalkBack and is at least
/// 48 dp, and nothing throws or overflows.
final _findings = <String>{};

Future<void> _check(WidgetTester tester, String where) async {
  for (final g in [androidTapTargetGuideline, labeledTapTargetGuideline]) {
    final r = await g.evaluate(tester);
    for (final line in (r.reason ?? '').split('\n')) {
      if (r.passed || !line.startsWith('SemanticsNode')) continue;
      // Selectable text (an entity id to copy) is text, not a button.
      if (line.contains('isReadOnly')) continue;
      _findings.add('$where: $line');
    }
  }
  final e = tester.takeException();
  if (e != null) _findings.add('$where: ${'$e'.split('\n').first}');
}

Future<void> _scrollThrough(WidgetTester tester, String where) async {
  await _check(tester, where);
  for (var i = 0; i < 8; i++) {
    final s = [
      for (final e in find.byType(Scrollable).hitTestable().evaluate())
        if ((e as StatefulElement).state case final ScrollableState st
            when axisDirectionToAxis(st.axisDirection) == Axis.vertical &&
                st.position.maxScrollExtent > st.position.pixels + 1)
          st,
    ];
    if (s.isEmpty) return;
    s.sort(
      (a, b) =>
          b.position.viewportDimension.compareTo(a.position.viewportDimension),
    );
    final p = s.first.position;
    p.jumpTo(
      (p.pixels + p.viewportDimension * 0.8).clamp(0, p.maxScrollExtent),
    );
    await settle(tester, 3);
    await _check(tester, '$where ↓${i + 1}');
  }
}

Future<void> _popAll(WidgetTester tester) async {
  for (final n
      in tester.stateList<NavigatorState>(find.byType(Navigator)).toList()) {
    if (!n.mounted) continue;
    n.popUntil((r) => r.isFirst || r.settings is Page);
  }
  await settle(tester, 5);
}

void main() {
  testWidgets('every screen: named, finger-sized, no overflow', (tester) async {
    _findings.clear();
    final semantics = tester.ensureSemantics();
    await pumpApp(tester, signedIn: true, size: const Size(412, 915));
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
      for (final s in SettingsSection.values) AppRoutes.settingsSection(s.name),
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
      await _scrollThrough(tester, r);
    }
    final kinds = <Object>{};
    for (final d in c.read(homeSnapshotProvider).devices.values.toList()) {
      if (!kinds.add(d.kind)) continue;
      await goTo(tester, AppRoutes.device(d.id));
      await settle(tester, 8);
      await _scrollThrough(tester, 'device ${d.kind.name}');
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
          'ai automation': (x) => push(x, const AiAutomationScreen()),
          'automation editor': (x) => push(x, const AutomationEditorScreen()),
          'scene editor': (x) => push(x, const SceneEditorScreen()),
        }.entries) {
      unawaited(open(tester.element(find.byType(Scaffold).first)));
      await settle(tester, 12);
      await _scrollThrough(tester, name);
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
        await _scrollThrough(tester, 'kiosk ${size.width.toInt()} $r');
      }
    }
    expect(_findings, isEmpty, reason: _findings.join('\n'));
    semantics.dispose();
    await unmount(tester);
  }, timeout: const Timeout(Duration(minutes: 10)));
}
