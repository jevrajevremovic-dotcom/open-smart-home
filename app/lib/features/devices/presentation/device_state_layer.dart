import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../domain/device_kind.dart';
import '../domain/smart_home_device.dart';

/// What a card shows of its device, beyond the words: how bright a lamp
/// is, how far a blind is down. Read from across the room, the card looks
/// like the thing it controls.
///
/// Purely decorative: the status line already says "45 %", so the layer
/// adds nothing to semantics. Changes glide; with reduced motion they jump.
class DeviceStateLayer extends StatelessWidget {
  const DeviceStateLayer({
    super.key,
    required this.device,
    required this.swatch,
    required this.ink,
    required this.origin,
    required this.child,
    this.onPastel = true,
    this.brightness,
  });

  final SmartHomeDevice device;

  /// The device's colours (a coloured light's own hue).
  final AccentSwatch swatch;

  /// Text colour on the card; the blind's slats are drawn in it, faintly.
  final Color ink;

  /// Centre of the icon disc, where a lamp's light comes from.
  final Offset origin;

  /// The card is already filled with [swatch] (phone tiles): the glow is a
  /// lighter pool on it. Otherwise (the panel's plain cards) the swatch
  /// itself glows, faintly, on the card.
  final bool onPastel;

  /// Brightness while it is being dragged, 0–100.
  final double? brightness;

  final Widget child;

  /// 0–1 of light (0 when off, so turning off fades), or null for a
  /// device that is not a light.
  @visibleForTesting
  double? get lightLevel {
    if (!device.available || !device.kind.isLight) return null;
    if (brightness != null) return (brightness! / 100).clamp(0, 1);
    if (device.state.isOn != true) return 0;
    final pct = device.state.brightnessPercent;
    return pct == null ? 1 : (pct / 100).clamp(0, 1);
  }

  /// 0–1 of the blind or curtain that is closed, or null.
  @visibleForTesting
  double? get closedLevel {
    final shade =
        device.kind == DeviceKind.blind || device.kind == DeviceKind.curtain;
    final pos = device.state.position;
    if (!device.available || !shade || pos == null) return null;
    return (1 - pos / 100).clamp(0, 1);
  }

  @override
  Widget build(BuildContext context) {
    final light = lightLevel;
    final closed = closedLevel;
    if (light == null && closed == null) return child;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 450);
    final glow = onPastel
        ? Color.lerp(swatch.container, Colors.white, 0.75)!
        : swatch.container;
    // On a plain dark card the glow stays faint, so light text keeps
    // 4.5:1 at the brightest point (measured on the warm night card).
    final strength = onPastel ? 0.9 : (dark ? 0.16 : 0.5);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: light ?? closed ?? 0),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => CustomPaint(
        painter: light != null
            ? _LampPainter(
                level: t,
                origin: origin,
                color: glow,
                strength: strength,
              )
            : _ShadePainter(
                closed: t,
                ink: ink,
                sideways: device.kind == DeviceKind.curtain,
              ),
        child: child,
      ),
      child: child,
    );
  }
}

/// A pool of light from the icon, larger and stronger as the lamp is
/// brighter. A dim lamp is a small warm spot; full brightness fills the
/// card.
class _LampPainter extends CustomPainter {
  const _LampPainter({
    required this.level,
    required this.origin,
    required this.color,
    required this.strength,
  });

  final double level;
  final Offset origin;
  final Color color;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    if (level <= 0) return;
    final radius = size.longestSide * (0.35 + 0.95 * level);
    final a = strength * (0.35 + 0.65 * level);
    final rect = Rect.fromCircle(center: origin, radius: radius);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: a),
            color.withValues(alpha: a * 0.45),
            color.withValues(alpha: 0),
          ],
          stops: const [0, 0.45, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_LampPainter old) =>
      old.level != level ||
      old.origin != origin ||
      old.color != color ||
      old.strength != strength;
}

/// The part of a blind that is down, drawn from the top with faint slats;
/// a curtain closes from both sides.
class _ShadePainter extends CustomPainter {
  const _ShadePainter({
    required this.closed,
    required this.ink,
    required this.sideways,
  });

  final double closed;
  final Color ink;
  final bool sideways;

  static const _slat = 7.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (closed <= 0.005) return;
    final fill = Paint()..color = ink.withValues(alpha: 0.07);
    final line = Paint()
      ..color = ink.withValues(alpha: 0.09)
      ..strokeWidth = 1;
    if (sideways) {
      final w = size.width * closed / 2;
      for (final r in [
        Rect.fromLTWH(0, 0, w, size.height),
        Rect.fromLTWH(size.width - w, 0, w, size.height),
      ]) {
        canvas.drawRect(r, fill);
        for (var x = r.left + _slat; x < r.right; x += _slat * 1.6) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
        }
      }
      return;
    }
    final h = size.height * closed;
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, h), fill);
    for (var y = _slat; y < h; y += _slat) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    // The blind's bottom rail.
    canvas.drawRect(
      Rect.fromLTWH(0, math.max(0, h - 2), size.width, 2),
      Paint()..color = ink.withValues(alpha: 0.16),
    );
  }

  @override
  bool shouldRepaint(_ShadePainter old) =>
      old.closed != closed || old.ink != ink || old.sideways != sideways;
}
