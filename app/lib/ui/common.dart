import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

final _money = NumberFormat('#,##0.00', 'en_US');
final _whole = NumberFormat('#,##0', 'en_US');
final _qty = NumberFormat('#,##0.###', 'en_US');

/// EGP amount with two decimals, or a dash.
String egp(double? v) => v == null ? '—' : _money.format(v);

/// EGP amount rounded to the pound, for totals.
String egpWhole(double? v) => v == null ? '—' : _whole.format(v);

String quantity(double v) => _qty.format(v);

/// "+1,234" / "-1,234" with the percent, for profit and loss.
String signedEgp(double v) => '${v >= 0 ? '+' : '-'}${_whole.format(v.abs())}';

String signedPct(double v) =>
    '${v >= 0 ? '+' : '-'}${v.abs().toStringAsFixed(1)}%';

Color profitColor(BuildContext context, double v) =>
    v >= 0 ? Colors.green.shade700 : Theme.of(context).colorScheme.error;

/// A titled card with rows separated by thin dividers.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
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
            Text(title, style: text.titleMedium),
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

/// Shows a number and briefly tints it green or red when it moves.
class AnimatedNumber extends StatefulWidget {
  const AnimatedNumber({super.key, required this.value, this.style});

  final double? value;
  final TextStyle? style;

  @override
  State<AnimatedNumber> createState() => _AnimatedNumberState();
}

class _AnimatedNumberState extends State<AnimatedNumber> {
  Color? _flash;

  @override
  void didUpdateWidget(AnimatedNumber old) {
    super.didUpdateWidget(old);
    final before = old.value;
    final after = widget.value;
    if (before == null || after == null || before == after) return;
    setState(() {
      _flash = after > before ? Colors.green.shade700 : Colors.red.shade700;
    });
    Future<void>.delayed(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _flash = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.style ?? DefaultTextStyle.of(context).style;
    return AnimatedDefaultTextStyle(
      duration: const Duration(milliseconds: 300),
      style: base.copyWith(color: _flash ?? base.color),
      child: Text(egp(widget.value), textDirection: TextDirection.ltr),
    );
  }
}
