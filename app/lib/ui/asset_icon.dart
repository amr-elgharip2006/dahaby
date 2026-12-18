import 'package:flutter/material.dart';

import '../data/assets.dart';
import 'theme.dart';

/// Short names for tight places: the ticker and the chart chips.
String shortName(String assetId) => switch (assetId) {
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

/// The symbol drawn on a currency coin and the coin's colour.
(String, Color) _currencyMark(String code) => switch (code) {
  'EGP' => ('ج.م', const Color(0xFFB4232F)),
  'USD' => (r'$', const Color(0xFF1F8A4C)),
  'EUR' => ('€', const Color(0xFF2446B8)),
  'GBP' => ('£', const Color(0xFF6B3FC9)),
  'SAR' => ('ر.س', const Color(0xFF147A43)),
  'AED' => ('د.إ', const Color(0xFFB4232F)),
  'KWD' => ('د.ك', const Color(0xFF0E7C74)),
  'QAR' => ('ر.ق', const Color(0xFF7D1D3F)),
  'OMR' => ('ر.ع', const Color(0xFFC2410C)),
  'BHD' => ('د.ب', const Color(0xFFD12C2C)),
  'JOD' => ('د.أ', const Color(0xFF27303F)),
  'CAD' => (r'C$', const Color(0xFFD62828)),
  'AUD' => (r'A$', const Color(0xFF1D5BD8)),
  'CNY' => ('¥', const Color(0xFFCF2E2E)),
  _ => (code, const Color(0xFF475467)),
};

/// A drawn mark for each asset: a gold bar stamped with the karat, a gold
/// coin for the gold pound, a silver bar with its purity, and a coloured
/// coin with the symbol for each currency.
class AssetIcon extends StatelessWidget {
  const AssetIcon(this.assetId, {super.key, this.size = 42});

  final String assetId;
  final double size;

  @override
  Widget build(BuildContext context) {
    final asset = assetById(assetId);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final Widget mark = switch (asset?.kind) {
      _ when assetId == 'EGP' => const _CurrencyCoin('EGP'),
      AssetKind.gold when assetId == 'goldPound' => const _Coin(),
      AssetKind.gold => _Bar(
        label: assetId.replaceAll(RegExp(r'[^0-9]'), ''),
        colors: const [Color(0xFFFBE7A1), Color(0xFFE8B93F), Color(0xFFB8860B)],
        ink: Brand.ink,
      ),
      AssetKind.silver => _Bar(
        label: assetId.replaceAll(RegExp(r'[^0-9]'), ''),
        colors: const [Color(0xFFF4F6F9), Color(0xFFC9D0DA), Color(0xFF8E99A8)],
        ink: const Color(0xFF283241),
      ),
      AssetKind.currency => _CurrencyCoin(assetId),
      null => const SizedBox(),
    };
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF1A2232) : const Color(0xFFF3F4F7),
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Padding(padding: EdgeInsets.all(size * 0.14), child: mark),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.label, required this.colors, required this.ink});

  final String label;
  final List<Color> colors;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _BarPainter(colors),
      child: Align(
        alignment: const Alignment(0, 0.42),
        child: FittedBox(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              label,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                color: ink,
                fontWeight: FontWeight.w800,
                fontSize: 12,
                height: 1,
                letterSpacing: -0.3,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A bullion bar in perspective: a darker top face over a bright front.
class _BarPainter extends CustomPainter {
  _BarPainter(this.colors);

  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final top = Path()
      ..moveTo(w * 0.22, h * 0.18)
      ..lineTo(w * 0.78, h * 0.18)
      ..lineTo(w * 0.96, h * 0.40)
      ..lineTo(w * 0.04, h * 0.40)
      ..close();
    final front = RRect.fromRectAndRadius(
      Rect.fromLTRB(w * 0.04, h * 0.40, w * 0.96, h * 0.86),
      Radius.circular(w * 0.06),
    );
    final rect = Offset.zero & size;
    canvas.drawPath(
      top,
      Paint()
        ..shader = LinearGradient(
          colors: [colors[0], colors[1]],
        ).createShader(rect),
    );
    canvas.drawRRect(
      front,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors[1], colors[2]],
        ).createShader(rect),
    );
    // A thin shine along the top edge of the front face.
    canvas.drawLine(
      Offset(w * 0.1, h * 0.43),
      Offset(w * 0.9, h * 0.43),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_BarPainter old) => false;
}

class _Coin extends StatelessWidget {
  const _Coin();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFBE7A1), Color(0xFFE2B032), Color(0xFFA87908)],
        ),
      ),
      child: Container(
        margin: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: Brand.ink.withValues(alpha: 0.35),
            width: 1,
          ),
        ),
        alignment: Alignment.center,
        child: const FittedBox(
          child: Padding(
            padding: EdgeInsets.all(3),
            child: Text(
              'ج',
              style: TextStyle(
                color: Brand.ink,
                fontWeight: FontWeight.w800,
                fontSize: 14,
                height: 1.1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CurrencyCoin extends StatelessWidget {
  const _CurrencyCoin(this.code);

  final String code;

  @override
  Widget build(BuildContext context) {
    final (symbol, color) = _currencyMark(code);
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(color, Colors.white, 0.18)!, color],
        ),
      ),
      child: Center(
        child: FittedBox(
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Text(
              symbol,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 14,
                height: 1.1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
