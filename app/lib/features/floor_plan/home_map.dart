import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Offset, Rect;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/value_list.dart';
import '../devices/application/device_providers.dart';
import '../devices/domain/device_kind.dart';
import '../devices/domain/smart_home_device.dart';

/// Rooms on the map sit on a grid of this many cells, so walls line up.
const mapColumns = 24;
const mapRows = 18;

/// The smallest room, in cells: still a finger wide on a phone.
const mapMinCells = 4;

/// [r] (0…1 of the map) on the grid, inside the map and not too small.
Rect snapToMap(Rect r) {
  int cells(double v, int of) => (v * of).round();
  final w = cells(r.width, mapColumns).clamp(mapMinCells, mapColumns);
  final h = cells(r.height, mapRows).clamp(mapMinCells, mapRows);
  final x = cells(r.left, mapColumns).clamp(0, mapColumns - w);
  final y = cells(r.top, mapRows).clamp(0, mapRows - h);
  return Rect.fromLTWH(
    x / mapColumns,
    y / mapRows,
    w / mapColumns,
    h / mapRows,
  );
}

/// A first arrangement of [rooms] in even rows, for the household to drag
/// into place. Rooms that do not fit are left out.
Map<String, Rect> arrangeRooms(List<Room> rooms) {
  const perRow = mapColumns ~/ mapMinCells;
  const mostRows = mapRows ~/ mapMinCells;
  final list = rooms.take(perRow * mostRows).toList();
  if (list.isEmpty) return const {};
  final rows = math
      .sqrt(list.length * mapRows / mapColumns)
      .round()
      .clamp((list.length / perRow).ceil(), mostRows);
  final out = <String, Rect>{};
  var next = 0;
  for (var row = 0; row < rows; row++) {
    final count = (list.length - next) ~/ (rows - row);
    final top = mapRows * row ~/ rows;
    final bottom = mapRows * (row + 1) ~/ rows;
    for (var i = 0; i < count; i++) {
      final left = mapColumns * i ~/ count;
      final right = mapColumns * (i + 1) ~/ count;
      out[list[next++].id] = Rect.fromLTRB(
        left / mapColumns,
        top / mapRows,
        right / mapColumns,
        bottom / mapRows,
      );
    }
  }
  return out;
}

/// Where a device lands when it is put on the map: in its room, each next
/// one a little further.
Offset spotIn(Rect? room, int already) {
  if (room == null) return const Offset(0.5, 0.5);
  const steps = [0.5, 0.25, 0.75];
  return Offset(
    room.left + room.width * steps[already % 3],
    room.top + room.height * (0.7 - 0.2 * (already ~/ 3 % 2)),
  );
}

/// What a room shows on the map, beside its summary.
@immutable
class MapRoomState {
  const MapRoomState({this.lights = 0, this.lightsOn = 0, this.motion = false});

  final int lights;
  final int lightsOn;

  /// Somebody moves or is there, says a sensor.
  final bool motion;

  @override
  bool operator ==(Object other) =>
      other is MapRoomState &&
      other.lights == lights &&
      other.lightsOn == lightsOn &&
      other.motion == motion;

  @override
  int get hashCode => Object.hash(lights, lightsOn, motion);
}

MapRoomState mapRoomState(Iterable<SmartHomeDevice> devices) {
  var lights = 0;
  var on = 0;
  var motion = false;
  for (final d in devices) {
    if (d.kind.isLight) {
      lights++;
      if (d.available && d.state.isOn == true) on++;
    } else if (d.kind == DeviceKind.motionSensor ||
        d.kind == DeviceKind.occupancySensor) {
      motion |= d.available && d.state.isActive == true;
    }
  }
  return MapRoomState(lights: lights, lightsOn: on, motion: motion);
}

final mapRoomStateProvider = Provider.family<MapRoomState, String>((
  ref,
  roomId,
) {
  final ids = ref.watch(
    deviceIdsByRoomProvider.select(
      (m) => m[roomId] ?? ValueList<String>(const []),
    ),
  );
  final devices = ref.watch(homeSnapshotProvider.select((s) => s.devices));
  return mapRoomState([for (final id in ids) ?devices[id]]);
});

/// The home's floors from Home Assistant, lowest first; `null` holds the
/// rooms without one (last), and is alone when no floors are set up.
final mapFloorsProvider = Provider<ValueList<String?>>((ref) {
  final rooms = ref.watch(roomsProvider);
  final levels = <String, int>{
    for (final r in rooms)
      if (r.floorName != null) r.floorName!: r.floorLevel ?? 1 << 20,
  };
  final names = levels.keys.toList()
    ..sort((a, b) {
      final byLevel = levels[a]!.compareTo(levels[b]!);
      return byLevel != 0 ? byLevel : a.compareTo(b);
    });
  return ValueList([
    ...names,
    if (names.isEmpty || rooms.any((r) => r.floorName == null)) null,
  ]);
});
