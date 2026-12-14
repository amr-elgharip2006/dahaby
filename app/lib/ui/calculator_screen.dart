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

  static final _decimal = FilteringTextInputFormatter.allow(
    RegExp(r'[0-9٠-٩.,٫]'),
  );

  @override
  void dispose() {
    _input.dispose();
    _fee.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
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
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final id in _choices)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      avatar: AssetIcon(id, size: 24),
                      label: Text(shortName(id, en: context.isEn)),
                      selected: _assetId == id,
                      onSelected: (_) => setState(() => _assetId = id),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SegmentedButton<CalcMode>(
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
            selected: {_mode},
            onSelectionChanged: (s) => setState(() => _mode = s.first),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _input,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_decimal],
            onChanged: (_) => setState(() {}),
            style: text.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: tabular,
            ),
            decoration: InputDecoration(
              labelText: _mode == CalcMode.quantity
                  ? context.t('الكمية', 'Amount')
                  : context.t('المبلغ اللي معاك', 'Money you have'),
              suffixText: _mode == CalcMode.quantity ? unitName : context.pound,
              errorText: _input.text.isNotEmpty && (input == null || input <= 0)
                  ? context.t(
                      'اكتب رقم أكبر من صفر',
                      'Enter a number above zero',
                    )
                  : null,
            ),
          ),
          if (hasFee) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _fee,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [_decimal],
              onChanged: (_) => setState(() {}),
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
            ),
          ],
          const SizedBox(height: 18),
          if (quote == null)
            Text(
              context.t(
                'مفيش سعر للنوع ده دلوقتي.',
                'No price for this right now.',
              ),
            )
          else if (_mode == CalcMode.quantity)
            _ResultCard(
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
                  asset.isCurrency
                      ? context.t('بالسعر الرسمي', 'At the official rate')
                      : context.t('بالسعر العالمي', 'At the world price'),
                  result.refTotal,
                  false,
                ),
              ],
            )
          else
            _UnitsCard(units: result.units, unitName: unitName),
          const SizedBox(height: 10),
          Text(
            context.t(
              'الحساب بأسعار السوق المصري دلوقتي، وبيتحدث لوحده مع كل تغيير.',
              'Uses Egyptian market prices right now, and updates by itself.',
            ),
            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ],
      ),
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
