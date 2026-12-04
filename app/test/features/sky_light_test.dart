import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_smart_home/features/dashboard/presentation/weather_sky.dart';

DateTime at(int h, [int m = 0]) => DateTime(2026, 12, 3, h, m);

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
}

void main() {
  test('midday is the weather alone; morning cool, evening warm', () {
    expect(skyLight(at(13), sunDown: false).weight, 0);
    final morning = skyLight(at(8), sunDown: false);
    expect(morning.weight, greaterThan(0.5));
    expect(morning.color.b, greaterThan(morning.color.r), reason: 'cool');
    final evening = skyLight(at(18), sunDown: false);
    expect(evening.color.r, greaterThan(evening.color.b), reason: 'warm');
  });

  test('the sun decides when it is dark: December 17:00 is dusk', () {
    final june = skyLight(at(17), sunDown: false);
    final december = skyLight(at(17), sunDown: true);
    expect(december.color, isNot(june.color));
    expect(skyLight(at(23), sunDown: true).color, nightSky);
    expect(skyLight(at(2), sunDown: true).color, nightSky);
  });

  test('the sky drifts minute by minute, never jumps', () {
    // Within each state of the sun (its own flip at sunset is softened by
    // the sky's slow fade).
    for (final (sunDown, from, to) in [
      (false, 6 * 60, 20 * 60),
      (true, 0, 12 * 60 - 5),
      (true, 12 * 60, 24 * 60 - 5),
    ]) {
      for (var m = from; m < to; m += 5) {
        final a = skyLight(at(0).add(Duration(minutes: m)), sunDown: sunDown);
        final b = skyLight(
          at(0).add(Duration(minutes: m + 5)),
          sunDown: sunDown,
        );
        expect((a.weight - b.weight).abs(), lessThan(0.1), reason: 'minute $m');
      }
    }
  });

  test('the tint is capped so muted text keeps 4.5:1', () {
    const linen = Color(0xFFF5F1EB);
    const muted = Color(0xFF6B6258);
    final alpha = cappedAlpha(nightSky, 0.22, page: linen, text: muted);
    expect(alpha, lessThan(0.22), reason: 'deep blue at 22 % fails');
    final bg = Color.alphaBlend(nightSky.withValues(alpha: alpha), linen);
    expect(contrast(bg, muted), greaterThanOrEqualTo(4.5));
    expect(
      cappedAlpha(const Color(0xFFA9CBEA), 0.22, page: linen, text: muted),
      0.22,
      reason: 'a pale morning needs no cap',
    );
  });
}
