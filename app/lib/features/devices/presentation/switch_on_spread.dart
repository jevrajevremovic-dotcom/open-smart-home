import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The app's one authored motion: when a device switches on, its colour
/// spreads out from the icon, the way a lamp fills a room. The same on the
/// phone and on the wall panel; everything else stays calm.
///
/// The spread decelerates (fast out of the switch, settling at the edges).
/// Switching off is a quicker fade: leaving is faster than arriving. With
/// reduced motion ([animate] false) every change is a short crossfade.
const spreadDuration = Duration(milliseconds: 600);
const spreadCurve = Cubic(0.16, 1, 0.3, 1);
const _fadeDuration = Duration(milliseconds: 200);

/// A card's fill that spreads from [origin] when [on] turns true.
///
/// Phone tiles: the pastel of a device that is on fills the whole card, so
/// the spread carries the fill itself.
class SpreadFill extends StatefulWidget {
  const SpreadFill({
    super.key,
    required this.color,
    required this.on,
    required this.origin,
    required this.borderRadius,
    required this.animate,
    required this.child,
  });

  final Color color;
  final bool on;
  final Offset origin;
  final BorderRadius borderRadius;
  final bool animate;
  final Widget child;

  @override
  State<SpreadFill> createState() => _SpreadFillState();
}

class _SpreadFillState extends State<SpreadFill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    value: 1,
  );
  late Color _from = widget.color;
  late Color _to = widget.color;
  bool _spreading = false;

  Color get _shown => _spreading
      ? (_c.value >= 1 ? _to : _from)
      : Color.lerp(_from, _to, _c.value)!;

  @override
  void didUpdateWidget(SpreadFill old) {
    super.didUpdateWidget(old);
    if (widget.color == _to) return;
    // Start from what is on screen now, so an interrupted change does not
    // jump.
    _from = _c.isAnimating && _spreading ? _to : _shown;
    _to = widget.color;
    _spreading = widget.animate && widget.on && !old.on;
    _c.duration = _spreading ? spreadDuration : _fadeDuration;
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, child) {
      final t = _c.value;
      return CustomPaint(
        painter: _spreading && t < 1
            ? _SpreadPainter(
                base: _from,
                color: _to,
                origin: widget.origin,
                progress: spreadCurve.transform(t),
                borderRadius: widget.borderRadius,
              )
            : _FillPainter(
                color: _spreading ? _to : Color.lerp(_from, _to, t)!,
                borderRadius: widget.borderRadius,
              ),
        child: child,
      );
    },
    child: widget.child,
  );
}

/// A wash of [color] that spreads from [origin] when [on] turns true, then
/// settles away: for cards that stay plain while their device is on (the
/// wall panel), so the moment is the same as on the phone.
class SpreadWash extends StatefulWidget {
  const SpreadWash({
    super.key,
    required this.color,
    required this.on,
    required this.origin,
    required this.animate,
    required this.child,
  });

  final Color color;
  final bool on;
  final Offset origin;
  final bool animate;
  final Widget child;

  @override
  State<SpreadWash> createState() => _SpreadWashState();
}

class _SpreadWashState extends State<SpreadWash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didUpdateWidget(SpreadWash old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on && widget.animate) _c.forward(from: 0);
    if (!widget.on && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, child) {
      final t = _c.value;
      if (!_c.isAnimating || t <= 0) return child!;
      // Spreads in the first two thirds, then lets go.
      final spread = spreadCurve.transform((t / 0.66).clamp(0, 1));
      final fade = t < 0.66 ? 1.0 : 1 - (t - 0.66) / 0.34;
      return CustomPaint(
        painter: _SpreadPainter(
          base: Colors.transparent,
          color: widget.color.withValues(alpha: widget.color.a * fade),
          origin: widget.origin,
          progress: spread,
          borderRadius: BorderRadius.zero,
        ),
        child: child,
      );
    },
    child: widget.child,
  );
}

class _FillPainter extends CustomPainter {
  const _FillPainter({required this.color, required this.borderRadius});

  final Color color;
  final BorderRadius borderRadius;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    borderRadius.toRRect(Offset.zero & size),
    Paint()..color = color,
  );

  @override
  bool shouldRepaint(_FillPainter old) =>
      old.color != color || old.borderRadius != borderRadius;
}

class _SpreadPainter extends CustomPainter {
  const _SpreadPainter({
    required this.base,
    required this.color,
    required this.origin,
    required this.progress,
    required this.borderRadius,
  });

  final Color base;
  final Color color;
  final Offset origin;
  final double progress;
  final BorderRadius borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final card = borderRadius.toRRect(Offset.zero & size);
    canvas.save();
    canvas.clipRRect(card);
    if (base.a > 0) canvas.drawRect(Offset.zero & size, Paint()..color = base);
    // Far enough to reach the farthest corner from the icon.
    final reach = [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ].map((c) => (c - origin).distance).reduce(math.max);
    canvas.drawCircle(origin, reach * progress, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SpreadPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.base != base ||
      old.origin != origin;
}
