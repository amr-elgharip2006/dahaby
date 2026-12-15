import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/assets.dart';
import '../data/price_snapshot.dart';
import '../logic/prices_cubit.dart';
import 'app_header.dart';
import 'asset_icon.dart';
import 'common.dart';
import 'l10n.dart';
import 'theme.dart';

/// Reads a number the user typed, allowing Arabic digits and commas.
double? parseNumber(String raw) {
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  final s = raw
      .trim()
      .split('')
      .map((c) {
        final i = arabic.indexOf(c);
        return i >= 0 ? '$i' : c;
      })
      .join()
      .replaceAll(',', '')
      .replaceAll('٫', '.');
  return double.tryParse(s);
}

enum CalcMode { quantity, money }

/// What the calculator answers for one asset and one number.
class CalcResult {
  const CalcResult({this.sellTotal, this.buyTotal, this.refTotal, this.units});

  /// What a dealer or bank pays you for the quantity.
  final double? sellTotal;

  /// What you pay to buy the quantity, with the workmanship fee.
  final double? buyTotal;

  /// The quantity at the world (metals) or official (currencies) price.
  final double? refTotal;

  /// How many units the money buys.
  final double? units;

  static CalcResult compute({
    required CalcMode mode,
    required double input,
    required Quote? quote,
    double fee = 0,
  }) {
    final q = quote;
    if (q == null || input <= 0) return const CalcResult();
    switch (mode) {
      case CalcMode.quantity:
        return CalcResult(
          sellTotal: q.sell == null ? null : q.sell! * input,
          buyTotal: q.buy == null ? null : (q.buy! + fee) * input,
          refTotal: q.ref == null ? null : q.ref! * input,
        );
      case CalcMode.money:
        final unit = q.buy == null ? q.ref : q.buy! + fee;
        return CalcResult(
          units: unit == null || unit == 0 ? null : input / unit,
        );
    }
  }
}

/// الحاسبة: "how much is X worth?" and "how much can I buy with Y pounds?".
class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  static const _choices = [
    'gold21',
    'gold24',
    'gold18',
    'goldPound',
    'silver999',
    'USD',
    'EUR',
    'SAR',
    'GBP',
    'AED',
    'KWD',
  ];

  String _assetId = 'gold21';
  CalcMode _mode = CalcMode.quantity;
  final _input = TextEditingController(text: '1');
  final _fee = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    _fee.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asset = assetById(_assetId)!;
    final quote = context.select(
      (PricesCubit c) => c.state.snapshot?.quote(_assetId),
    );
    final hasFee = asset.kind == AssetKind.gold && asset.unitAr == 'جرام';
    final input = parseNumber(_input.text);
    final fee = hasFee ? (parseNumber(_fee.text) ?? 0) : 0.0;
    final result = input == null
        ? const CalcResult()
        : CalcResult.compute(mode: _mode, input: input, quote: quote, fee: fee);
    final unitName = context.unitName(asset);

    return Scaffold(
      appBar: DahabyHeader(
        title: context.t('الحاسبة', 'Calculator'),
        subtitle: context.t(
          'احسب قبل ما تشتري أو تبيع',
          'Work it out before you buy or sell',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
        children: [
          _AssetChoices(
            choices: _choices,
            selected: _assetId,
            onSelected: (id) => setState(() => _assetId = id),
          ),
          const SizedBox(height: 14),
          _ModeToggle(mode: _mode, onChanged: (m) => setState(() => _mode = m)),
          const SizedBox(height: 14),
          _InputField(
            controller: _input,
            mode: _mode,
            unitName: unitName,
            invalid: _input.text.isNotEmpty && (input == null || input <= 0),
            onChanged: () => setState(() {}),
          ),
          if (hasFee) ...[
            const SizedBox(height: 12),
            _FeeField(controller: _fee, onChanged: () => setState(() {})),
          ],
          const SizedBox(height: 18),
          _CalcOutput(
            hasQuote: quote != null,
            mode: _mode,
            result: result,
            isCurrency: asset.isCurrency,
            unitName: unitName,
          ),
          const SizedBox(height: 10),
          const _LivePricesNote(),
        ],
      ),
    );
  }
}

final _decimal = FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩.,٫]'));

class _AssetChoices extends StatelessWidget {
  const _AssetChoices({
    super.key,
    required this.choices,
    required this.selected,
    required this.onSelected,
  });

  final List<String> choices;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final id in choices)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                avatar: AssetIcon(id, size: 24),
                label: Text(shortName(id, en: context.isEn)),
                selected: selected == id,
                onSelected: (_) => onSelected(id),
              ),
            ),
        ],
      ),
    );
  }
}

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({super.key, required this.mode, required this.onChanged});

  final CalcMode mode;
  final ValueChanged<CalcMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<CalcMode>(
      showSelectedIcon: false,
      segments: [
        ButtonSegment(
          value: CalcMode.quantity,
          label: Text(context.t('معايا كمية', 'I have an amount')),
        ),
        ButtonSegment(
          value: CalcMode.money,
          label: Text(context.t('معايا فلوس', 'I have money')),
        ),
      ],
      selected: {mode},
      onSelectionChanged: (s) => onChanged(s.first),
    );
  }
}

/// The quantity or the money the user has.
class _InputField extends StatelessWidget {
  const _InputField({
    super.key,
    required this.controller,
    required this.mode,
    required this.unitName,
    required this.invalid,
    required this.onChanged,
  });

  final TextEditingController controller;
  final CalcMode mode;
  final String unitName;
  final bool invalid;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [_decimal],
      onChanged: (_) => onChanged(),
      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.w800,
        fontFeatures: tabular,
      ),
      decoration: InputDecoration(
        labelText: mode == CalcMode.quantity
            ? context.t('الكمية', 'Amount')
            : context.t('المبلغ اللي معاك', 'Money you have'),
        suffixText: mode == CalcMode.quantity ? unitName : context.pound,
        errorText: invalid
            ? context.t('اكتب رقم أكبر من صفر', 'Enter a number above zero')
            : null,
      ),
    );
  }
}

/// The workmanship fee per gram, added to the buy price.
class _FeeField extends StatelessWidget {
  const _FeeField({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [_decimal],
      onChanged: (_) => onChanged(),
      decoration: InputDecoration(
        labelText: context.t(
          'المصنعية للجرام (اختياري)',
          'Making fee per gram (optional)',
        ),
        helperText: context.t(
          'بتتضاف على سعر الشراء بس',
          'Added to the buy price only',
        ),
        suffixText: context.pound,
      ),
    );
  }
}

/// The answer: totals for a quantity, or units for an amount of money.
class _CalcOutput extends StatelessWidget {
  const _CalcOutput({
    super.key,
    required this.hasQuote,
    required this.mode,
    required this.result,
    required this.isCurrency,
    required this.unitName,
  });

  final bool hasQuote;
  final CalcMode mode;
  final CalcResult result;
  final bool isCurrency;
  final String unitName;

  @override
  Widget build(BuildContext context) {
    if (!hasQuote) {
      return Text(
        context.t('مفيش سعر للنوع ده دلوقتي.', 'No price for this right now.'),
      );
    }
    if (mode == CalcMode.money) {
      return _UnitsCard(units: result.units, unitName: unitName);
    }
    return _ResultCard(
      rows: [
        (
          context.t('لو بعت هتاخد', 'If you sell, you get'),
          result.sellTotal,
          true,
        ),
        (
          context.t('لو اشتريت هتدفع', 'If you buy, you pay'),
          result.buyTotal,
          false,
        ),
        (
          isCurrency
              ? context.t('بالسعر الرسمي', 'At the official rate')
              : context.t('بالسعر العالمي', 'At the world price'),
          result.refTotal,
          false,
        ),
      ],
    );
  }
}

class _LivePricesNote extends StatelessWidget {
  const _LivePricesNote({super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      context.t(
        'الحساب بأسعار السوق المصري دلوقتي، وبيتحدث لوحده مع كل تغيير.',
        'Uses Egyptian market prices right now, and updates by itself.',
      ),
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      textAlign: TextAlign.center,
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({super.key, required this.rows});

  final List<(String, double?, bool)> rows;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = MarketColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.panel,
        borderRadius: BorderRadius.circular(18),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Container(height: 1, color: const Color(0xFF243047)),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      rows[i].$1,
                      style: text.bodyLarge?.copyWith(
                        color: const Color(0xFFB9C2D3),
                      ),
                    ),
                  ),
                  AnimatedNumber(
                    value: rows[i].$2,
                    format: egp,
                    style: (rows[i].$3 ? text.headlineSmall : text.titleMedium)
                        ?.copyWith(
                          color: rows[i].$3 ? Brand.gold : Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    context.pound,
                    style: const TextStyle(color: Color(0xFFB9C2D3)),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _UnitsCard extends StatelessWidget {
  const _UnitsCard({super.key, required this.units, required this.unitName});

  final double? units;
  final String unitName;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = MarketColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.panel,
        borderRadius: BorderRadius.circular(18),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(
            context.t('تقدر تشتري', 'You can buy'),
            style: text.bodyLarge?.copyWith(color: const Color(0xFFB9C2D3)),
          ),
          const SizedBox(height: 4),
          Text(
            units == null ? '—' : '${quantity(units!)} $unitName',
            style: text.headlineMedium?.copyWith(
              color: Brand.gold,
              fontWeight: FontWeight.w800,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
    );
  }
}
