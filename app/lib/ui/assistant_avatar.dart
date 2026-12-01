import 'dart:math' as math;

import 'package:flutter/material.dart';

/// "دهبي", the assistant: a glassy orb of slowly turning gold and violet
/// light. While it is [thinking] the light turns faster, the orb breathes and
/// a thin ring spins round it.
class AssistantOrb extends StatefulWidget {
  const AssistantOrb({super.key, this.size = 40, this.thinking = false});

  final double size;
  final bool thinking;

  @override
  State<AssistantOrb> createState() => _AssistantOrbState();
}

class _AssistantOrbState extends State<AssistantOrb>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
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
          painter: _OrbPainter(t: _clock.value, thinking: widget.thinking),
        ),
      ),
    );
  }
}

class _OrbPainter extends CustomPainter {
  _OrbPainter({required this.t, required this.thinking});

  /// 0..1, one turn of the clock.
  final double t;
  final bool thinking;

  static const _gold = Color(0xFFF5C451);
  static const _amber = Color(0xFFE08A1E);
  static const _violet = Color(0xFF8B5CF6);
  static const _cyan = Color(0xFF38BDF8);
  static const _ink = Color(0xFF151A26);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final turn = t * 2 * math.pi * (thinking ? 3 : 1);
    final breathe = thinking ? 1 + 0.035 * math.sin(t * 2 * math.pi * 6) : 1.0;
    final r = size.width / 2 * (thinking ? 0.86 : 0.94) * breathe;

    // Soft glow behind.
    canvas.drawCircle(
      c,
      r * 1.02,
      Paint()
        ..color = _gold.withValues(alpha: 0.35)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.22),
    );

    final orb = Rect.fromCircle(center: c, radius: r);
    canvas.save();
    canvas.clipPath(Path()..addOval(orb));

    // Dark core so the colours glow.
    canvas.drawRect(orb, Paint()..color = _ink);

    // Turning sweep of colour.
    canvas.drawRect(
      orb,
      Paint()
        ..shader = SweepGradient(
          transform: GradientRotation(turn),
          colors: const [_gold, _amber, _violet, _cyan, _gold],
        ).createShader(orb),
    );

    // Three drifting blobs of light give it depth.
    void blob(double phase, double dist, double radius, Color color) {
      final a = turn * (phase > 0 ? 1 : -1) + phase;
      final p = c + Offset(math.cos(a), math.sin(a)) * r * dist;
      canvas.drawCircle(
        p,
        r * radius,
        Paint()
          ..color = color
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.35),
      );
    }

    blob(0.6, 0.45, 0.55, _gold.withValues(alpha: 0.9));
    blob(-2.2, 0.5, 0.5, _violet.withValues(alpha: 0.85));
    blob(3.4, 0.4, 0.35, Colors.white.withValues(alpha: 0.45));

    // Shading: lit from the top left, darker at the bottom right.
    canvas.drawRect(
      orb,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 1.1,
          colors: [
            Colors.white.withValues(alpha: 0.0),
            Colors.black.withValues(alpha: 0.0),
            Colors.black.withValues(alpha: 0.35),
          ],
          stops: const [0, 0.55, 1],
        ).createShader(orb),
    );
    canvas.restore();

    // Glass highlight.
    final hl = Rect.fromCenter(
      center: c + Offset(-r * 0.28, -r * 0.42),
      width: r * 0.95,
      height: r * 0.5,
    );
    canvas.drawOval(
      hl,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.75),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(hl),
    );

    // Thin rim.
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, r * 0.05)
        ..color = Colors.white.withValues(alpha: 0.35),
    );

    // A small four-point sparkle that twinkles.
    final tw = (math.sin(t * 2 * math.pi * 2) + 1) / 2;
    _sparkle(
      canvas,
      c + Offset(r * 0.42, -r * 0.38),
      r * (0.16 + 0.08 * tw),
      Colors.white.withValues(alpha: 0.6 + 0.4 * tw),
    );

    // Spinning ring while thinking.
    if (thinking) {
      final ring = Rect.fromCircle(center: c, radius: size.width / 2 - 1);
      canvas.drawArc(
        ring,
        turn * 2,
        math.pi * 1.2,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = math.max(1.5, size.width * 0.05)
          ..shader = SweepGradient(
            transform: GradientRotation(turn * 2),
            colors: [_gold.withValues(alpha: 0), _gold, _violet],
            stops: const [0, 0.35, 0.6],
          ).createShader(ring),
      );
    }
  }

  void _sparkle(Canvas canvas, Offset p, double s, Color color) {
    final path = Path()
      ..moveTo(p.dx, p.dy - s)
      ..quadraticBezierTo(p.dx, p.dy, p.dx + s, p.dy)
      ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy + s)
      ..quadraticBezierTo(p.dx, p.dy, p.dx - s, p.dy)
      ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy - s)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_OrbPainter old) => old.t != t || old.thinking != thinking;
}
