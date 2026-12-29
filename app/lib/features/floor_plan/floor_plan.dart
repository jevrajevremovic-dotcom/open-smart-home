import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/l10n.dart';
import '../../app/router/app_router.dart';
import '../../app/theme/app_theme.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/utils/value_list.dart';
import '../dashboard/application/home_summaries.dart';
import '../devices/application/device_providers.dart';
import '../devices/domain/device_command.dart';
import '../devices/domain/device_kind.dart';
import '../devices/domain/smart_home_device.dart';
import '../devices/presentation/all_lights.dart';
import '../devices/presentation/device_actions.dart';
import '../devices/presentation/device_presentation.dart';
import '../devices/presentation/device_sheet.dart';
import '../kiosk/application/kiosk_controller.dart';
import '../kiosk/presentation/glass.dart' show kioskPhotoStoreProvider;
import '../kiosk/presentation/pin_dialog.dart';
import '../restricted/application/restricted_mode.dart';
import '../rooms/presentation/room_photo.dart' show roomPhotoPickerProvider;
import 'home_map.dart';

/// A picture behind the map and its proportions (width / height).
typedef PlanPhoto = ({String path, double aspect});

/// The map of the home: rooms drawn from Home Assistant's areas, devices
/// placed on them and, if the household has one, a drawing or photo of the
/// plan behind. Kept on this device.
@immutable
class FloorPlan {
  const FloorPlan({
    this.photo,
    this.aspect = 1.5,
    this.floorPhotos = const {},
    this.rooms = const {},
    this.pins = const {},
    this.byTemperature = false,
  });

  factory FloorPlan.fromJson(Map<String, Object?>? json) => FloorPlan(
    photo: json?['photo'] as String?,
    aspect: (json?['aspect'] as num?)?.toDouble() ?? 1.5,
    floorPhotos: {
      if (json?['floorPhotos'] case final Map<Object?, Object?> m)
        for (final e in m.entries)
          if (e.value case [final String path, final num aspect])
            '${e.key}': (path: path, aspect: aspect.toDouble()),
    },
    rooms: {
      if (json?['rooms'] case final Map<Object?, Object?> m)
        for (final e in m.entries)
          if (e.value case [final num x, final num y, final num w, final num h])
            '${e.key}': Rect.fromLTWH(
              x.toDouble(),
              y.toDouble(),
              w.toDouble(),
              h.toDouble(),
            ),
    },
    pins: {
      if (json?['pins'] case final Map<Object?, Object?> m)
        for (final e in m.entries)
          if (e.value case [final num x, final num y])
            '${e.key}': Offset(x.toDouble(), y.toDouble()),
    },
    byTemperature: json?['byTemperature'] == true,
  );

  /// Where the photo store keeps the image (on this device): the whole
  /// home's, or the lowest floor's once there are rooms on the map.
  final String? photo;

  /// Width / height of the image.
  final double aspect;

  /// Pictures of the other floors, by the floor's name.
  final Map<String, PlanPhoto> floorPhotos;

  /// Room id → its place, 0…1 of the map's width and height.
  final Map<String, Rect> rooms;

  /// Device id → position, 0…1 of the map's width and height.
  final Map<String, Offset> pins;

  /// Rooms coloured by their temperature instead of their lights.
  final bool byTemperature;

  bool get isEmpty => photo == null && floorPhotos.isEmpty && rooms.isEmpty;

  FloorPlan copyWith({
    String? photo,
    double? aspect,
    Map<String, PlanPhoto>? floorPhotos,
    Map<String, Rect>? rooms,
    Map<String, Offset>? pins,
    bool? byTemperature,
  }) => FloorPlan(
    photo: photo ?? this.photo,
    aspect: aspect ?? this.aspect,
    floorPhotos: floorPhotos ?? this.floorPhotos,
    rooms: rooms ?? this.rooms,
    pins: pins ?? this.pins,
    byTemperature: byTemperature ?? this.byTemperature,
  );

  Map<String, Object?> toJson() => {
    'photo': photo,
    'aspect': aspect,
    if (floorPhotos.isNotEmpty)
      'floorPhotos': {
        for (final e in floorPhotos.entries)
          e.key: [e.value.path, e.value.aspect],
      },
    if (rooms.isNotEmpty)
      'rooms': {
        for (final e in rooms.entries)
          e.key: [e.value.left, e.value.top, e.value.width, e.value.height],
      },
    'pins': {
      for (final e in pins.entries) e.key: [e.value.dx, e.value.dy],
    },
    if (byTemperature) 'byTemperature': true,
  };
}

class FloorPlanController extends Notifier<FloorPlan> {
  static const _key = 'floorPlan';

  @override
  FloorPlan build() =>
      FloorPlan.fromJson(ref.watch(appPreferencesProvider).readJson(_key));

  Future<void> _save(FloorPlan p) async {
    state = p;
    await ref.read(appPreferencesProvider).writeJson(_key, p.toJson());
  }

  /// A new picture (its proportions are read from it); rooms and pins stay.
  /// [floor] is `null` for the home's only or lowest floor.
  Future<void> setPhoto(Uint8List bytes, {String? floor}) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final aspect = frame.image.width / frame.image.height;
    frame.image.dispose();
    final store = ref.read(kioskPhotoStoreProvider);
    final path = await store.save(bytes);
    final String? old;
    if (floor == null) {
      old = state.photo;
      await _save(state.copyWith(photo: path, aspect: aspect));
    } else {
      old = state.floorPhotos[floor]?.path;
      await _save(
        state.copyWith(
          floorPhotos: {
            ...state.floorPhotos,
            floor: (path: path, aspect: aspect),
          },
        ),
      );
    }
    if (old != null) await store.delete(old);
  }

  /// Every room of the home on the map, floor by floor.
  Future<void> addAllRooms() {
    final rooms = ref.read(roomsProvider);
    return _save(
      state.copyWith(
        rooms: {
          for (final floor in ref.read(mapFloorsProvider))
            ...arrangeRooms([
              for (final r in rooms)
                if (r.floorName == floor) r,
            ]),
        },
      ),
    );
  }

  /// Puts [roomId] at [at]; the devices on it move along.
  Future<void> placeRoom(String roomId, Rect at) {
    final to = snapToMap(at);
    return _save(
      state.copyWith(
        rooms: {...state.rooms, roomId: to},
        pins: movedPins(roomId, to),
      ),
    );
  }

  /// The pins as they are with [roomId] at [to].
  Map<String, Offset> movedPins(String roomId, Rect to) {
    final from = state.rooms[roomId];
    if (from == null || from.topLeft == to.topLeft) return state.pins;
    final by = to.topLeft - from.topLeft;
    final devices = ref.read(homeSnapshotProvider).devices;
    return {
      for (final e in state.pins.entries)
        e.key: devices[e.key]?.roomId == roomId && from.contains(e.value)
            ? _inside(e.value + by)
            : e.value,
    };
  }

  Future<void> removeRoom(String roomId) =>
      _save(state.copyWith(rooms: {...state.rooms}..remove(roomId)));

  Future<void> setByTemperature(bool on) =>
      _save(state.copyWith(byTemperature: on));

  static Offset _inside(Offset at) =>
      Offset(at.dx.clamp(0, 1), at.dy.clamp(0, 1));

  Future<void> place(String deviceId, Offset at) =>
      _save(state.copyWith(pins: {...state.pins, deviceId: _inside(at)}));

  Future<void> remove(String deviceId) =>
      _save(state.copyWith(pins: {...state.pins}..remove(deviceId)));
}

final floorPlanProvider = NotifierProvider<FloorPlanController, FloorPlan>(
  FloorPlanController.new,
);

/// The floor being looked at; `null` until one is chosen.
class MapFloorController extends Notifier<String?> {
  @override
  String? build() => null;

  void show(String? floor) => state = floor;
}

final _chosenFloorProvider = NotifierProvider<MapFloorController, String?>(
  MapFloorController.new,
);

/// What the map shows now. Without rooms on it the map is one picture of
/// the whole home, whatever floors Home Assistant knows.
final mapViewProvider =
    Provider<({List<String?> floors, String? floor, bool lowest})>((ref) {
      final hasRooms = ref.watch(
        floorPlanProvider.select((p) => p.rooms.isNotEmpty),
      );
      final floors = ref.watch(mapFloorsProvider);
      if (!hasRooms || floors.length < 2) {
        return (floors: const [], floor: null, lowest: true);
      }
      final chosen = ref.watch(_chosenFloorProvider);
      final floor = floors.contains(chosen) && chosen != null
          ? chosen
          : chosen == _noFloor
          ? null
          : floors.first;
      return (
        floors: floors.toList(),
        floor: floor,
        lowest: floor == floors.first,
      );
    });

/// Chosen: the rooms without a floor (a floor's name is never empty).
const _noFloor = '';

/// Which floor to look at; nothing with one floor.
class _FloorChips extends ConsumerWidget {
  const _FloorChips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(mapViewProvider);
    if (view.floors.isEmpty) return const SizedBox.shrink();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: 8,
        children: [
          for (final f in view.floors)
            ChoiceChip(
              key: ValueKey('mapFloor-${f ?? ''}'),
              label: Text(f ?? context.l10n.floorOther),
              selected: f == view.floor,
              onSelected: (_) =>
                  ref.read(_chosenFloorProvider.notifier).show(f ?? _noFloor),
            ),
        ],
      ),
    );
  }
}

/// The map of one floor; in [editing] rooms and pins move by dragging.
class FloorPlanView extends ConsumerStatefulWidget {
  const FloorPlanView({
    super.key,
    this.editing = false,
    this.selected,
    this.onSelect,
  });

  final bool editing;

  /// The room being arranged: it has a corner to pull.
  final String? selected;
  final ValueChanged<String>? onSelect;

  @override
  ConsumerState<FloorPlanView> createState() => _FloorPlanViewState();
}

class _FloorPlanViewState extends ConsumerState<FloorPlanView> {
  /// The room under the finger and where it is, before it snaps.
  (String, Rect)? _draft;

  void _drag(String id, Rect from, Offset by, {required bool resize}) {
    final now = _draft?.$1 == id ? _draft!.$2 : from;
    setState(() {
      _draft = (
        id,
        resize
            ? Rect.fromLTWH(
                now.left,
                now.top,
                math.min(now.width + by.dx, 1 - now.left),
                math.min(now.height + by.dy, 1 - now.top),
              )
            : now.shift(by),
      );
    });
  }

  Future<void> _drop() async {
    final draft = _draft;
    if (draft == null) return;
    await ref.read(floorPlanProvider.notifier).placeRoom(draft.$1, draft.$2);
    if (mounted) setState(() => _draft = null);
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(floorPlanProvider);
    final view = ref.watch(mapViewProvider);
    final scheme = Theme.of(context).colorScheme;
    final store = ref.watch(kioskPhotoStoreProvider);
    final photo = view.lowest && plan.photo != null
        ? (path: plan.photo!, aspect: plan.aspect)
        : plan.floorPhotos[view.floor ?? ''];
    final image = photo == null ? null : store.image(photo.path);
    if (image == null && plan.rooms.isEmpty) return const SizedBox.shrink();

    final onFloor = {
      for (final r in ref.watch(roomsProvider))
        if (view.floors.isEmpty || r.floorName == view.floor) r.id: r,
    };
    final draft = _draft == null ? null : (_draft!.$1, snapToMap(_draft!.$2));
    final rooms = [
      for (final e in plan.rooms.entries)
        if (onFloor[e.key] case final room?)
          (room, draft?.$1 == e.key ? draft!.$2 : e.value),
      // The small ones on top, so one inside another can be reached.
    ]..sort((a, b) => _area(b.$2).compareTo(_area(a.$2)));
    final pins = draft == null
        ? plan.pins
        : ref.read(floorPlanProvider.notifier).movedPins(draft.$1, draft.$2);
    // A device is on the floor of its room; one without a room on the lowest.
    final roomOf = ref.watch(
      deviceCatalogProvider.select(
        (c) => ValueList([for (final id in plan.pins.keys) c[id]?.roomId]),
      ),
    );
    final floorPins = [
      for (final (i, e) in pins.entries.indexed)
        if (view.floors.isEmpty ||
            onFloor.containsKey(roomOf[i]) ||
            (roomOf[i] == null && view.lowest))
          e,
    ];

    return AspectRatio(
      aspectRatio: image == null ? mapColumns / mapRows : photo!.aspect,
      child: LayoutBuilder(
        builder: (context, c) {
          final size = c.biggest;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: image == null ? scheme.surfaceContainerLow : null,
                    borderRadius: BorderRadius.circular(16),
                    image: image == null
                        ? null
                        : DecorationImage(image: image, fit: BoxFit.fill),
                  ),
                ),
              ),
              for (final (room, at) in rooms)
                Positioned(
                  key: ValueKey('mapRoom-${room.id}'),
                  left: at.left * size.width,
                  top: at.top * size.height,
                  width: at.width * size.width,
                  height: at.height * size.height,
                  child: Padding(
                    // The wall between two rooms.
                    padding: const EdgeInsets.all(2),
                    child: !widget.editing
                        ? _MapRoom(room: room, overPhoto: image != null)
                        : GestureDetector(
                            onTap: () => widget.onSelect?.call(room.id),
                            onPanStart: (_) => widget.onSelect?.call(room.id),
                            onPanUpdate: (u) => _drag(
                              room.id,
                              plan.rooms[room.id]!,
                              Offset(
                                u.delta.dx / size.width,
                                u.delta.dy / size.height,
                              ),
                              resize: false,
                            ),
                            onPanEnd: (_) => _drop(),
                            child: _MapRoom(
                              room: room,
                              overPhoto: image != null,
                              arranging: true,
                              selected: widget.selected == room.id,
                            ),
                          ),
                  ),
                ),
              for (final e in floorPins)
                _Pin(
                  key: ValueKey('floorPin-${e.key}'),
                  deviceId: e.key,
                  at: e.value,
                  size: size,
                  editing: widget.editing,
                ),
              if (widget.editing)
                for (final (room, at) in rooms)
                  if (room.id == widget.selected)
                    Positioned(
                      left: at.right * size.width - 32,
                      top: at.bottom * size.height - 32,
                      child: Semantics(
                        label: context.l10n.mapResize(room.name),
                        child: GestureDetector(
                          key: const Key('mapResize'),
                          behavior: HitTestBehavior.opaque,
                          onPanUpdate: (u) => _drag(
                            room.id,
                            plan.rooms[room.id]!,
                            Offset(
                              u.delta.dx / size.width,
                              u.delta.dy / size.height,
                            ),
                            resize: true,
                          ),
                          onPanEnd: (_) => _drop(),
                          child: SizedBox.square(
                            dimension: 48,
                            child: Center(
                              child: CircleAvatar(
                                radius: 13,
                                backgroundColor: scheme.primary,
                                child: Icon(
                                  Icons.open_in_full,
                                  size: 14,
                                  color: scheme.onPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
            ],
          );
        },
      ),
    );
  }

  static double _area(Rect r) => r.width * r.height;
}

/// One room: lit in the light's colour, stronger the more lights are on;
/// outlined while somebody moves in it. A tap opens it, a long press
/// switches its lights.
class _MapRoom extends ConsumerWidget {
  const _MapRoom({
    required this.room,
    required this.overPhoto,
    this.arranging = false,
    this.selected = false,
  });

  final Room room;
  final bool overPhoto;
  final bool arranging;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final summary = ref.watch(roomSummaryProvider(room.id));
    final now = ref.watch(mapRoomStateProvider(room.id));
    final byTemperature = ref.watch(
      floorPlanProvider.select((p) => p.byTemperature),
    );
    final temperature = summary.temperature;
    final accents = context.deviceAccents;
    final AccentSwatch? tint;
    var strength = 1.0;
    if (byTemperature) {
      tint = temperature == null
          ? null
          : accents.of(
              temperature < 18
                  ? DeviceAccent.cool
                  : temperature <= 25
                  ? DeviceAccent.power
                  : DeviceAccent.heat,
            );
    } else {
      tint = now.lightsOn > 0 ? accents.of(DeviceAccent.light) : null;
      if (now.lights > 0) strength = 0.55 + 0.45 * now.lightsOn / now.lights;
    }
    final base = scheme.surfaceContainerHighest;
    final fill = tint == null
        ? base
        : Color.lerp(base, tint.container, strength)!;
    final ink = tint?.onContainer ?? scheme.onSurface;
    final motion = accents.of(DeviceAccent.motion).icon;
    final radius = BorderRadius.circular(10);

    final content = LayoutBuilder(
      builder: (context, c) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: math.max(c.maxWidth, 72)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                room.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(color: ink),
              ),
              const SizedBox(height: 2),
              Wrap(
                spacing: 8,
                children: [
                  if (temperature != null)
                    Text(
                      formatNumber(l10n.localeName, temperature, unit: '°'),
                      style: theme.textTheme.bodyMedium?.copyWith(color: ink),
                    ),
                  if (now.lightsOn > 0)
                    _Mark(Icons.lightbulb, ink, '${now.lightsOn}'),
                  if (now.motion) _Mark(Icons.directions_walk, ink),
                  if (summary.alertCount > 0)
                    _Mark(
                      Icons.warning_amber_rounded,
                      tint == null ? context.statusColors.warning : ink,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      label: [
        room.name,
        if (temperature != null)
          formatNumber(l10n.localeName, temperature, unit: '°'),
        if (now.lightsOn > 0) l10n.roomLightsOn(now.lightsOn),
        if (now.motion) l10n.mapMotion,
        if (summary.alertCount > 0) l10n.roomNeedsLook(summary.alertCount),
      ].join(', '),
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 400),
        decoration: BoxDecoration(
          // The drawing behind stays visible in dark rooms.
          color: overPhoto
              ? fill.withValues(alpha: tint == null ? 0.72 : 0.86)
              : fill,
          borderRadius: radius,
          border: Border.all(
            color: selected
                ? scheme.primary
                : now.motion
                ? motion
                : scheme.outlineVariant,
            width: selected || now.motion ? 3 : 1,
          ),
        ),
        child: arranging
            ? Padding(padding: const EdgeInsets.all(8), child: content)
            : Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: radius,
                  onTap: () => context.push(
                    AppRoutes.room(
                      room.id,
                      kiosk: ref.read(kioskActiveProvider),
                    ),
                  ),
                  onLongPress: now.lights == 0
                      ? null
                      : () {
                          unawaited(HapticFeedback.mediumImpact());
                          unawaited(
                            setAllLights(
                              context,
                              ref,
                              on: now.lightsOn == 0,
                              roomId: room.id,
                            ),
                          );
                        },
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: content,
                  ),
                ),
              ),
      ),
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark(this.icon, this.color, [this.text]);

  final IconData icon;
  final Color color;
  final String? text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 18, color: color),
      if (text != null)
        Text(
          text!,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: color),
        ),
    ],
  );
}

class _Pin extends ConsumerStatefulWidget {
  const _Pin({
    super.key,
    required this.deviceId,
    required this.at,
    required this.size,
    required this.editing,
  });

  final String deviceId;
  final Offset at;
  final Size size;
  final bool editing;

  @override
  ConsumerState<_Pin> createState() => _PinState();
}

class _PinState extends ConsumerState<_Pin> {
  static const _diameter = 40.0;

  static const _readings = {
    DeviceKind.temperatureSensor,
    DeviceKind.humiditySensor,
    DeviceKind.pressureSensor,
    DeviceKind.airQualitySensor,
    DeviceKind.illuminanceSensor,
    DeviceKind.powerMeter,
  };

  /// Short enough to read in the marker: 22°, 45%, 320 over W.
  static String? _reading(DeviceState s) {
    final value = s.numericValue;
    if (value == null) return null;
    final unit = s.unit ?? '';
    return switch (unit) {
      '°C' || '°F' => '${value.round()}°',
      '%' => '${value.round()}%',
      '' => '${value.round()}',
      _ => '${value.round()}\n$unit',
    };
  }

  /// While dragging (relative), else where it is saved.
  Offset? _moving;

  void _tap(SmartHomeDevice d) {
    final kiosk = ref.read(kioskActiveProvider);
    // A light or socket switches right here; anything else opens.
    if (DevicePresentation.hasQuickToggle(d) && d.available) {
      unawaited(runDeviceCommand(context, ref, d, const Toggle()));
    } else if (kiosk) {
      unawaited(context.push(AppRoutes.device(d.id, kiosk: true)));
    } else {
      unawaited(showDeviceSheet(context, d.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(deviceProvider(widget.deviceId));
    if (d == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final tone = DevicePresentation.tone(d);
    final accent = context.deviceAccents.of(DevicePresentation.accent(d));
    final on = d.state.isOn == true || tone == DeviceTone.active;
    final ring = switch (tone) {
      _ when !d.available => scheme.error,
      DeviceTone.critical || DeviceTone.warning => scheme.error,
      _ => Colors.white,
    };
    // A sensor says its number; anything else shows its picture.
    final reading = d.available && _readings.contains(d.kind)
        ? _reading(d.state)
        : null;
    final at = _moving ?? widget.at;
    final pin = Container(
      width: _diameter,
      height: _diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? accent.container : scheme.surfaceContainerHigh,
        border: Border.all(color: ring, width: 2.5),
        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 6)],
      ),
      child: reading != null
          ? Padding(
              padding: const EdgeInsets.all(5),
              child: FittedBox(
                child: Text(
                  reading,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: on ? accent.onContainer : scheme.onSurface,
                  ),
                ),
              ),
            )
          : Icon(
              d.available ? DevicePresentation.icon(d) : Icons.cloud_off,
              size: 20,
              color: !d.available
                  ? scheme.error
                  : on
                  ? accent.onContainer
                  : scheme.onSurface,
            ),
    );
    return Positioned(
      left: at.dx * widget.size.width - _diameter / 2,
      top: at.dy * widget.size.height - _diameter / 2,
      child: Tooltip(
        message: '${d.name}: ${DevicePresentation.status(context.l10n, d)}',
        child: widget.editing
            ? GestureDetector(
                onPanUpdate: (u) => setState(() {
                  final p =
                      (_moving ?? widget.at) +
                      Offset(
                        u.delta.dx / widget.size.width,
                        u.delta.dy / widget.size.height,
                      );
                  _moving = Offset(p.dx.clamp(0, 1), p.dy.clamp(0, 1));
                }),
                onPanEnd: (_) async {
                  final to = _moving;
                  if (to != null) {
                    await ref
                        .read(floorPlanProvider.notifier)
                        .place(widget.deviceId, to);
                  }
                  if (mounted) setState(() => _moving = null);
                },
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    pin,
                    Positioned(
                      right: -10,
                      top: -10,
                      child: GestureDetector(
                        key: ValueKey('floorPinRemove-${widget.deviceId}'),
                        onTap: () => ref
                            .read(floorPlanProvider.notifier)
                            .remove(widget.deviceId),
                        child: CircleAvatar(
                          radius: 11,
                          backgroundColor: scheme.error,
                          child: Icon(
                            Icons.close,
                            size: 14,
                            color: scheme.onError,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : InkResponse(
                onTap: () => _tap(d),
                onLongPress: () => context.push(
                  AppRoutes.device(d.id, kiosk: ref.read(kioskActiveProvider)),
                ),
                child: pin,
              ),
      ),
    );
  }
}

/// The plan on its own screen (a page, so a device opened from it comes
/// on top): zoom with two fingers, tap to switch, "Edit" to place devices
/// (on the wall panel only with the PIN).
Future<void> showFloorPlan(BuildContext context) => context.push(
  AppRoutes.floorPlanFor(
    kiosk: ProviderScope.containerOf(context).read(kioskActiveProvider),
  ),
);

class FloorPlanScreen extends ConsumerStatefulWidget {
  const FloorPlanScreen({super.key});

  @override
  ConsumerState<FloorPlanScreen> createState() => _FloorPlanScreenState();
}

class _FloorPlanScreenState extends ConsumerState<FloorPlanScreen> {
  bool _editing = false;
  String? _selected;

  /// On the wall panel only with the PIN.
  Future<bool> _mayEdit() async =>
      !ref.read(kioskActiveProvider) || await confirmKioskPin(context, ref);

  Future<void> _pickPhoto() async {
    final view = ref.read(mapViewProvider);
    final bytes = await ref.read(roomPhotoPickerProvider)();
    if (bytes != null) {
      await ref
          .read(floorPlanProvider.notifier)
          .setPhoto(bytes, floor: view.lowest ? null : view.floor ?? '');
    }
  }

  Future<void> _startEditing() async {
    if (await _mayEdit() && mounted) setState(() => _editing = true);
  }

  Future<void> _fromRooms() async {
    if (!await _mayEdit()) return;
    await ref.read(floorPlanProvider.notifier).addAllRooms();
    if (mounted) setState(() => _editing = true);
  }

  Future<T?> _choose<T>(List<(String, IconData, String, T)> options) =>
      showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (sheet) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          builder: (_, scroll) => ListView(
            controller: scroll,
            children: [
              for (final (key, icon, name, value) in options)
                ListTile(
                  key: ValueKey(key),
                  leading: Icon(icon),
                  title: Text(name),
                  onTap: () => Navigator.of(sheet).pop(value),
                ),
            ],
          ),
        ),
      );

  Future<void> _addDevice() async {
    final plan = ref.read(floorPlanProvider);
    final view = ref.read(mapViewProvider);
    final rooms = {for (final r in ref.read(roomsProvider)) r.id: r};
    final devices = ref.read(homeSnapshotProvider).devices;
    final candidates = [
      for (final d in devices.values)
        if (!d.isAuxiliary &&
            !d.kind.isRoutine &&
            !plan.pins.containsKey(d.id) &&
            // Those of this floor.
            (view.floors.isEmpty ||
                (d.roomId == null
                    ? view.lowest
                    : rooms[d.roomId]?.floorName == view.floor)))
          d,
    ]..sort((a, b) => a.name.compareTo(b.name));
    final id = await _choose<String>([
      for (final d in candidates)
        ('floorAdd-${d.id}', DevicePresentation.icon(d), d.name, d.id),
    ]);
    if (id == null) return;
    final roomId = devices[id]?.roomId;
    final already = plan.pins.keys
        .where((p) => roomId != null && devices[p]?.roomId == roomId)
        .length;
    // In its room, or in the middle; drag it to its place.
    await ref
        .read(floorPlanProvider.notifier)
        .place(id, spotIn(plan.rooms[roomId], already));
  }

  List<Room> _missingRooms() {
    final placed = ref.watch(floorPlanProvider.select((p) => p.rooms));
    final view = ref.watch(mapViewProvider);
    return [
      for (final r in ref.watch(roomsProvider))
        if (!placed.containsKey(r.id) &&
            (view.floors.isEmpty || r.floorName == view.floor))
          r,
    ];
  }

  Future<void> _addRoom(List<Room> missing) async {
    final id = await _choose<String>([
      for (final r in missing)
        ('mapAddRoom-${r.id}', Icons.meeting_room_outlined, r.name, r.id),
    ]);
    if (id == null) return;
    await ref
        .read(floorPlanProvider.notifier)
        .placeRoom(id, const Rect.fromLTWH(0.35, 0.35, 0.3, 0.3));
    if (mounted) setState(() => _selected = id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final hasPlan = ref.watch(hasFloorPlanProvider);
    final restricted = ref.watch(restrictedModeProvider).enabled;
    return Scaffold(
      key: const Key('floorPlanScreen'),
      appBar: AppBar(
        title: Text(l10n.floorPlanTitle),
        actions: [
          if (hasPlan && !_editing && !restricted)
            TextButton.icon(
              key: const Key('floorPlanEdit'),
              onPressed: _startEditing,
              icon: const Icon(Icons.edit_location_alt_outlined),
              label: Text(l10n.floorPlanEdit),
            ),
          if (_editing)
            FilledButton(
              key: const Key('floorPlanDone'),
              onPressed: () => setState(() {
                _editing = false;
                _selected = null;
              }),
              child: Text(l10n.done),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: hasPlan
          ? _map(context)
          : Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.map_outlined, size: 64),
                      const SizedBox(height: 16),
                      Text(
                        ref.watch(roomsProvider).isEmpty
                            ? l10n.noRoomsYet
                            : l10n.floorPlanEmpty,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 16),
                      if (!restricted) ...[
                        if (ref.watch(roomsProvider).isNotEmpty)
                          FilledButton.icon(
                            key: const Key('mapFromRooms'),
                            onPressed: _fromRooms,
                            icon: const Icon(Icons.grid_view_outlined),
                            label: Text(l10n.mapFromRooms),
                          ),
                        if (ref.watch(kioskPhotoStoreProvider).supported)
                          TextButton.icon(
                            key: const Key('floorPlanPick'),
                            onPressed: () async {
                              if (await _mayEdit()) await _pickPhoto();
                            },
                            icon: const Icon(Icons.image_outlined),
                            label: Text(l10n.floorPlanPick),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _map(BuildContext context) {
    final l10n = context.l10n;
    final plan = ref.watch(floorPlanProvider);
    final missing = _missingRooms();
    final selected = plan.rooms.containsKey(_selected) ? _selected : null;
    final view = Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: FloorPlanView(
          editing: _editing,
          selected: selected,
          onSelect: (id) => setState(() => _selected = id),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Gives way on a phone on its side, so that the map keeps room.
        Flexible(
          flex: 0,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.4,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  const _FloorChips(),
                  if (_editing) ...[
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (missing.isNotEmpty)
                          FilledButton.tonalIcon(
                            key: const Key('mapAddRoom'),
                            onPressed: () => _addRoom(missing),
                            icon: const Icon(Icons.meeting_room_outlined),
                            label: Text(l10n.mapAddRoom),
                          ),
                        FilledButton.tonalIcon(
                          key: const Key('floorPlanAdd'),
                          onPressed: _addDevice,
                          icon: const Icon(Icons.add_location_alt_outlined),
                          label: Text(l10n.floorPlanAdd),
                        ),
                        if (ref.watch(kioskPhotoStoreProvider).supported)
                          OutlinedButton.icon(
                            onPressed: _pickPhoto,
                            icon: const Icon(Icons.image_outlined),
                            label: Text(l10n.floorPlanPick),
                          ),
                        if (selected != null)
                          OutlinedButton.icon(
                            key: const Key('mapRemoveRoom'),
                            onPressed: () => ref
                                .read(floorPlanProvider.notifier)
                                .removeRoom(selected),
                            icon: const Icon(Icons.close),
                            label: Text(l10n.mapRemoveRoom),
                          ),
                      ],
                    ),
                    Text(l10n.floorPlanEditHint),
                  ] else if (plan.rooms.isNotEmpty) ...[
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (on, label) in [
                          (false, l10n.groupLights),
                          (true, l10n.mapTemperature),
                        ])
                          ChoiceChip(
                            key: ValueKey('mapBy-${on ? 'temp' : 'lights'}'),
                            label: Text(label),
                            selected: plan.byTemperature == on,
                            onSelected: (_) => ref
                                .read(floorPlanProvider.notifier)
                                .setByTemperature(on),
                          ),
                      ],
                    ),
                    Text(l10n.mapHint),
                  ],
                ],
              ),
            ),
          ),
        ),
        Expanded(
          // No zoom while editing: it would take the drags.
          child: _editing ? view : InteractiveViewer(maxScale: 4, child: view),
        ),
      ],
    );
  }
}

/// On the wall panel's home: the plan, small; a tap on the title opens it.
class FloorPlanCard extends ConsumerWidget {
  const FloorPlanCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Card(
      key: const Key('floorPlanCard'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.floorPlanTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  key: const Key('floorPlanOpen'),
                  tooltip: l10n.floorPlanTitle,
                  onPressed: () => showFloorPlan(context),
                  icon: const Icon(Icons.open_in_full),
                ),
              ],
            ),
            const _FloorChips(),
            const SizedBox(height: 8),
            const FloorPlanView(),
          ],
        ),
      ),
    );
  }
}

/// Whether there is a map to show on this device.
final hasFloorPlanProvider = Provider<bool>((ref) {
  final plan = ref.watch(floorPlanProvider);
  final store = ref.watch(kioskPhotoStoreProvider);
  return plan.rooms.isNotEmpty ||
      (plan.photo != null && store.image(plan.photo!) != null);
});
