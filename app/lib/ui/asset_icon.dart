import 'dart:math' as math;

import 'package:country_flags/country_flags.dart';
import 'package:flutter/material.dart';

import '../data/assets.dart';

/// Short names for tight places: the ticker and the chart chips.
String shortName(String assetId, {bool en = false}) => en
    ? switch (assetId) {
        'gold24' => '24K',
        'gold21' => '21K',
        'gold18' => '18K',
        'goldPound' => 'Gold pound',
        'silver999' => 'Silver 999',
        'silver925' => 'Silver 925',
        'EGP' => 'Egyptian pound',
        _ => assetById(assetId)?.nameEn ?? assetId,
      }
    : switch (assetId) {
        'gold24' => 'عيار 24',
        'gold21' => 'عيار 21',
        'gold18' => 'عيار 18',
        'goldPound' => 'الجنيه الدهب',
        'silver999' => 'فضة 999',
        'silver925' => 'فضة 925',
        'USD' => 'الدولار',
        'EUR' => 'اليورو',
        'GBP' => 'الإسترليني',
        'SAR' => 'الريال السعودي',
        'AED' => 'الدرهم',
        'KWD' => 'الدينار الكويتي',
        'EGP' => 'الجنيه المصري',
        _ => assetById(assetId)?.nameAr ?? assetId,
      };

/// The country whose flag stands for each currency, and its symbol.
(String, String) _currencyFlag(String code) => switch (code) {
  'EGP' => ('EG', 'E£'),
  'USD' => ('US', r'$'),
  'EUR' => ('EU', '€'),
  'GBP' => ('GB', '£'),
  'SAR' => ('SA', 'SR'),
  'AED' => ('AE', 'AED'),
  'KWD' => ('KW', 'KD'),
  'QAR' => ('QA', 'QR'),
  'OMR' => ('OM', 'OR'),
  'BHD' => ('BH', 'BD'),
  'JOD' => ('JO', 'JD'),
  'CAD' => ('CA', r'C$'),
  'AUD' => ('AU', r'A$'),
  'CNY' => ('CN', '¥'),
  _ => ('UN', code),
};

/// The picture of each asset: the country's flag for a currency, a stamped
/// bullion bar for gold and silver, and a minted coin for the gold pound.
class AssetIcon extends StatelessWidget {
  const AssetIcon(this.assetId, {super.key, this.size = 42});

  final String assetId;
  final double size;

  @override
  Widget build(BuildContext context) {
    final asset = assetById(assetId);
    if (assetId == 'EGP' || asset?.kind == AssetKind.currency) {
      return SizedBox.square(
        dimension: size,
        child: _Flag(assetId, size: size),
      );
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final Widget mark = switch (asset?.kind) {
      AssetKind.gold when assetId == 'goldPound' => const _Coin(),
      AssetKind.gold => _Bar(
        label: assetId.replaceAll(RegExp(r'[^0-9]'), ''),
        colors: const [Color(0xFFFFF1BF), Color(0xFFF0C64E), Color(0xFFB8860B)],
        ink: const Color(0xFF6B4A00),
      ),
      AssetKind.silver => _Bar(
        label: assetId.replaceAll(RegExp(r'[^0-9]'), ''),
        colors: const [Color(0xFFFFFFFF), Color(0xFFD3D9E2), Color(0xFF8E99A8)],
        ink: const Color(0xFF3A4556),
      ),
      _ => const SizedBox(),
    };
    final tint = assetId.startsWith('silver')
        ? (dark ? const Color(0xFF1E2633) : const Color(0xFFEEF1F5))
        : (dark ? const Color(0xFF2A2313) : const Color(0xFFFFF5DB));
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tint,
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Padding(padding: EdgeInsets.all(size * 0.12), child: mark),
      ),
    );
  }
}

/// A round flag with the currency's symbol on a small tag.
class _Flag extends StatelessWidget {
  const _Flag(this.code, {super.key, required this.size});

  final String code;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (country, symbol) = _currencyFlag(code);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          padding: EdgeInsets.all(size * 0.04),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: dark ? const Color(0xFF2A3344) : Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.4 : 0.12),
                blurRadius: size * 0.12,
                offset: Offset(0, size * 0.04),
              ),
            ],
          ),
          child: CountryFlag.fromCountryCode(
            country,
            theme: ImageTheme(
              width: size * 0.92,
              height: size * 0.92,
              shape: const Circle(),
            ),
          ),
        ),
        if (size >= 30)
          PositionedDirectional(
            bottom: -size * 0.04,
            end: -size * 0.08,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: size * 0.07,
                vertical: size * 0.01,
              ),
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF0F1520) : const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(size),
                border: Border.all(
                  color: dark ? const Color(0xFF2A3344) : Colors.white,
                  width: 1.2,
                ),
              ),
              child: Text(
                symbol,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: (size * 0.22).clamp(8.0, 13.0),
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    super.key,
    required this.label,
    required this.colors,
    required this.ink,
  });

  final String label;
  final List<Color> colors;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _BarPainter(colors),
      child: Align(
        alignment: const Alignment(0, 0.38),
        child: FractionallySizedBox(
          widthFactor: 0.5,
          heightFactor: 0.3,
          child: FittedBox(
            child: Text(
              label,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                color: ink,
                fontWeight: FontWeight.w900,
                fontSize: 14,
                height: 1,
                letterSpacing: -0.4,
                shadows: [
                  Shadow(
                    color: Colors.white.withValues(alpha: 0.6),
                    offset: const Offset(0, 0.8),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A cast bullion bar: a bright top face, a sloped front with a stamped
/// panel, darker sides, and a soft shadow under it.
class _BarPainter extends CustomPainter {
  _BarPainter(this.colors);

  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;

    // Shadow on the table.
    canvas.drawOval(
      Rect.fromLTRB(w * 0.06, h * 0.80, w * 0.94, h * 0.96),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );

    // Front face: wider at the bottom.
    final front = Path()
      ..moveTo(w * 0.16, h * 0.30)
      ..lineTo(w * 0.84, h * 0.30)
      ..lineTo(w * 0.97, h * 0.82)
      ..quadraticBezierTo(w * 0.97, h * 0.86, w * 0.92, h * 0.86)
      ..lineTo(w * 0.08, h * 0.86)
      ..quadraticBezierTo(w * 0.03, h * 0.86, w * 0.03, h * 0.82)
      ..close();
    canvas.drawPath(
      front,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors[1], colors[2]],
        ).createShader(rect),
    );

    // Top face.
    final top = Path()
      ..moveTo(w * 0.24, h * 0.14)
      ..lineTo(w * 0.76, h * 0.14)
      ..lineTo(w * 0.84, h * 0.30)
      ..lineTo(w * 0.16, h * 0.30)
      ..close();
    canvas.drawPath(
      top,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [colors[0], colors[1], colors[0]],
        ).createShader(rect),
    );

    // Darker side bevels.
    final side = Paint()..color = colors[2].withValues(alpha: 0.55);
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.16, h * 0.30)
        ..lineTo(w * 0.22, h * 0.34)
        ..lineTo(w * 0.1, h * 0.82)
        ..lineTo(w * 0.03, h * 0.82)
        ..close(),
      side,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.84, h * 0.30)
        ..lineTo(w * 0.78, h * 0.34)
        ..lineTo(w * 0.9, h * 0.82)
        ..lineTo(w * 0.97, h * 0.82)
        ..close(),
      side,
    );

    // Stamped panel.
    final panel = RRect.fromRectAndRadius(
      Rect.fromLTRB(w * 0.24, h * 0.40, w * 0.76, h * 0.76),
      Radius.circular(w * 0.05),
    );
    canvas.drawRRect(
      panel,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.025
        ..color = colors[2].withValues(alpha: 0.5),
    );

    // Shine along the top edge.
    canvas.drawLine(
      Offset(w * 0.18, h * 0.305),
      Offset(w * 0.82, h * 0.305),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.85)
        ..strokeWidth = w * 0.02,
    );
  }

  @override
  bool shouldRepaint(_BarPainter old) => false;
}

/// The Egyptian gold pound: a minted coin with a ridged rim.
class _Coin extends StatelessWidget {
  const _Coin({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _CoinPainter(),
      child: const Center(
        child: FractionallySizedBox(
          widthFactor: 0.42,
          heightFactor: 0.42,
          child: FittedBox(
            child: Text(
              'ج',
              style: TextStyle(
                color: Color(0xFF6B4A00),
                fontWeight: FontWeight.w900,
                fontSize: 16,
                height: 1.1,
                shadows: [
                  Shadow(color: Color(0x99FFFFFF), offset: Offset(0, 0.8)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CoinPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFF1BF), Color(0xFFE9B93A), Color(0xFFA87908)],
        ).createShader(rect),
    );
    // Ridges on the rim.
    final ridge = Paint()
      ..color = const Color(0xFF8A6206).withValues(alpha: 0.55)
      ..strokeWidth = r * 0.04;
    for (var i = 0; i < 36; i++) {
      final a = i * 3.14159265 * 2 / 36;
      final dir = Offset(_cos(a), _sin(a));
      canvas.drawLine(c + dir * (r * 0.86), c + dir * (r * 0.98), ridge);
    }
    // Inner face.
    final inner = Rect.fromCircle(center: c, radius: r * 0.78);
    canvas.drawCircle(
      c,
      r * 0.78,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.4),
          colors: [Color(0xFFFFF3C8), Color(0xFFF0C64E), Color(0xFFC99416)],
        ).createShader(inner),
    );
    canvas.drawCircle(
      c,
      r * 0.66,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.035
        ..color = const Color(0xFF8A6206).withValues(alpha: 0.45),
    );
  }

  static double _cos(double a) => math.cos(a);
  static double _sin(double a) => math.sin(a);

  @override
  bool shouldRepaint(_CoinPainter old) => false;
}
