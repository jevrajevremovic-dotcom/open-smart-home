import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/card_chips.dart';
import '../../extras/week_wrapped.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/localization/l10n.dart';
import '../../../app/router/app_router.dart';
import '../../../app/theme/app_theme.dart';
import '../../assist/presentation/assist_sheet.dart';
import '../../authentication/application/session_controller.dart';
import '../../cameras/application/camera_providers.dart';
import '../../cameras/presentation/camera_view.dart';
import '../../calendar/application/calendar_providers.dart';
import '../../calendar/presentation/calendar_browser.dart';
import '../../calendar/presentation/calendar_widgets.dart';
import '../../dashboard/presentation/dashboard_screen.dart'
    show
        ConnectionProblemCard,
        CriticalAlertsBanner,
        HomeSentence,
        NowPlayingCard;
import '../../../core/widgets/edge_fade.dart';
import '../../devices/presentation/stale_data_banner.dart';
import '../../todo/todo_lists.dart';
import '../../todo/todo_screen.dart' show TodoListsCard;
import '../../weather/presentation/weather_card.dart';
import '../../dashboard/application/home_summaries.dart';
import '../../dashboard/presentation/on_now_strip.dart';
import '../../devices/application/device_command_service.dart';
import '../../devices/application/device_groups.dart';
import '../../devices/application/device_providers.dart';
import '../../devices/domain/device_command.dart';
import '../../devices/domain/device_kind.dart';
import '../../devices/domain/smart_home_device.dart';
import '../../devices/presentation/device_actions.dart';
import '../../devices/presentation/device_history.dart';
import '../../devices/presentation/device_detail_screen.dart'
    show deviceControlsFor;
import '../../devices/presentation/device_presentation.dart';
import '../../devices/presentation/device_state_layer.dart';
import '../../devices/presentation/switch_on_spread.dart';
import '../../energy/application/energy_providers.dart';
import '../../energy/data/energy_repository.dart';
import '../../energy/presentation/energy_format.dart';
import '../../household/application/household_providers.dart';
import '../../household/family_messages.dart';
import '../../household/presentation/person_avatar.dart';
import '../../rooms/presentation/room_look.dart';
import '../../rooms/presentation/room_photo.dart';
import '../../timers/kiosk_timers.dart';
import '../../extras/celebrations.dart';
import '../../extras/extras_sheet.dart';
import '../../scenes/presentation/scene_colors.dart';
import '../application/kiosk_controller.dart';
import '../application/kiosk_people.dart';
import '../data/kiosk_settings.dart';
import 'kiosk_alarm.dart';
import 'kiosk_bundle_detail.dart';
import 'kiosk_leaving.dart';
import 'kiosk_media_panel.dart';
import 'kiosk_quick_controls.dart';
import '../application/kiosk_now.dart';
import '../../dashboard/presentation/weather_sky.dart';
import 'kiosk_motion.dart';
import 'pin_dialog.dart';
import 'thermostat_dial.dart';
import '../../../app/brand.dart';
import '../../floor_plan/floor_plan.dart';

/// Chosen in the left column for the devices without a room (`null` is
/// the home overview).
const kioskNoRoom = '__no_room__';

/// The area id behind a [kioskColumnsRoomProvider] value (`null` for
/// [kioskNoRoom]: Home Assistant's "no area").
String? _areaOf(String roomId) => roomId == kioskNoRoom ? null : roomId;

/// Room shown in the middle column (`null` = the home overview).
class KioskColumnsRoom extends Notifier<String?> {
  @override
  String? build() => null;

  // ignore: use_setters_to_change_properties
  void select(String? roomId) => state = roomId;
}

final kioskColumnsRoomProvider = NotifierProvider<KioskColumnsRoom, String?>(
  KioskColumnsRoom.new,
);

/// Device shown in the right column (`null` = the room's first climate
/// device, light or other device).
class KioskColumnsDevice extends Notifier<String?> {
  @override
  String? build() => null;

  // ignore: use_setters_to_change_properties
  void select(String? deviceId) => state = deviceId;
}

final kioskColumnsDeviceProvider =
    NotifierProvider<KioskColumnsDevice, String?>(KioskColumnsDevice.new);

/// This week's energy, by day, for the right column (refreshed hourly).
final _weekEnergyProvider = FutureProvider.autoDispose<EnergyReport?>((
  ref,
) async {
  final timer = Timer(const Duration(hours: 1), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  final prefs = await ref.watch(energyPrefsProvider.future);
  final repository = ref.watch(energyRepositoryProvider);
  if (prefs == null || repository == null) return null;
  return repository.loadReport(prefs, EnergyRange.week, now: DateTime.now());
});

/// The "columns" kiosk (like a tablet home app): tools, people, scenes and
/// rooms on the left (automations are under "More"); the home overview
/// (weather, calendar, music, lists) or the chosen room's devices in the
/// middle; the chosen device's controls on the right. Follows the app's light or dark theme. Left
/// alone, it goes back to the home overview.
class KioskColumnsLayout extends ConsumerStatefulWidget {
  const KioskColumnsLayout({super.key});

  @override
  ConsumerState<KioskColumnsLayout> createState() => _KioskColumnsLayoutState();
}

class _KioskColumnsLayoutState extends ConsumerState<KioskColumnsLayout> {
  Timer? _idle;

  @override
  void dispose() {
    _idle?.cancel();
    super.dispose();
  }

  /// Direction of the last swipe (1 = to the next room), for the slide.
  double _direction = 1;

  void _step(List<String?> order, String? current, int by) {
    final i = order.indexOf(current);
    final next = i + by;
    if (i < 0 || next < 0 || next >= order.length) return;
    setState(() => _direction = by.toDouble());
    ref.read(kioskColumnsRoomProvider.notifier).select(order[next]);
    ref.read(kioskColumnsDeviceProvider.notifier).select(null);
  }

  void _touched() {
    _idle?.cancel();
    final after = ref.read(kioskSettingsProvider).returnHomeAfter;
    _idle = Timer(
      after > Duration.zero ? after : const Duration(minutes: 1),
      () {
        if (!mounted) return;
        ref.read(kioskColumnsRoomProvider.notifier).select(null);
        ref.read(kioskColumnsDeviceProvider.notifier).select(null);
        // Whoever was at the panel has left: everyone's view again.
        ref.read(kioskUserProvider.notifier).select(null);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rooms = ref.watch(roomsProvider);
    final chosen = ref.watch(kioskColumnsRoomProvider);
    // `null` = the home overview.
    final unassigned = ref.watch(
      deviceIdsByRoomProvider.select((m) => (m[null] ?? const []).isNotEmpty),
    );
    final roomId =
        (chosen == kioskNoRoom && unassigned) ||
            rooms.any((r) => r.id == chosen)
        ? chosen
        : null;
    // Narrow: a chosen device opens in a sheet instead of the right column.
    ref
      ..listen(kioskColumnsDeviceProvider, (_, id) {
        if (id != null && !_wide && mounted) _openDetail(roomId);
      })
      ..listen(kioskColumnsRoomProvider, (_, _) {
        _scaffold.currentState?.closeDrawer();
      });
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _touched(),
      child: LayoutBuilder(
        builder: (context, c) {
          // Three columns need a landscape tablet; portrait drops the right
          // one, and a phone-sized screen keeps the rooms in a drawer.
          _wide = c.maxWidth >= 1100 && c.maxWidth > c.maxHeight;
          final compact = c.maxWidth < 720;
          final middle = Material(
            // White cards need the linen page behind them (light); in the
            // dark the deepest tone sets the cards off.
            color: scheme.brightness == Brightness.light
                ? scheme.surface
                : scheme.surfaceContainerLowest,
            // Swipe left/right: next/previous room (Home first).
            child: GestureDetector(
              key: const Key('kioskColumnsSwipe'),
              behavior: HitTestBehavior.translucent,
              onHorizontalDragEnd: (e) {
                final v = e.primaryVelocity ?? 0;
                if (v.abs() < 300) return;
                _step(
                  [
                    null,
                    for (final r in rooms) r.id,
                    if (unassigned) kioskNoRoom,
                  ],
                  roomId,
                  v < 0 ? 1 : -1,
                );
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const StaleDataBanner(),
                  const ConnectionProblemCard(),
                  // The full-screen alerts keep a red bar of their own.
                  if (!ref.watch(
                    kioskSettingsProvider.select((s) => s.alertOverlay),
                  ))
                    const CriticalAlertsBanner(),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      // Fade-through: the old room is gone before the new
                      // one comes, so the two never show at once.
                      switchInCurve: const Interval(
                        0.45,
                        1,
                        curve: Curves.easeOut,
                      ),
                      switchOutCurve: const Interval(
                        0.45,
                        1,
                        curve: Curves.easeIn,
                      ),
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween(
                            begin: Offset(0.06 * _direction, 0),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      ),
                      child: KeyedSubtree(
                        key: ValueKey(roomId ?? 'home'),
                        child: roomId == null
                            ? _HomeOverview(withQuickControls: !_wide)
                            : _RoomColumn(roomId: roomId, withDetail: _wide),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
          return Scaffold(
            key: _scaffold,
            backgroundColor: scheme.surfaceContainerLow,
            drawer: compact
                ? Drawer(
                    backgroundColor: scheme.surfaceContainerLow,
                    child: _Sidebar(roomId: roomId),
                  )
                : null,
            body: Material(
              key: const Key('kioskColumns'),
              color: scheme.surfaceContainerLow,
              child: SafeArea(
                // Narrow: the drawer's button in a row of its own, top-left
                // where the drawer comes from, so it never lands on a
                // header's own controls (overview, room or details).
                child: compact
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // The row belongs to the page under it.
                          ColoredBox(
                            color: scheme.brightness == Brightness.light
                                ? scheme.surface
                                : scheme.surfaceContainerLowest,
                            child: SizedBox(
                              width: double.infinity,
                              child: Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    12,
                                    8,
                                    12,
                                    0,
                                  ),
                                  child: IconButton.filledTonal(
                                    key: const Key('kioskColumnsMenu'),
                                    tooltip: context.l10n.navRooms,
                                    icon: const Icon(Icons.menu),
                                    onPressed: () =>
                                        _scaffold.currentState?.openDrawer(),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(child: middle),
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: _wide ? 300 : 260,
                            child: _Sidebar(roomId: roomId),
                          ),
                          Expanded(child: middle),
                          if (_wide) ...[
                            VerticalDivider(
                              width: 1,
                              color: scheme.outlineVariant,
                            ),
                            SizedBox(
                              width: 380,
                              // Another device slides in from the right.
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 240),
                                switchInCurve: const Interval(
                                  0.45,
                                  1,
                                  curve: Curves.easeOut,
                                ),
                                switchOutCurve: const Interval(
                                  0.45,
                                  1,
                                  curve: Curves.easeIn,
                                ),
                                transitionBuilder: (child, animation) =>
                                    FadeTransition(
                                      opacity: animation,
                                      child: SlideTransition(
                                        position:
                                            Tween(
                                              begin: const Offset(0.08, 0),
                                              end: Offset.zero,
                                            ).animate(
                                              CurvedAnimation(
                                                parent: animation,
                                                curve: Curves.easeOutCubic,
                                              ),
                                            ),
                                        child: child,
                                      ),
                                    ),
                                child: KeyedSubtree(
                                  key: ValueKey(
                                    '${roomId ?? 'home'}|'
                                    '${ref.watch(kioskColumnsDeviceProvider)}',
                                  ),
                                  child: _DetailColumn(roomId: roomId),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
            ),
          );
        },
      ),
    );
  }

  final _scaffold = GlobalKey<ScaffoldState>();

  /// Whether the right column is shown (set on layout).
  bool _wide = true;

  bool _sheetOpen = false;

  /// The chosen device's details in a sheet (no right column).
  Future<void> _openDetail(String? roomId) async {
    if (_sheetOpen) return;
    _sheetOpen = true;
    await showModalBottomSheet<void>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.85,
        child: _DetailColumn(roomId: roomId),
      ),
    );
    _sheetOpen = false;
    if (mounted) ref.read(kioskColumnsDeviceProvider.notifier).select(null);
  }
}

/// No room chosen: the day at a glance.
class _HomeOverview extends ConsumerWidget {
  const _HomeOverview({this.withQuickControls = false});

  /// No right column (portrait): the quick controls come last here.
  final bool withQuickControls;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Refreshed every half minute: the greeting turns with the day.
    final now = ref.watch(kioskNowProvider);
    final dayGreeting = switch (now.hour) {
      >= 5 && < 12 => l10n.greetingMorning,
      >= 12 && < 18 => l10n.greetingAfternoon,
      >= 18 && < 23 => l10n.greetingEvening,
      _ => l10n.greetingNight,
    };
    final user = ref.watch(kioskUserProvider);
    final userName = user == null
        ? null
        : ref.watch(deviceProvider(user).select((d) => d?.name));
    final greeting = userName == null
        ? dayGreeting
        : l10n.kioskGreetingName(dayGreeting, firstName(userName));
    final hasLists = ref.watch(todoListsProvider).isNotEmpty;
    final cards = ref.watch(kioskSettingsProvider.select((s) => s.homeCards));
    return Stack(
      children: [
        // The sky outside, faintly, behind the greeting; December's snow
        // (a birthday's confetti) falls in that sky only, behind the text
        // and never over a control.
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 220,
          child: IgnorePointer(
            child: Stack(
              fit: StackFit.expand,
              children: [WeatherSky(), CelebrationLayer()],
            ),
          ),
        ),
        ListView(
          key: const Key('kioskColumnsOverview'),
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
          children: [
            Row(
              children: [
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 800),
                    child: Text(
                      greeting,
                      key: ValueKey(greeting),
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('kioskHomeCardsEdit'),
                  tooltip: l10n.kioskHomeCards,
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const _HomeCardsDialog(),
                  ),
                  icon: const Icon(Icons.tune),
                ),
              ],
            ),
            // A birthday and the week's story are said here, under the
            // greeting, not in banners of their own.
            const _BirthdayLine(),
            const SizedBox(height: 8),
            // The air advice is part of the sentence, as on the phone.
            HomeSentence(
              padding: EdgeInsets.zero,
              style: theme.textTheme.titleMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w400,
              ),
            ),
            const _WeekLine(),
            const OnNowStrip(padding: EdgeInsets.only(top: 12)),
            const SizedBox(height: 4),
            // The household's choice and order of cards (Edit, top right).
            for (final card in cards)
              if (switch (card) {
                HomeCard.cameras =>
                  ref.watch(
                        kioskSettingsProvider.select((s) => s.showCameras),
                      ) &&
                      ref.watch(cameraIdsProvider).isNotEmpty,
                HomeCard.lists => hasLists,
                HomeCard.floorPlan => ref.watch(hasFloorPlanProvider),
                _ => true,
              }) ...[
                const SizedBox(height: 16),
                switch (card) {
                  HomeCard.cameras => const _OverviewCameras(),
                  HomeCard.weather => const WeatherSection(
                    allowDeviceLocation: false,
                  ),
                  HomeCard.media => const NowPlayingCard(),
                  HomeCard.calendar => const _OverviewCalendar(),
                  HomeCard.lists => const TodoListsCard(),
                  HomeCard.floorPlan => const FloorPlanCard(),
                },
              ],
            if (withQuickControls) ...[
              const SizedBox(height: 24),
              const KioskQuickControls(),
            ],
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Left: home, tools, people, search (Assist), scenes, rooms
// ---------------------------------------------------------------------------

class _Sidebar extends ConsumerWidget {
  const _Sidebar({required this.roomId});

  final String? roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final title =
        ref.watch(homeSnapshotProvider.select((s) => s.locationName)) ??
        ref.watch(serverConfigProvider).value?.locationName ??
        Brand.name(l10n);
    final rooms = ref.watch(roomsProvider);
    final devices = ref.watch(homeSnapshotProvider.select((s) => s.devices));
    final scenes = ref
        .watch(dashboardSummaryProvider.select((s) => s.sceneIds))
        .map((id) => devices[id])
        .whereType<SmartHomeDevice>()
        .take(8)
        .toList();
    final alarm = ref.watch(kioskAlarmProvider);
    final messages = ref.watch(familyMessagesProvider.select((m) => m.length));

    Widget label(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );

    final tools = [
      _ToolTile(
        key: const Key('kioskTimer'),
        icon: Icons.timer_outlined,
        label: l10n.timerTitle,
        onTap: () => showTimerPicker(context, ref),
      ),
      if (alarm != null)
        _ToolTile(
          key: const Key('kioskAlarm'),
          icon:
              alarm.state.alarmState == AlarmState.disarmed ||
                  alarm.state.alarmState == null
              ? Icons.shield_outlined
              : Icons.shield,
          label: l10n.kioskToolAlarm,
          tooltip: DevicePresentation.status(l10n, alarm),
          onTap: () => showKioskAlarm(context),
        ),
      _ToolTile(
        key: const Key('kioskLeaving'),
        icon: Icons.directions_walk,
        label: l10n.kioskLeaving,
        onTap: () => showKioskLeaving(context),
      ),
      _ToolTile(
        key: const Key('kioskMessages'),
        icon: Icons.forum_outlined,
        label: l10n.familyMessages,
        badge: messages,
        onTap: () => showFamilyMessages(context),
      ),
      _ToolTile(
        key: const Key('kioskExtras'),
        icon: Icons.apps,
        label: l10n.extrasTitle,
        onTap: () => showExtras(context),
      ),
    ];

    return ListView(
      key: const Key('kioskColumnsLeft'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            // For whoever looks after the panel: quiet, behind a PIN.
            IconButton(
              key: const Key('kioskExit'),
              tooltip: l10n.kioskExit,
              onPressed: () async {
                if (await showKioskExitDialog(context, ref) &&
                    context.mounted) {
                  context.go(AppRoutes.home);
                }
              },
              icon: Icon(Icons.lock_outline, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Three to a row, each with its name: read and hit from afar.
        LayoutBuilder(
          builder: (context, c) {
            const gap = 8.0;
            final perRow = largeText(context)
                ? 2
                : c.maxWidth >= 240
                ? 3
                : 2;
            final width = (c.maxWidth - gap * (perRow - 1)) / perRow;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final t in tools) SizedBox(width: width, child: t),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        // Who is at the panel: their greeting and quick controls; tapping
        // again (or a while untouched) goes back to everyone.
        Wrap(
          spacing: 4,
          runSpacing: 8,
          children: [
            for (final id in ref.watch(peopleIdsProvider).take(6))
              _PersonButton(personId: id),
          ],
        ),
        const SizedBox(height: 12),
        // Search = ask Assist (by text or by voice).
        Material(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            key: const Key('kioskAssist'),
            borderRadius: BorderRadius.circular(16),
            onTap: () => showAssist(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
              child: Row(
                children: [
                  Icon(Icons.search, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.kioskAssistShort,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('kioskAssistMic'),
                    tooltip: l10n.assistMic,
                    onPressed: () => showAssist(context, listen: true),
                    icon: Icon(Icons.mic_none, color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (scenes.isNotEmpty) ...[
          label(l10n.scenesTitle),
          SizedBox(
            // The circle and two lines of its name, as large as set.
            height: 68 + MediaQuery.textScalerOf(context).scale(18) * 2,
            // A faded edge says there are more to the side.
            child: EdgeFade(
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [for (final s in scenes) _SceneCircle(scene: s)],
              ),
            ),
          ),
        ],
        label(l10n.navRooms),
        _HomeRow(selected: roomId == null),
        for (final r in rooms)
          _RoomRow(
            key: ValueKey('kioskColumnsRoom-${r.id}'),
            roomId: r.id,
            name: r.name,
            icon: r.icon,
            selected: r.id == roomId,
          ),
        // Devices Home Assistant has in no area: still reachable.
        if ((ref.watch(deviceIdsByRoomProvider)[null] ?? const []).isNotEmpty)
          _RoomRow(
            key: const ValueKey('kioskColumnsRoom-none'),
            roomId: kioskNoRoom,
            name: l10n.roomNoRoom,
            icon: null,
            selected: roomId == kioskNoRoom,
          ),
      ],
    );
  }
}

/// "Happy birthday, Ana!" on the day (birthdays are set per member), as a
/// line under the greeting.
class _BirthdayLine extends ConsumerWidget {
  const _BirthdayLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = ref.watch(birthdaysTodayProvider);
    if (ids.isEmpty) return const SizedBox.shrink();
    final names = [for (final id in ids) ?ref.watch(deviceProvider(id))?.name]
        .map(firstName)
        .join(', ');
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    return Padding(
      key: const Key('kioskBirthday'),
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(Icons.cake_outlined, color: color, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              context.l10n.birthdayGreeting(names),
              style: theme.textTheme.headlineSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sunday evening until Monday noon: the week's story, one tap away, as a
/// link under the home sentence.
class _WeekLine extends ConsumerWidget {
  const _WeekLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(kioskNowProvider);
    final show =
        (now.weekday == DateTime.sunday && now.hour >= 17) ||
        (now.weekday == DateTime.monday && now.hour < 12);
    if (!show) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const Key('kioskWeek'),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          ),
          onPressed: () => showWeekWrapped(context),
          icon: const Icon(Icons.auto_awesome_outlined),
          label: Text(context.l10n.kioskWeekBanner),
        ),
      ),
    );
  }
}

/// A member of the household: their face and first name.
class _PersonButton extends ConsumerWidget {
  const _PersonButton({required this.personId});

  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final chosen = ref.watch(kioskUserProvider) == personId;
    final name = ref.watch(deviceProvider(personId).select((d) => d?.name));
    return Semantics(
      button: true,
      selected: chosen,
      label: name == null ? null : context.l10n.kioskPersonButton(name),
      child: InkWell(
        key: ValueKey('kioskPerson-$personId'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => ref.read(kioskUserProvider.notifier).toggle(personId),
        child: SizedBox(
          width: largeText(context) ? 112 : 64,
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: chosen ? scheme.primary : Colors.transparent,
                    width: 3,
                  ),
                ),
                child: PersonAvatar(personId: personId, size: 44),
              ),
              const SizedBox(height: 2),
              // Said already by the button's label.
              ExcludeSemantics(
                child: Text(
                  name == null ? '' : firstName(name),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: chosen ? scheme.primary : scheme.onSurfaceVariant,
                    fontWeight: chosen ? FontWeight.w700 : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Ana Petrović" → "Ana".
String firstName(String name) => name.trim().split(RegExp(r'\s+')).first;

/// A tool in the left column: icon with its name under it, big enough to
/// read and hit from across the room.
class _ToolTile extends StatelessWidget {
  const _ToolTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.tooltip,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// More than the label says (the alarm's state).
  final String? tooltip;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final glyph = Icon(icon, color: scheme.primary, size: 28);
    final tile = Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 76),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (badge > 0)
                  Badge.count(count: badge, child: glyph)
                else
                  glyph,
                const SizedBox(height: 6),
                Text(
                  label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? tile : Tooltip(message: tooltip, child: tile);
  }
}

class _SceneCircle extends ConsumerWidget {
  const _SceneCircle({required this.scene});

  final SmartHomeDevice scene;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SizedBox(
      // Room for the word too, not only the circle.
      width: largeText(context) ? 128 : 80,
      child: Column(
        children: [
          Material(
            key: ValueKey('kioskColumnsScene-${scene.id}'),
            color: scheme.surfaceContainerHighest,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () =>
                  runDeviceCommand(context, ref, scene, const Activate()),
              // The scene's own colours, when Home Assistant has them.
              child: SceneSwatch(
                sceneId: scene.id,
                icon: DevicePresentation.icon(scene),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            scene.name,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium,
          ),
        ],
      ),
    );
  }
}

/// What is coming: today and the next two days as a list. The month is a
/// tap away ("Whole month"), not a grid that fills the overview.
class _OverviewCalendar extends ConsumerWidget {
  const _OverviewCalendar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final palette = CalendarPalette.of(theme);
    final today = DateUtils.dateOnly(ref.watch(kioskNowProvider));
    final calendars = ref.watch(calendarsProvider);
    // The month's events reach three weeks into the next one.
    final events = ref.watch(
      calendarMonthEventsProvider(DateTime(today.year, today.month)),
    );
    final muted = theme.textTheme.bodyLarge?.copyWith(color: palette.muted);
    final Widget body;
    if (calendars.hasValue && calendars.value!.isEmpty) {
      body = Text(
        l10n.calendarNone,
        key: const Key('calendarNone'),
        style: muted,
      );
    } else if ((calendars.hasError && !calendars.hasValue) ||
        (events.hasError && !events.hasValue)) {
      body = Text(l10n.calendarUnavailable, style: muted);
    } else if (!events.hasValue) {
      body = LinearProgressIndicator(color: palette.accent, minHeight: 2);
    } else {
      body = CalendarAgenda(
        key: const Key('calendarAgenda'),
        events: events.value!,
        from: today,
        palette: palette,
        days: 3,
        shrinkWrap: true,
      );
    }
    return Card(
      key: const Key('kioskColumnsCalendar'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 8, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.calendarTitle,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                TextButton.icon(
                  key: const Key('kioskCalendarMonth'),
                  onPressed: () => _showMonth(context),
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text(l10n.kioskCalendarMonth),
                ),
              ],
            ),
            body,
          ],
        ),
      ),
    );
  }

  /// The whole month (and its agenda) over the panel; closes like any
  /// dialog.
  static Future<void> _showMonth(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) {
      final theme = Theme.of(context);
      final l10n = context.l10n;
      final size = MediaQuery.sizeOf(context);
      // Two halves need their full size: on an upright tablet the grid
      // would shrink below a finger.
      final wide = size.width >= 900;
      final header = Row(
        children: [
          Expanded(
            child: Text(l10n.calendarTitle, style: theme.textTheme.titleLarge),
          ),
          IconButton(
            key: const Key('kioskCalendarClose'),
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      );
      final browser = CalendarBrowser(
        key: const Key('kioskCalendarDialog'),
        palette: CalendarPalette.of(theme),
        wide: wide,
        evenSplit: true,
        fitGrid: wide,
        gridScale: wide ? 1.2 : 1,
        header: wide ? header : null,
      );
      return Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: SizedBox(
          width: 920,
          height: math.min(600, size.height - 48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 16),
            child: wide ? browser : ListView(children: [header, browser]),
          ),
        ),
      );
    },
  );
}

/// Which cards the home overview shows, and in what order (drag).
class _HomeCardsDialog extends ConsumerStatefulWidget {
  const _HomeCardsDialog();

  @override
  ConsumerState<_HomeCardsDialog> createState() => _HomeCardsDialogState();
}

class _HomeCardsDialogState extends ConsumerState<_HomeCardsDialog> {
  late final List<HomeCard> _order = [
    ...ref.read(kioskSettingsProvider).homeCards,
    for (final c in HomeCard.values)
      if (!ref.read(kioskSettingsProvider).homeCards.contains(c)) c,
  ];
  late final Set<HomeCard> _shown = {
    ...ref.read(kioskSettingsProvider).homeCards,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    String label(HomeCard c) => switch (c) {
      HomeCard.cameras => l10n.camerasTitle,
      HomeCard.weather => l10n.dashCardWeather,
      HomeCard.media => l10n.mediaTitle,
      HomeCard.calendar => l10n.calendarTitle,
      HomeCard.lists => l10n.todoTitle,
      HomeCard.floorPlan => l10n.floorPlanTitle,
    };
    IconData icon(HomeCard c) => switch (c) {
      HomeCard.cameras => Icons.videocam_outlined,
      HomeCard.weather => Icons.wb_cloudy_outlined,
      HomeCard.media => Icons.music_note_outlined,
      HomeCard.calendar => Icons.calendar_month_outlined,
      HomeCard.lists => Icons.checklist,
      HomeCard.floorPlan => Icons.map_outlined,
    };
    return AlertDialog(
      title: Text(l10n.kioskHomeCards),
      content: SizedBox(
        width: 420,
        height: 380,
        child: ReorderableListView(
          buildDefaultDragHandles: false,
          onReorderItem: (from, to) => setState(() {
            _order.insert(to, _order.removeAt(from));
          }),
          children: [
            for (final (i, c) in _order.indexed)
              CheckboxListTile(
                key: ValueKey('kioskHomeCard-${c.name}'),
                value: _shown.contains(c),
                onChanged: (v) => setState(
                  () => v == true ? _shown.add(c) : _shown.remove(c),
                ),
                secondary: ReorderableDragStartListener(
                  index: i,
                  child: const Icon(Icons.drag_handle),
                ),
                title: Row(
                  children: [
                    Icon(icon(c), size: 20),
                    const SizedBox(width: 10),
                    Text(label(c)),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('kioskHomeCardsSave'),
          onPressed: () {
            final navigator = Navigator.of(context);
            ref
                .read(kioskSettingsProvider.notifier)
                .update(
                  (s) => s.copyWith(
                    homeCards: [
                      for (final c in _order)
                        if (_shown.contains(c)) c,
                    ],
                  ),
                );
            navigator.pop();
          },
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// The home's cameras on the overview: one picture, chips to switch.
class _OverviewCameras extends ConsumerStatefulWidget {
  const _OverviewCameras();

  @override
  ConsumerState<_OverviewCameras> createState() => _OverviewCamerasState();
}

class _OverviewCamerasState extends ConsumerState<_OverviewCameras> {
  String? _chosen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final ids = ref.watch(cameraIdsProvider);
    final id = ids.contains(_chosen) ? _chosen! : ids.first;
    final camera = ref.watch(deviceProvider(id));
    return Card(
      key: const Key('kioskColumnsCameras'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.camerasTitle, style: theme.textTheme.titleMedium),
            if (ids.length > 1) ...[
              const SizedBox(height: 10),
              CardChips(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in ids)
                      ChoiceChip(
                        key: ValueKey('kioskColumnsCamera-$c'),
                        label: Text(ref.watch(deviceProvider(c))?.name ?? c),
                        selected: c == id,
                        onSelected: (_) => setState(() => _chosen = c),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            // A glance, not a wall of video: a picture-sized view, the
            // full one a tap away.
            if (camera != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: _CameraCard(camera: camera),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// "Home": back to the overview.
class _HomeRow extends ConsumerWidget {
  const _HomeRow({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = selected ? scheme.onPrimary : scheme.onSurface;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        key: const Key('kioskColumnsHome'),
        color: selected ? scheme.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            ref.read(kioskColumnsRoomProvider.notifier).select(null);
            ref.read(kioskColumnsDeviceProvider.notifier).select(null);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                Icon(
                  Icons.home_outlined,
                  color: selected ? fg : scheme.primary,
                ),
                const SizedBox(width: 14),
                Text(
                  l10n.navHome,
                  style: theme.textTheme.titleMedium?.copyWith(color: fg),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoomRow extends ConsumerWidget {
  const _RoomRow({
    super.key,
    required this.roomId,
    required this.name,
    required this.icon,
    required this.selected,
  });

  final String roomId;
  final String name;
  final String? icon;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final summary = ref.watch(roomSummaryProvider(_areaOf(roomId)));
    final fg = selected ? scheme.onPrimary : scheme.onSurface;
    final look = roomLookOf(ref, _areaOf(roomId), icon, name);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? scheme.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            ref.read(kioskColumnsRoomProvider.notifier).select(roomId);
            ref.read(kioskColumnsDeviceProvider.notifier).select(null);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                Icon(look.icon, color: selected ? fg : look.color),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(color: fg),
                  ),
                ),
                if (summary.lightsOn > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Icon(
                      Icons.lightbulb,
                      size: 18,
                      semanticLabel: context.l10n.onNowLights(summary.lightsOn),
                      color: selected
                          ? fg
                          : context.deviceAccents.of(DeviceAccent.light).icon,
                    ),
                  ),
                if (summary.alertCount > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Tooltip(
                      message: context.l10n.kioskRoomAlert,
                      child: Icon(
                        Icons.error,
                        size: 20,
                        semanticLabel: context.l10n.kioskRoomAlert,
                        color: selected ? fg : context.statusColors.critical,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Middle: the room
// ---------------------------------------------------------------------------

class _RoomColumn extends ConsumerWidget {
  const _RoomColumn({required this.roomId, this.withDetail = false});

  final String? roomId;

  /// The right column is shown: the device in it is marked here, also
  /// when nothing was chosen and it shows the room's first device.
  final bool withDetail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (roomId == null) {
      return Center(child: Text(l10n.kioskColumnsNoRooms));
    }
    final room = ref
        .watch(roomsProvider)
        .where((r) => r.id == roomId)
        .firstOrNull;
    final area = _areaOf(roomId!);
    final summary = ref.watch(roomSummaryProvider(area));
    final ids = ref.watch(deviceIdsByRoomProvider)[area] ?? const <String>[];
    final devices = [for (final id in ids) ?ref.watch(deviceProvider(id))]
        .where((d) => !d.isAuxiliary && !d.kind.isRoutine)
        .toList();
    final media = devices
        .where(
          (d) =>
              d.kind == DeviceKind.mediaPlayer || d.kind == DeviceKind.speaker,
        )
        .firstOrNull;
    final cameras = devices.where((d) => d.kind == DeviceKind.camera).toList();
    // One card per physical device (its buttons, modes and sensors
    // together), not one per entity.
    final accessories = groupDevices([
      for (final d in devices)
        if (d.id != media?.id && d.kind != DeviceKind.camera) d,
    ]);
    final chosen = ref.watch(kioskColumnsDeviceProvider);
    final selected = !withDetail
        ? chosen
        : chosen != null &&
              (chosen.startsWith('group:') ||
                  devices.any((d) => d.id == chosen))
        ? chosen
        : _DetailColumn._fallback(devices);
    String n(double v, String unit) =>
        formatNumber(l10n.localeName, v, unit: unit);

    return ListView(
      key: ValueKey('kioskColumnsRoomView-$roomId'),
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
      children: [
        // The room's own photo (chosen on this tablet), when it has one.
        if (roomId case final id? when _areaOf(id) != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: RoomPhotoHeader(roomId: id, height: 200),
          ),
        // The room's name stays whole; its readings sit beside it when
        // there is room, and under it on a narrow panel.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 16,
          runSpacing: 4,
          children: [
            Text(
              roomId == kioskNoRoom ? l10n.roomNoRoom : room?.name ?? '',
              key: const Key('kioskColumnsRoomTitle'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.displaySmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (summary.humidity != null) ...[
                  Icon(
                    Icons.water_drop_outlined,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                  CountUpText(
                    value: summary.humidity!,
                    format: (v) => n(v, '%'),
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(width: 14),
                ],
                if (summary.temperature != null) ...[
                  Icon(
                    Icons.thermostat,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                  CountUpText(
                    value: summary.temperature!,
                    format: (v) => n(v, '°'),
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ],
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text(l10n.kioskColumnsDevices, style: theme.textTheme.titleMedium),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, c) {
            final columns = math.max(2, (c.maxWidth / 170).floor());
            final width = (c.maxWidth - 12 * (columns - 1)) / columns;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final (i, g) in accessories.indexed)
                  SizedBox(
                    width: width,
                    // Taller with larger text: a two-line name is never cut.
                    height: math.max(
                      148,
                      64 + MediaQuery.textScalerOf(context).scale(70),
                    ),
                    // The room's cards arrive as a wave.
                    child: StaggeredEntrance(
                      index: i,
                      child: _AccessoryCard(
                        group: g,
                        selected:
                            g.key == selected ||
                            g.members.any((m) => m.id == selected),
                        roomName: room?.name,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        if (media != null) ...[
          const SizedBox(height: 16),
          SizedBox(height: 230, child: KioskMediaPanel(playerId: media.id)),
        ],
        if (cameras.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(l10n.camerasTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: 10),
          for (final c in cameras) ...[
            _CameraCard(camera: c),
            const SizedBox(height: 12),
          ],
        ],
      ],
    );
  }
}

/// A device in the room. One tap does the obvious thing: switches it on or
/// off (a sensor or anything without a switch shows its details instead);
/// the round info button shows its details on the right. Nothing hides
/// behind a long press. A switch shows progress on the icon while it runs,
/// and says what it did with an Undo, so a tap on the wrong card in passing
/// is harmless.
class _AccessoryCard extends ConsumerStatefulWidget {
  const _AccessoryCard({
    required this.group,
    required this.selected,
    this.roomName,
  });

  /// One entity, or all of one physical device (shown by its main entity).
  final DeviceBundle group;
  final bool selected;

  /// Left out of the name ("Living room – lamp" → "Lamp").
  final String? roomName;

  @override
  ConsumerState<_AccessoryCard> createState() => _AccessoryCardState();
}

class _AccessoryCardState extends ConsumerState<_AccessoryCard> {
  bool _busy = false;

  Future<void> _toggle(SmartHomeDevice d) async {
    if (_busy) return;
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final service = ref.read(deviceCommandServiceProvider);
    final wasOn = d.state.isOn == true;
    final name = DevicePresentation.shortName(
      widget.group.name,
      widget.roomName,
    );
    setState(() => _busy = true);
    try {
      final done = await runDeviceCommand(
        context,
        ref,
        d,
        wasOn ? const TurnOff() : const TurnOn(),
      );
      if (!done || !mounted) return;
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              wasOn ? l10n.onNowTurnedOff(name) : l10n.kioskTurnedOn(name),
            ),
            // A safety net, not a question: it goes away by itself.
            persist: false,
            duration: const Duration(seconds: 10),
            action: SnackBarAction(
              key: const Key('kioskCardUndo'),
              label: l10n.undo,
              onPressed: () {
                final back = wasOn ? const TurnOn() : const TurnOff();
                // The card may be gone by now (another room): then
                // straight through the service.
                if (mounted) {
                  final now = ref.read(deviceProvider(d.id)) ?? d;
                  runDeviceCommand(context, ref, now, back);
                } else {
                  service?.execute(d, back).ignore();
                }
              },
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    final selected = widget.selected;
    final roomName = widget.roomName;
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final d = group.primary;
    final tone = DevicePresentation.tone(d);
    final on = tone == DeviceTone.active;
    final accent = DevicePresentation.swatch(context.deviceAccents, d);
    final iconBg = !d.available
        ? scheme.surfaceContainerHighest
        : on
        ? accent.icon
        : scheme.surfaceContainerHighest;
    final iconFg = on && d.available ? Colors.white : scheme.onSurfaceVariant;
    final quick = DevicePresentation.hasQuickToggle(d) && d.available;
    final status = !group.available
        ? l10n.stateUnavailable
        : DevicePresentation.status(l10n, d);
    void toggle() => _toggle(d);
    void showDetails() =>
        ref.read(kioskColumnsDeviceProvider.notifier).select(group.key);
    return Material(
      key: ValueKey('kioskColumnsDevice-${group.key}'),
      // As every card on the panel: white on linen, or the night card.
      color: scheme.surfaceContainerLow,
      elevation: selected ? 3 : 0,
      shadowColor: scheme.shadow.withValues(alpha: 0.2),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.tileRadius),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      // Switching on, the device's colour spreads from the icon and
      // settles (the same moment as the phone's tile).
      child: SpreadWash(
        on: on,
        color: accent.container.withValues(
          alpha: theme.brightness == Brightness.dark ? 0.22 : 0.45,
        ),
        origin: const Offset(40, 36),
        animate: kioskMotion(context, ref),
        // How bright the lamp is, how far the blind is down.
        child: DeviceStateLayer(
          device: d,
          swatch: accent,
          ink: scheme.onSurface,
          onPastel: false,
          // Centre of the icon disc (padding 16/12 + half of 48).
          origin: const Offset(40, 36),
          child: InkWell(
            onTap: quick ? toggle : showDetails,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      // Part of the card's tap (no target of its own). One
                      // physical device made of several parts (a sensor with
                      // temperature and humidity) wears a layers badge,
                      // named for long press and TalkBack, not a bare "2".
                      Badge(
                        isLabelVisible: group.isGroup,
                        backgroundColor: scheme.secondaryContainer,
                        textColor: scheme.onSecondaryContainer,
                        offset: const Offset(10, -6),
                        label: Tooltip(
                          message: l10n.kioskDeviceParts(group.members.length),
                          child: Semantics(
                            label: l10n.kioskDeviceParts(group.members.length),
                            excludeSemantics: true,
                            child: Row(
                              key: ValueKey('kioskColumnsParts-${group.key}'),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.layers_outlined, size: 12),
                                const SizedBox(width: 2),
                                Text('${group.members.length}'),
                              ],
                            ),
                          ),
                        ),
                        child: Material(
                          key: ValueKey('kioskColumnsToggle-${d.id}'),
                          color: iconBg,
                          shape: const CircleBorder(),
                          child: SizedBox.square(
                            dimension: 48,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                LiveDeviceIcon(device: d, color: iconFg),
                                if (_busy)
                                  SizedBox.square(
                                    key: const Key('kioskCardBusy'),
                                    dimension: 46,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: on ? Colors.white : scheme.primary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (d.state.raw == 'playing' && d.available)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: EqualizerBars(color: accent.icon),
                        ),
                      if (tone == DeviceTone.warning ||
                          tone == DeviceTone.critical)
                        Icon(
                          Icons.error_outline,
                          color: tone == DeviceTone.critical
                              ? context.statusColors.critical
                              : context.statusColors.warning,
                        ),
                      IconButton(
                        key: ValueKey('kioskColumnsInfo-${group.key}'),
                        tooltip: l10n.kioskDeviceDetails,
                        isSelected: selected,
                        onPressed: showDetails,
                        color: scheme.onSurfaceVariant,
                        selectedIcon: Icon(Icons.info, color: scheme.primary),
                        icon: const Icon(Icons.info_outline),
                      ),
                    ],
                  ),
                  // Name and state at the bottom; a long name gives up its
                  // second line rather than overflow the card.
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Flexible(
                          child: Text(
                            DevicePresentation.shortName(group.name, roomName),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        // Read from across the room: body size, not small.
                        Text(
                          status,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CameraCard extends StatelessWidget {
  const _CameraCard({required this.camera});

  final SmartHomeDevice camera;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: Colors.black,
              child: CameraPicture(cameraId: camera.id, fit: BoxFit.cover),
            ),
            Positioned(
              left: 12,
              top: 12,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(
                    camera.name,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: () =>
                      context.push(AppRoutes.device(camera.id, kiosk: true)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Right: the chosen device, this week's energy
// ---------------------------------------------------------------------------

class _DetailColumn extends ConsumerWidget {
  const _DetailColumn({required this.roomId});

  final String? roomId;

  /// The room's climate device, else a light, else any device.
  static String? _fallback(List<SmartHomeDevice> devices) {
    for (final pick in [
      (SmartHomeDevice d) =>
          d.kind == DeviceKind.climate || d.kind == DeviceKind.thermostat,
      (SmartHomeDevice d) => d.kind.isLight,
      (SmartHomeDevice d) => d.kind != DeviceKind.camera,
    ]) {
      final d = devices.where(pick).firstOrNull;
      if (d != null) return d.id;
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // On the home overview: the home's thermostat.
    final thermostat = ref.watch(kioskThermostatIdProvider);
    final ids = roomId == null
        ? [?thermostat]
        : ref.watch(deviceIdsByRoomProvider)[_areaOf(roomId!)] ??
              const <String>[];
    final devices = [for (final id in ids) ?ref.watch(deviceProvider(id))]
        .where((d) => !d.isAuxiliary && !d.kind.isRoutine)
        .toList();
    final chosen = ref.watch(kioskColumnsDeviceProvider);
    // A whole physical device chosen in the middle.
    if (chosen != null && chosen.startsWith('group:')) {
      final bundle = groupDevices(devices)
          .where((b) => b.key == chosen)
          .firstOrNull;
      if (bundle != null) {
        return ListView(
          key: const Key('kioskColumnsDetail'),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          children: [KioskBundleDetail(bundle: bundle)],
        );
      }
    }
    final id = devices.any((d) => d.id == chosen) ? chosen : _fallback(devices);
    final d = id == null ? null : ref.watch(deviceProvider(id));
    final climate =
        d != null &&
        (d.kind == DeviceKind.climate || d.kind == DeviceKind.thermostat);
    // Home overview: the devices chosen to keep at hand come first; while
    // none are chosen, the thermostat leads and the invitation follows.
    final overview = roomId == null;
    final quickFirst =
        overview && ref.watch(kioskQuickControlsProvider).isNotEmpty;

    return ListView(
      key: const Key('kioskColumnsDetail'),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      children: [
        if (quickFirst) ...[
          const KioskQuickControls(),
          const SizedBox(height: 24),
        ],
        if (d != null) ...[
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: context.deviceAccents
                    .of(DevicePresentation.accent(d))
                    .icon,
                child: Icon(DevicePresentation.icon(d), color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.name,
                      key: const Key('kioskColumnsDetailName'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      DevicePresentation.status(l10n, d),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: l10n.kioskOpenDevice,
                onPressed: () =>
                    context.push(AppRoutes.device(d.id, kiosk: true)),
                icon: const Icon(Icons.open_in_full),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (climate)
            SizedBox(height: 440, child: KioskThermostatPanel(deviceId: d.id))
          else
            for (final w in deviceControlsFor(d)) CardChips(child: w),
          // A sensor's last day (or week) as a chart.
          if (d.kind.isSensor || d.state.numericValue != null) ...[
            const SizedBox(height: 16),
            DeviceHistorySection(
              key: ValueKey('kioskColumnsHistory-${d.id}'),
              device: d,
            ),
          ],
          const SizedBox(height: 20),
        ],
        if (overview && !quickFirst) ...[
          const KioskQuickControls(),
          const SizedBox(height: 24),
        ],
        // The week's energy belongs to the home, not to one device.
        if (overview) const _WeekEnergyCard(),
      ],
    );
  }
}

class _WeekEnergyCard extends ConsumerWidget {
  const _WeekEnergyCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final report = ref.watch(_weekEnergyProvider).value;
    if (report == null || report.buckets.isEmpty) {
      return const SizedBox.shrink();
    }
    final values = [for (final b in report.buckets) b.consumption ?? 0];
    final top = values.fold<double>(0, math.max);
    final today = DateUtils.dateOnly(DateTime.now());
    return Card(
      key: const Key('kioskColumnsWeek'),
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.energyWeek,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 110,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (i, b) in report.buckets.indexed)
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: FractionallySizedBox(
                                heightFactor: top <= 0
                                    ? 0.02
                                    : math.max(0.02, values[i] / top),
                                child: Container(
                                  width: 10,
                                  decoration: BoxDecoration(
                                    color: DateUtils.isSameDay(b.start, today)
                                        ? scheme.primary
                                        : scheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            DateFormat.E(l10n.localeName)
                                .format(b.start)
                                .substring(0, 1)
                                .toUpperCase(),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: DateUtils.isSameDay(b.start, today)
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (report.consumption != null)
              CountUpText(
                value: report.consumption!,
                format: (v) => formatKwh(l10n.localeName, v),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
