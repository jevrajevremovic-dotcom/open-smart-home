import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/brand.dart';
import '../../../app/localization/l10n.dart';
import '../../../app/router/app_router.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/card_chips.dart';
import '../../../core/widgets/responsive.dart';
import '../../assist/presentation/assist_sheet.dart';
import '../../authentication/application/session_controller.dart';
import '../../calendar/application/calendar_providers.dart';
import '../../calendar/presentation/calendar_browser.dart';
import '../../calendar/presentation/calendar_widgets.dart';
import '../../cameras/application/camera_providers.dart';
import '../../cameras/presentation/camera_view.dart';
import '../../dashboard/application/home_summaries.dart';
import '../../dashboard/presentation/dashboard_screen.dart'
    show
        ConnectionProblemCard,
        CriticalAlertsBanner,
        HomeSentence,
        NowPlayingCard;
import '../../dashboard/presentation/on_now_strip.dart';
import '../../dashboard/presentation/weather_sky.dart';
import '../../devices/application/device_command_service.dart';
import '../../devices/application/device_groups.dart';
import '../../devices/application/device_providers.dart';
import '../../devices/domain/device_command.dart';
import '../../devices/domain/device_kind.dart';
import '../../devices/domain/smart_home_device.dart';
import '../../devices/presentation/all_lights.dart';
import '../../devices/presentation/device_actions.dart';
import '../../devices/presentation/device_detail_screen.dart'
    show deviceControlsFor;
import '../../devices/presentation/device_history.dart';
import '../../devices/presentation/device_presentation.dart';
import '../../devices/presentation/device_state_layer.dart';
import '../../devices/presentation/stale_data_banner.dart';
import '../../devices/presentation/switch_on_spread.dart';
import '../../energy/application/energy_providers.dart';
import '../../energy/data/energy_repository.dart';
import '../../energy/presentation/energy_format.dart';
import '../../extras/celebrations.dart';
import '../../extras/extras_sheet.dart';
import '../../extras/week_wrapped.dart';
import '../../floor_plan/floor_plan.dart';
import '../../household/application/household_providers.dart';
import '../../household/family_messages.dart';
import '../../household/presentation/person_avatar.dart';
import '../../rooms/presentation/room_look.dart';
import '../../rooms/presentation/room_photo.dart';
import '../../scenes/presentation/scene_colors.dart';
import '../../timers/kiosk_timers.dart';
import '../../todo/todo_lists.dart';
import '../../todo/todo_screen.dart' show TodoListsCard;
import '../../weather/presentation/weather_card.dart';
import '../application/kiosk_controller.dart';
import '../application/kiosk_now.dart';
import '../application/kiosk_people.dart';
import '../data/kiosk_settings.dart';
import 'kiosk_alarm.dart';
import 'kiosk_bundle_detail.dart';
import 'kiosk_leaving.dart';
import 'kiosk_media_panel.dart';
import 'kiosk_motion.dart';
import 'kiosk_quick_controls.dart';
import 'pin_dialog.dart';
import 'thermostat_dial.dart';

part 'kiosk_detail.dart';
part 'kiosk_overview.dart';
part 'kiosk_room.dart';
part 'kiosk_sidebar.dart';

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
  return repository.loadReport(prefs, EnergyRange.week, now: clock.now());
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
