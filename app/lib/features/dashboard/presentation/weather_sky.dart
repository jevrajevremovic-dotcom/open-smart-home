import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../devices/application/device_providers.dart';
import '../../kiosk/application/kiosk_now.dart';
import '../../weather/application/weather_providers.dart';
import '../../weather/domain/weather.dart';

/// The colour of the weather outside: warm in sunshine, grey-blue in rain.
/// Transparent when there is no weather to show.
Color skyColor(WeatherCondition? condition, {required bool night}) {
  if (night || condition == WeatherCondition.clearNight) return nightSky;
  return switch (condition) {
    WeatherCondition.clearDay => const Color(0xFFFFB74D),
    WeatherCondition.partlyCloudy => const Color(0xFF9FC3E8),
    WeatherCondition.cloudy || WeatherCondition.fog => const Color(0xFF9AA5B1),
    WeatherCondition.rain ||
    WeatherCondition.heavyRain => const Color(0xFF5B8DB8),
    WeatherCondition.snow ||
    WeatherCondition.sleet ||
    WeatherCondition.hail => const Color(0xFFB8D8F0),
    WeatherCondition.thunderstorm => const Color(0xFF6A5ACD),
    WeatherCondition.windy => const Color(0xFF7FB8B0),
    _ => const Color(0x00000000),
  };
}

const nightSky = Color(0xFF2B3A67);
const _dawn = Color(0xFFF3B6A0);
const _morning = Color(0xFFA9CBEA);
const _evening = Color(0xFFFFA866);
const _dusk = Color(0xFF8A5A8C);

/// The light of the hour: how the room's window would look. [weight] is
/// how much it leads over the weather (0 at midday: the weather alone).
///
/// The clock sets the hour; the sun, when Home Assistant knows it
/// ([sunDown]), says whether it is already dark, so a December 17:00 is
/// dusk and a June 17:00 is still afternoon.
({Color color, double weight}) skyLight(DateTime now, {bool? sunDown}) {
  final h = now.hour + now.minute / 60;
  final down = sunDown ?? (h < 7 || h >= 17);
  // Straight lines between key hours, so the sky drifts minute by minute.
  ({Color color, double weight}) ramp(
    double from,
    double to,
    ({Color color, double weight}) a,
    ({Color color, double weight}) b,
  ) {
    final t = ((h - from) / (to - from)).clamp(0.0, 1.0);
    return (
      color: Color.lerp(a.color, b.color, t)!,
      weight: lerpDouble(a.weight, b.weight, t)!,
    );
  }

  const night = (color: nightSky, weight: 1.0);
  const dawn = (color: _dawn, weight: 0.8);
  const morning = (color: _morning, weight: 0.8);
  const clear = (color: _morning, weight: 0.0);
  const warm = (color: _evening, weight: 0.85);
  const dusk = (color: _dusk, weight: 0.85);

  if (down) {
    if (h < 12) return ramp(4.5, 6.5, night, dawn); // before sunrise
    return h < 19 ? ramp(16, 19, warm, dusk) : ramp(19, 21.5, dusk, night);
  }
  if (h < 12) return ramp(8, 11, morning, clear);
  return ramp(15.5, 18, (color: _evening, weight: 0.0), warm);
}

/// Strongest [alpha] of [tint] over [page] at which [text] keeps [ratio]
/// contrast (WCAG): the sky never costs the muted text its legibility.
double cappedAlpha(
  Color tint,
  double alpha, {
  required Color page,
  required Color text,
  double ratio = 4.5,
}) {
  double contrastAt(double a) {
    final bg = Color.alphaBlend(tint.withValues(alpha: a), page);
    final x = bg.computeLuminance(), y = text.computeLuminance();
    return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
  }

  if (contrastAt(alpha) >= ratio) return alpha;
  var lo = 0.0, hi = alpha;
  for (var i = 0; i < 12; i++) {
    final mid = (lo + hi) / 2;
    if (contrastAt(mid) >= ratio) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return lo;
}

/// A soft gradient fading downwards behind the greeting: the light of the
/// hour (cool morning, clear midday, warm evening, plum dusk, deep night)
/// mixed with the weather, so the panel feels like part of the home. It
/// drifts with the clock and never drops muted text below 4.5:1.
class WeatherSky extends ConsumerWidget {
  const WeatherSky({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final condition = ref.watch(
      homeWeatherProvider.select((w) => w?.now.condition),
    );
    final sun = ref.watch(deviceProvider('sun.sun'))?.state.raw;
    final light = skyLight(
      ref.watch(kioskNowProvider),
      sunDown: switch (sun) {
        'below_horizon' => true,
        'above_horizon' => false,
        _ => null,
      },
    );
    final weather = skyColor(condition, night: false);
    final color = weather.a == 0
        ? light.color.withValues(alpha: light.weight)
        : Color.lerp(weather, light.color, light.weight)!;
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    // Checked on both pages it sits on (the phone's canvas, the panel's
    // cards colour), keeping the stricter.
    double cap(Color page) => cappedAlpha(
      color.withValues(alpha: 1),
      color.a * (dark ? 0.28 : 0.22),
      page: page,
      text: scheme.onSurfaceVariant,
    );
    final alpha = [
      cap(scheme.surface),
      cap(scheme.surfaceContainerLow),
    ].reduce((a, b) => a < b ? a : b);
    return AnimatedContainer(
      key: const Key('weatherSky'),
      // Slow: the sky changes like daylight, and a sunset (the sun's
      // state flipping) or new weather never snaps.
      duration: const Duration(seconds: 20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: alpha),
            color.withValues(alpha: 0),
          ],
        ),
      ),
    );
  }
}
