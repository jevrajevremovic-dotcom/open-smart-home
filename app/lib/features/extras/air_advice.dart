import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/value_list.dart';
import '../devices/application/device_providers.dart';
import '../devices/domain/device_kind.dart';

/// Stuffy from this much CO₂ (ppm): the usual "time to air the room" line.
const airCo2Limit = 1200;

/// Damp from this relative humidity (%): mould likes it.
const airHumidityLimit = 70;

/// A room that needs fresh air, and why.
typedef AirAdvice = ({String deviceId, String place, bool co2, int value});

/// Rooms to air now, by what their own sensors say (nothing is guessed).
final airAdviceProvider = Provider<ValueList<AirAdvice>>((ref) {
  final devices = ref.watch(homeSnapshotProvider.select((s) => s.devices));
  final rooms = ref.watch(homeSnapshotProvider.select((s) => s.rooms));
  final out = <AirAdvice>[];
  for (final d in devices.values) {
    final v = d.state.numericValue;
    if (v == null || !d.available) continue;
    final co2 =
        d.kind == DeviceKind.airQualitySensor &&
        d.metadata.haDeviceClass == 'carbon_dioxide' &&
        v >= airCo2Limit;
    final damp = d.kind == DeviceKind.humiditySensor && v >= airHumidityLimit;
    if (!co2 && !damp) continue;
    out.add((
      deviceId: d.id,
      place: rooms[d.roomId]?.name ?? d.name,
      co2: co2,
      value: v.round(),
    ));
  }
  out.sort((a, b) => a.place.compareTo(b.place));
  return ValueList(out);
});
