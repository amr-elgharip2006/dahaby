import 'dart:math' as math;

import 'package:flutter/material.dart';

/// "دهبي", the assistant: a friendly 3D robot (Fluent Emoji, MIT licence)
/// that floats gently on a soft gold glow. While it is [thinking] it bobs
/// faster and a gold ring spins round it.
class AssistantMascot extends StatefulWidget {
  const AssistantMascot({super.key, this.size = 40, this.thinking = false});

  final double size;
  final bool thinking;

  @override
  State<AssistantMascot> createState() => _AssistantMascotState();
}

class _AssistantMascotState extends State<AssistantMascot>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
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
    final size = widget.size;
    final robot = Image.asset(
      'assets/assistant/robot.png',
      width: size * 0.74,
      height: size * 0.74,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
    );
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: size,
        child: AnimatedBuilder(
          animation: _clock,
          child: robot,
          builder: (context, child) {
            final t = _clock.value * 2 * math.pi;
            final speed = widget.thinking ? 4 : 1;
            final bob = math.sin(t * speed * 2) * size * 0.035;
            final tilt = math.sin(t * speed) * 0.05;
            return Stack(
              alignment: Alignment.center,
              children: [
                // Soft glow disc.
                Container(
                  width: size,
                  height: size,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [Color(0xFFFFF3D1), Color(0xFFF6D27A)],
                      stops: [0.35, 1],
                    ),
                  ),
                ),
                if (widget.thinking)
                  CustomPaint(
                    size: Size.square(size),
                    painter: _RingPainter(turn: _clock.value * 3),
                  ),
                Transform.translate(
                  offset: Offset(0, bob),
                  child: Transform.rotate(angle: tilt, child: child),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.turn});

  final double turn;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final w = math.max(2.0, size.width * 0.06);
    final ring = rect.deflate(w / 2);
    canvas.drawArc(
      ring,
      turn * 2 * math.pi,
      math.pi * 1.3,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w
        ..shader = SweepGradient(
          transform: GradientRotation(turn * 2 * math.pi),
          colors: const [
            Color(0x00C8961E),
            Color(0xFFC8961E),
            Color(0xFF8B5CF6),
          ],
          stops: const [0, 0.4, 0.65],
        ).createShader(ring),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.turn != turn;
}
