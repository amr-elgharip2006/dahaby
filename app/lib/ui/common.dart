import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import 'theme.dart';

final _money = NumberFormat('#,##0.00', 'en_US');
final _whole = NumberFormat('#,##0', 'en_US');
final _qty = NumberFormat('#,##0.###', 'en_US');

/// EGP amount with two decimals, or a dash.
String egp(double? v) => v == null ? '—' : _money.format(v);

/// EGP amount rounded to the pound, for totals.
String egpWhole(double? v) => v == null ? '—' : _whole.format(v);

/// A price the way a market board shows it: whole pounds for big numbers,
/// two decimals for small ones (currencies, silver).
String price(double? v) =>
    v == null ? '—' : (v.abs() >= 1000 ? _whole : _money).format(v);

String quantity(double v) => _qty.format(v);

/// "+1,234" / "-1,234", for profit and loss.
String signedEgp(double v) => '${v >= 0 ? '+' : '-'}${_whole.format(v.abs())}';

/// "+0.45%" / "-0.45%".
String signedPct(double v) =>
    '${v >= 0 ? '+' : '-'}${v.abs().toStringAsFixed(2)}%';

Color profitColor(BuildContext context, double v) =>
    MarketColors.of(context).forChange(v);

/// Today's move as a filled pill: ▲ +0.45% in green, ▼ -0.45% in red.
class ChangeBadge extends StatelessWidget {
  const ChangeBadge({super.key, required this.pct, this.dense = false});

  final double? pct;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final colors = MarketColors.of(context);
    final p = pct;
    final color = colors.forChange(p);
    final up = p != null && p > 0;
    final down = p != null && p < 0;
    final label = p == null ? '—' : signedPct(p);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 6 : 8,
        vertical: dense ? 1 : 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        textDirection: TextDirection.ltr,
        children: [
          if (up || down)
            Icon(
              up ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded,
              size: dense ? 16 : 18,
              color: color,
            ),
          Text(
            label,
            textDirection: TextDirection.ltr,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: dense ? 11.5 : 12.5,
              height: 1.4,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
    );
  }
}

/// A small line chart of recent daily values, green when the period ended
/// higher than it started and red when lower.
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.values,
    this.width = 64,
    this.height = 28,
  });

  final List<double> values;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = MarketColors.of(context);
    final color = values.length < 2
        ? colors.flat
        : colors.forChange(values.last - values.first);
    return SizedBox(
      width: width,
      height: height,
      child: values.length < 2
          ? null
          : CustomPaint(painter: _SparkPainter(values, color)),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.values, this.color);

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    var lo = values.reduce((a, b) => a < b ? a : b);
    var hi = values.reduce((a, b) => a > b ? a : b);
    if (hi - lo < 1e-9) {
      hi += 1;
      lo -= 1;
    }
    Offset at(int i) => Offset(
      size.width * i / (values.length - 1),
      size.height * (1 - (values[i] - lo) / (hi - lo)) * 0.86 +
          size.height * 0.07,
    );
    final line = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      line.lineTo(at(i).dx, at(i).dy);
    }
    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.28), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(at(values.length - 1), 2.2, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SparkPainter old) =>
      old.color != color || old.values != values;
}

/// Shows a number and briefly tints it green or red when it moves, the way
/// a market board flashes a changed price.
class AnimatedNumber extends StatefulWidget {
  const AnimatedNumber({
    super.key,
    required this.value,
    this.style,
    this.format = price,
  });

  final double? value;
  final TextStyle? style;
  final String Function(double?) format;

  @override
  State<AnimatedNumber> createState() => _AnimatedNumberState();
}

class _AnimatedNumberState extends State<AnimatedNumber> {
  Color? _flash;
  Timer? _fade;

  @override
  void dispose() {
    _fade?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(AnimatedNumber old) {
    super.didUpdateWidget(old);
    final before = old.value;
    final after = widget.value;
    if (before == null || after == null || before == after) return;
    final colors = MarketColors.of(context);
    setState(() => _flash = after > before ? colors.gain : colors.loss);
    _fade?.cancel();
    _fade = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _flash = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final base = (widget.style ?? DefaultTextStyle.of(context).style).copyWith(
      fontFeatures: tabular,
    );
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: _flash?.withValues(alpha: 0.14) ?? Colors.transparent,
        borderRadius: BorderRadius.circular(6),
      ),
      child: AnimatedDefaultTextStyle(
        duration: const Duration(milliseconds: 300),
        style: base.copyWith(color: _flash ?? base.color),
        child: Text(
          widget.format(widget.value),
          textDirection: TextDirection.ltr,
        ),
      ),
    );
  }
}

/// A dot that pulses while prices are live.
class LiveDot extends StatefulWidget {
  const LiveDot({super.key, required this.color, this.pulse = true});

  final Color color;
  final bool pulse;

  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(LiveDot old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final animate = widget.pulse && !MediaQuery.disableAnimationsOf(context);
    if (animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!animate) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 14,
      height: 14,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 6 + 8 * _controller.value,
              height: 6 + 8 * _controller.value,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color.withValues(
                  alpha: 0.45 * (1 - _controller.value),
                ),
              ),
            ),
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A titled card with rows separated by thin dividers.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  subtitle!,
                  style: text.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: 6),
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) Divider(height: 1, color: scheme.outlineVariant),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}
