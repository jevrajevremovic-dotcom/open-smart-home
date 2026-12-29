import '../../devices/domain/device_kind.dart';
import '../../devices/domain/smart_home_device.dart';

/// One thing to put in a room: a device of Home Assistant's registry with
/// all its parts, or an entity that has no device.
class GuideItem {
  const GuideItem(this.parts);

  final List<SmartHomeDevice> parts;

  /// The part that stands for the whole: a light first (it can blink),
  /// else the first one.
  SmartHomeDevice get main =>
      parts.where((d) => d.kind.isLight).firstOrNull ?? parts.first;

  String get key => main.deviceId ?? main.id;

  /// The parts' states in one line: whoever waves at a sensor or opens a
  /// door sees which one's line changed. Measurements are left out, they
  /// change by themselves.
  String get reading => [
    for (final d in parts)
      if (d.available && d.state.numericValue == null) '${d.id}=${d.state.raw}',
  ].join(';');
}

/// Whether [d] stands somewhere: a price, the alarm or a helper value
/// without a device of its own belongs to the whole home.
bool belongsInRoom(SmartHomeDevice d) =>
    d.deviceId != null ||
    !(d.kind.isSensor ||
        d.kind == DeviceKind.alarm ||
        d.kind == DeviceKind.select ||
        d.kind == DeviceKind.number);

/// [devices] as things to put in a room, by name.
List<GuideItem> guideItems(Iterable<SmartHomeDevice> devices) {
  final byDevice = <String, List<SmartHomeDevice>>{};
  for (final d in devices) {
    byDevice.putIfAbsent(d.deviceId ?? d.id, () => []).add(d);
  }
  return [for (final parts in byDevice.values) GuideItem(parts)]..sort(
    (a, b) => a.main.name.toLowerCase().compareTo(b.main.name.toLowerCase()),
  );
}

String _plain(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[čć]'), 'c')
    .replaceAll('š', 's')
    .replaceAll('ž', 'z')
    .replaceAll('đ', 'dj')
    .replaceAll(RegExp('[^a-z0-9]+'), ' ')
    .trim();

/// The room [name] speaks of: "Lampa dnevna soba" → Dnevna soba. The
/// longest room name wins ("Malo kupatilo" over "Kupatilo").
Room? suggestedRoom(String name, Iterable<Room> rooms) {
  final words = ' ${_plain(name)} ';
  Room? best;
  for (final r in rooms) {
    final room = _plain(r.name);
    if (room.isEmpty || !words.contains(' $room ')) continue;
    if (best == null || r.name.length > best.name.length) best = r;
  }
  return best;
}

final _codes = [
  RegExp('0x[0-9a-f]{6,}', caseSensitive: false),
  RegExp('([0-9a-f]{2}[:-]){3}', caseSensitive: false),
  // A maker's model: TS0601, _TZ3000_abcd1234.
  RegExp(r'(^|[\s_])_?T[SZ]\w?\d{3,}', caseSensitive: false),
  // One word glued together: lumi_weather_2.
  RegExp(r'^[^\s_]+_\S*$'),
];

/// Whether [d] is still called by its code or model, which says nothing to
/// the household.
bool hasTechnicalName(SmartHomeDevice d) {
  final name = d.name.trim();
  final model = d.model?.trim().toLowerCase();
  return _codes.any((c) => c.hasMatch(name)) ||
      (model != null &&
          model.isNotEmpty &&
          (name.toLowerCase() == model ||
              name.toLowerCase() ==
                  '${d.manufacturer?.trim().toLowerCase()} $model'));
}
