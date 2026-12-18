import 'package:flutter/material.dart';

import '../data/auth_repository.dart';

enum _Hair { short, curly, long, hijab, beard, bun, spiky, niqabFree }

/// One cartoon character: background, skin, hair and clothes.
class _Look {
  const _Look({
    required this.bg,
    required this.skin,
    required this.hair,
    required this.hairColor,
    required this.shirt,
    this.glasses = false,
  });

  final Color bg;
  final Color skin;
  final _Hair hair;
  final Color hairColor;
  final Color shirt;
  final bool glasses;
}

const _looks = [
  _Look(
    bg: Color(0xFFFFE3A3),
    skin: Color(0xFFF2C29B),
    hair: _Hair.short,
    hairColor: Color(0xFF3B2A20),
    shirt: Color(0xFF2563EB),
  ),
  _Look(
    bg: Color(0xFFFBCFE8),
    skin: Color(0xFFE8B48F),
    hair: _Hair.hijab,
    hairColor: Color(0xFF7C3AED),
    shirt: Color(0xFF7C3AED),
  ),
  _Look(
    bg: Color(0xFFBBF7D0),
    skin: Color(0xFFC68B5E),
    hair: _Hair.curly,
    hairColor: Color(0xFF1F1611),
    shirt: Color(0xFFF59E0B),
  ),
  _Look(
    bg: Color(0xFFBFDBFE),
    skin: Color(0xFFF5CFAE),
    hair: _Hair.beard,
    hairColor: Color(0xFF4A3426),
    shirt: Color(0xFF0F766E),
    glasses: true,
  ),
  _Look(
    bg: Color(0xFFFDE68A),
    skin: Color(0xFFDDA67B),
    hair: _Hair.long,
    hairColor: Color(0xFF6B3E26),
    shirt: Color(0xFFDB2777),
  ),
  _Look(
    bg: Color(0xFFC7D2FE),
    skin: Color(0xFFB97A50),
    hair: _Hair.spiky,
    hairColor: Color(0xFF111111),
    shirt: Color(0xFFDC2626),
  ),
  _Look(
    bg: Color(0xFFFED7AA),
    skin: Color(0xFFF2C29B),
    hair: _Hair.hijab,
    hairColor: Color(0xFF0F766E),
    shirt: Color(0xFF0F766E),
    glasses: true,
  ),
  _Look(
    bg: Color(0xFFE9D5FF),
    skin: Color(0xFFE8B48F),
    hair: _Hair.bun,
    hairColor: Color(0xFF2B1B14),
    shirt: Color(0xFF16A34A),
  ),
  _Look(
    bg: Color(0xFFA5F3FC),
    skin: Color(0xFF9A6440),
    hair: _Hair.short,
    hairColor: Color(0xFF111111),
    shirt: Color(0xFF9333EA),
    glasses: true,
  ),
  _Look(
    bg: Color(0xFFFECACA),
    skin: Color(0xFFF5CFAE),
    hair: _Hair.niqabFree,
    hairColor: Color(0xFFB45309),
    shirt: Color(0xFF1D4ED8),
  ),
  _Look(
    bg: Color(0xFFD9F99D),
    skin: Color(0xFFC68B5E),
    hair: _Hair.beard,
    hairColor: Color(0xFF1F1611),
    shirt: Color(0xFFEA580C),
  ),
  _Look(
    bg: Color(0xFFFBCFE8),
    skin: Color(0xFFDDA67B),
    hair: _Hair.hijab,
    hairColor: Color(0xFFBE185D),
    shirt: Color(0xFFBE185D),
  ),
];

/// How many cartoons there are to pick from.
const cartoonCount = 12;

/// The cartoon a user gets until they choose: picked from their id, so it
/// stays the same on every device.
int defaultCartoon(String userId) {
  var h = 0;
  for (final c in userId.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return h % cartoonCount;
}

int cartoonOf(User user) {
  final chosen = user.avatar;
  if (chosen != null && chosen.startsWith('c')) {
    final i = int.tryParse(chosen.substring(1));
    if (i != null && i >= 0 && i < cartoonCount) return i;
  }
  return defaultCartoon(user.id);
}

/// The user's picture: their photo if they set one, else their cartoon.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.user,
    this.size = 40,
    this.ring = false,
  });

  final User user;
  final double size;

  /// A gold ring around it, for the account button.
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final photo = user.photo;
    final Widget face = photo != null
        ? ClipOval(
            child: Image.memory(
              photo,
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) =>
                  CartoonAvatar(index: cartoonOf(user), size: size),
            ),
          )
        : CartoonAvatar(index: cartoonOf(user), size: size);
    if (!ring) return face;
    return Container(
      padding: EdgeInsets.all(size * 0.06),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFFF6DC8C), Color(0xFFC99416)],
        ),
      ),
      child: face,
    );
  }
}

/// A drawn cartoon person in a circle.
class CartoonAvatar extends StatelessWidget {
  const CartoonAvatar({super.key, required this.index, this.size = 40});

  final int index;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _CartoonPainter(_looks[index % _looks.length]),
    );
  }
}

class _CartoonPainter extends CustomPainter {
  _CartoonPainter(this.look);

  final _Look look;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    Offset p(double x, double y) => Offset(x * s, y * s);
    final circle = Rect.fromLTWH(0, 0, s, s);
    canvas.save();
    canvas.clipPath(Path()..addOval(circle));

    // Background.
    canvas.drawRect(
      circle,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.4),
          colors: [Color.lerp(look.bg, Colors.white, 0.35)!, look.bg],
        ).createShader(circle),
    );

    final hair = Paint()..color = look.hairColor;
    final skin = Paint()..color = look.skin;
    final shade = Paint()..color = Color.lerp(look.skin, Colors.black, 0.14)!;
    final head = p(0.5, 0.44);
    final headR = s * 0.2;

    // Hair or scarf behind the head.
    switch (look.hair) {
      case _Hair.long:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: p(0.5, 0.52),
              width: s * 0.5,
              height: s * 0.52,
            ),
            Radius.circular(s * 0.2),
          ),
          hair,
        );
      case _Hair.hijab:
        canvas.drawCircle(p(0.5, 0.44), s * 0.275, hair);
        canvas.drawPath(
          Path()
            ..moveTo(s * 0.24, s * 0.5)
            ..quadraticBezierTo(s * 0.2, s * 0.8, s * 0.12, s * 1.0)
            ..lineTo(s * 0.88, s * 1.0)
            ..quadraticBezierTo(s * 0.8, s * 0.8, s * 0.76, s * 0.5)
            ..close(),
          hair,
        );
      case _Hair.niqabFree:
        canvas.drawOval(
          Rect.fromCenter(
            center: p(0.5, 0.5),
            width: s * 0.56,
            height: s * 0.5,
          ),
          hair,
        );
      default:
        break;
    }

    // Shoulders and neck (a hijab already covers them).
    if (look.hair != _Hair.hijab) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: p(0.5, 0.67),
            width: s * 0.13,
            height: s * 0.14,
          ),
          Radius.circular(s * 0.04),
        ),
        shade,
      );
      canvas.drawOval(
        Rect.fromCenter(center: p(0.5, 0.98), width: s * 0.78, height: s * 0.5),
        Paint()..color = look.shirt,
      );
      // Collar.
      canvas.drawPath(
        Path()
          ..moveTo(s * 0.42, s * 0.74)
          ..lineTo(s * 0.5, s * 0.82)
          ..lineTo(s * 0.58, s * 0.74),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.025
          ..color = Colors.white.withValues(alpha: 0.7),
      );
    }

    // Ears and face.
    canvas.drawCircle(p(0.31, 0.46), s * 0.045, skin);
    canvas.drawCircle(p(0.69, 0.46), s * 0.045, skin);
    canvas.drawCircle(head, headR, skin);

    // Hair on top.
    switch (look.hair) {
      case _Hair.short:
        canvas.drawPath(
          Path()
            ..moveTo(s * 0.3, s * 0.44)
            ..quadraticBezierTo(s * 0.28, s * 0.2, s * 0.5, s * 0.21)
            ..quadraticBezierTo(s * 0.73, s * 0.2, s * 0.7, s * 0.44)
            ..quadraticBezierTo(s * 0.66, s * 0.32, s * 0.5, s * 0.33)
            ..quadraticBezierTo(s * 0.36, s * 0.31, s * 0.3, s * 0.44)
            ..close(),
          hair,
        );
      case _Hair.curly:
        for (final (x, y) in [
          (0.33, 0.33),
          (0.42, 0.26),
          (0.52, 0.24),
          (0.61, 0.27),
          (0.68, 0.35),
          (0.38, 0.29),
          (0.57, 0.3),
        ]) {
          canvas.drawCircle(p(x, y), s * 0.075, hair);
        }
      case _Hair.long:
      case _Hair.niqabFree:
        canvas.drawPath(
          Path()
            ..moveTo(s * 0.29, s * 0.5)
            ..quadraticBezierTo(s * 0.27, s * 0.2, s * 0.5, s * 0.21)
            ..quadraticBezierTo(s * 0.74, s * 0.2, s * 0.71, s * 0.5)
            ..quadraticBezierTo(s * 0.62, s * 0.3, s * 0.42, s * 0.33)
            ..quadraticBezierTo(s * 0.34, s * 0.36, s * 0.29, s * 0.5)
            ..close(),
          hair,
        );
      case _Hair.hijab:
        // The scarf frames the face.
        canvas.drawPath(
          Path()
            ..addOval(Rect.fromCircle(center: head, radius: headR * 1.18))
            ..addOval(
              Rect.fromCenter(
                center: p(0.5, 0.47),
                width: s * 0.36,
                height: s * 0.4,
              ),
            )
            ..fillType = PathFillType.evenOdd,
          hair,
        );
        canvas.drawArc(
          Rect.fromCircle(center: head, radius: headR * 1.18),
          3.6,
          2.2,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = s * 0.02
            ..color = Colors.white.withValues(alpha: 0.25),
        );
      case _Hair.beard:
        canvas.drawPath(
          Path()
            ..moveTo(s * 0.31, s * 0.42)
            ..quadraticBezierTo(s * 0.3, s * 0.22, s * 0.5, s * 0.23)
            ..quadraticBezierTo(s * 0.7, s * 0.22, s * 0.69, s * 0.42)
            ..quadraticBezierTo(s * 0.6, s * 0.31, s * 0.5, s * 0.32)
            ..quadraticBezierTo(s * 0.4, s * 0.31, s * 0.31, s * 0.42)
            ..close(),
          hair,
        );
        canvas.drawPath(
          Path()
            ..moveTo(s * 0.31, s * 0.47)
            ..quadraticBezierTo(s * 0.33, s * 0.66, s * 0.5, s * 0.67)
            ..quadraticBezierTo(s * 0.67, s * 0.66, s * 0.69, s * 0.47)
            ..quadraticBezierTo(s * 0.6, s * 0.56, s * 0.5, s * 0.55)
            ..quadraticBezierTo(s * 0.4, s * 0.56, s * 0.31, s * 0.47)
            ..close(),
          hair,
        );
      case _Hair.bun:
        canvas.drawCircle(p(0.5, 0.2), s * 0.08, hair);
        canvas.drawPath(
          Path()
            ..moveTo(s * 0.3, s * 0.44)
            ..quadraticBezierTo(s * 0.29, s * 0.24, s * 0.5, s * 0.24)
            ..quadraticBezierTo(s * 0.71, s * 0.24, s * 0.7, s * 0.44)
            ..quadraticBezierTo(s * 0.62, s * 0.33, s * 0.5, s * 0.34)
            ..quadraticBezierTo(s * 0.38, s * 0.33, s * 0.3, s * 0.44)
            ..close(),
          hair,
        );
      case _Hair.spiky:
        final spikes = Path()..moveTo(s * 0.3, s * 0.4);
        for (var i = 0; i < 6; i++) {
          final x = 0.3 + i * 0.08;
          spikes
            ..lineTo(s * (x + 0.04), s * (0.17 + (i.isEven ? 0 : 0.04)))
            ..lineTo(s * (x + 0.08), s * 0.33);
        }
        spikes
          ..lineTo(s * 0.7, s * 0.4)
          ..quadraticBezierTo(s * 0.5, s * 0.3, s * 0.3, s * 0.4)
          ..close();
        canvas.drawPath(spikes, hair);
    }

    // Eyes, cheeks and smile.
    final ink = Paint()..color = const Color(0xFF1F1611);
    canvas.drawOval(
      Rect.fromCenter(
        center: p(0.43, 0.46),
        width: s * 0.038,
        height: s * 0.05,
      ),
      ink,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: p(0.57, 0.46),
        width: s * 0.038,
        height: s * 0.05,
      ),
      ink,
    );
    final blush = Paint()
      ..color = const Color(0xFFFF7A8A).withValues(alpha: 0.35);
    canvas.drawCircle(p(0.38, 0.52), s * 0.03, blush);
    canvas.drawCircle(p(0.62, 0.52), s * 0.03, blush);
    if (look.hair != _Hair.beard) {
      canvas.drawArc(
        Rect.fromCenter(
          center: p(0.5, 0.52),
          width: s * 0.12,
          height: s * 0.08,
        ),
        0.25,
        2.64,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.02
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF7A2E2E),
      );
    } else {
      canvas.drawArc(
        Rect.fromCenter(
          center: p(0.5, 0.555),
          width: s * 0.1,
          height: s * 0.05,
        ),
        0.25,
        2.64,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.018
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: 0.85),
      );
    }

    if (look.glasses) {
      final frame = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.018
        ..color = const Color(0xFF1F1611);
      canvas.drawCircle(p(0.43, 0.46), s * 0.055, frame);
      canvas.drawCircle(p(0.57, 0.46), s * 0.055, frame);
      canvas.drawLine(p(0.485, 0.46), p(0.515, 0.46), frame);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_CartoonPainter old) => old.look != look;
}
