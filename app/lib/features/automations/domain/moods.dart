import '../../devices/domain/capability.dart';
import '../../devices/domain/device_kind.dart';
import '../../devices/domain/smart_home_device.dart';

/// Ready-made scenes, worked out for the lights and blinds a home has.
/// Only lights, blinds, curtains, TVs and speakers: never sockets (a fridge
/// may hang on one), locks, garage doors or heating.
enum Mood {
  film(wholeHome: false),
  relax(wholeHome: false),
  bright(wholeHome: false),
  night(wholeHome: true),
  away(wholeHome: true);

  const Mood({required this.wholeHome});

  final bool wholeHome;
}

Map<String, Object?> _light(
  SmartHomeDevice d, {
  required int percent,
  required int kelvin,
}) => {
  'state': 'on',
  if (d.supports(Capability.brightness))
    'brightness': (percent * 255 / 100).round(),
  if (d.supports(Capability.colorTemperature))
    'color_temp_kelvin': kelvin.clamp(
      d.limits.minColorTemperatureKelvin ?? kelvin,
      d.limits.maxColorTemperatureKelvin ?? kelvin,
    ),
};

/// The states [mood] sets, in Home Assistant's scene format (entity id →
/// state and attributes). [roomId] is for the moods of one room.
Map<String, Map<String, Object?>> moodEntities(
  Mood mood,
  Iterable<SmartHomeDevice> devices, {
  String? roomId,
}) {
  final out = <String, Map<String, Object?>>{};
  for (final d in devices) {
    if (!d.available || d.isAuxiliary) continue;
    if (!mood.wholeHome && d.roomId != roomId) continue;
    final entry = switch (d.kind) {
      _ when d.kind.isLight => switch (mood) {
        // A lamp that cannot be dimmed would spoil the picture.
        Mood.film when !d.supports(Capability.brightness) => {'state': 'off'},
        Mood.film => _light(d, percent: 10, kelvin: 2200),
        Mood.relax => _light(d, percent: 40, kelvin: 2700),
        Mood.bright => _light(d, percent: 100, kelvin: 4000),
        Mood.night || Mood.away => {'state': 'off'},
      },
      DeviceKind.blind || DeviceKind.curtain => switch (mood) {
        Mood.film ||
        Mood.night when d.supports(Capability.close) => {'state': 'closed'},
        _ => null,
      },
      DeviceKind.television ||
      DeviceKind.mediaPlayer ||
      DeviceKind.speaker => switch (mood) {
        Mood.night ||
        Mood.away when d.supports(Capability.power) => {'state': 'off'},
        _ => null,
      },
      _ => null,
    };
    if (entry != null) out[d.sourceId] = entry;
  }
  return out;
}
