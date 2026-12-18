import 'dart:math' as math;

import 'package:flutter/material.dart';

/// "دهبي", the assistant's face: a glossy gold orb with eyes that blink and
/// look around. While it [thinking], a light ring spins round it and the eyes
/// glance from side to side.
class AssistantAvatar extends StatefulWidget {
  const AssistantAvatar({super.key, this.size = 40, this.thinking = false});

  final double size;
  final bool thinking;

  @override
  State<AssistantAvatar> createState() => _AssistantAvatarState();
}

class _AssistantAvatarState extends State<AssistantAvatar>
    with SingleTickerProviderStateMixin {
  // One slow clock drives the blink, the glance and the ring.
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _clock,
        builder: (context, _) => CustomPaint(
          size: Size.square(widget.size),
          painter: _FacePainter(t: _clock.value, thinking: widget.thinking),
        ),
      ),
    );
  }
}

class _FacePainter extends CustomPainter {
  _FacePainter({required this.t, required this.thinking});

  /// 0..1 over four seconds.
  final double t;
  final bool thinking;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final c = Offset(s / 2, s / 2);
    final r = s / 2;

    // A spinning arc of light while thinking.
    if (thinking) {
      final ring = Rect.fromCircle(center: c, radius: r - s * 0.02);
      canvas.drawArc(
        ring,
        t * math.pi * 8,
        math.pi * 1.1,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.06
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            colors: const [Color(0x00FFF3C4), Color(0xFFFFF3C4)],
            transform: GradientRotation(t * math.pi * 8),
          ).createShader(ring),
      );
    }

    // The orb: deep gold at the rim, bright toward the top light.
    final orbR = thinking ? r * 0.84 : r;
    final orb = Rect.fromCircle(center: c, radius: orbR);
    canvas.drawCircle(
      c,
      orbR,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.45),
          radius: 1.05,
          colors: [Color(0xFFFFF1B8), Color(0xFFF0C64E), Color(0xFFB8860B)],
          stops: [0, 0.45, 1],
        ).createShader(orb),
    );
    // Gloss on the upper left.
    final gloss = Rect.fromCenter(
      center: c.translate(-orbR * 0.28, -orbR * 0.5),
      width: orbR * 0.9,
      height: orbR * 0.42,
    );
    canvas.drawOval(
      gloss,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.75),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(gloss),
    );

    // Eyes: blink once per cycle; glance sideways while thinking.
    final blink = _blink(t);
    final glance = thinking ? math.sin(t * math.pi * 6) * orbR * 0.12 : 0.0;
    final eyeW = orbR * 0.17;
    final eyeH = orbR * 0.34 * blink + orbR * 0.04;
    final eyeY = c.dy + orbR * 0.02;
    final ink = Paint()..color = const Color(0xFF2B1F00);
    for (final dx in [-orbR * 0.3, orbR * 0.3]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(c.dx + dx + glance, eyeY),
            width: eyeW,
            height: eyeH,
          ),
          Radius.circular(eyeW / 2),
        ),
        ink,
      );
    }

    // A small smile.
    final smile = Path()
      ..moveTo(c.dx - orbR * 0.18 + glance * 0.5, c.dy + orbR * 0.36)
      ..quadraticBezierTo(
        c.dx + glance * 0.5,
        c.dy + orbR * 0.5,
        c.dx + orbR * 0.18 + glance * 0.5,
        c.dy + orbR * 0.36,
      );
    canvas.drawPath(
      smile,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = orbR * 0.08
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF2B1F00),
    );

    // A sparkle above, twinkling.
    final tw = 0.75 + 0.25 * math.sin(t * math.pi * 4);
    _sparkle(
      canvas,
      c.translate(orbR * 0.62, -orbR * 0.66),
      orbR * 0.26 * tw,
      Colors.white,
    );
  }

  /// 1 = open, dipping to 0 briefly near the end of the cycle.
  static double _blink(double t) {
    const start = 0.90, end = 0.96;
    if (t < start || t > end) return 1;
    final p = (t - start) / (end - start);
    return (1 - math.sin(p * math.pi)).clamp(0.0, 1.0);
  }

  static void _sparkle(Canvas canvas, Offset at, double r, Color color) {
    final p = Path()
      ..moveTo(at.dx, at.dy - r)
      ..quadraticBezierTo(at.dx, at.dy, at.dx + r, at.dy)
      ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy + r)
      ..quadraticBezierTo(at.dx, at.dy, at.dx - r, at.dy)
      ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy - r)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_FacePainter old) =>
      old.t != t || old.thinking != thinking;
}
