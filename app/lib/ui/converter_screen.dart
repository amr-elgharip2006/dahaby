import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/assets.dart';
import '../data/price_snapshot.dart';
import '../logic/prices_cubit.dart';
import 'app_header.dart';
import 'asset_icon.dart';
import 'calculator_screen.dart' show parseNumber;
import 'common.dart';
import 'l10n.dart';
import 'theme.dart';

/// Which prices a conversion uses.
enum RateBasis {
  /// What a bank pays you for what you hand over, and charges you for what
  /// you get: the real result at a counter.
  bank,

  /// The official mid rate.
  official,
}

/// Every currency the converter offers: the Egyptian pound and the 13 others.
final List<String> converterCodes = [
  'EGP',
  for (final a in assets)
    if (a.isCurrency) a.id,
];

/// Turns [amount] of [from] into [to] through the Egyptian pound.
/// Null when a needed price is missing.
double? convert({
  required double amount,
  required String from,
  required String to,
  required PriceSnapshot? snapshot,
  RateBasis basis = RateBasis.bank,
}) {
  if (from == to) return amount;
  // EGP per unit when handing [code] over, and when getting it.
  double? give(String code) {
    if (code == 'EGP') return 1;
    final q = snapshot?.quote(code);
    return basis == RateBasis.bank ? (q?.sell ?? q?.ref) : q?.ref;
  }

  double? get(String code) {
    if (code == 'EGP') return 1;
    final q = snapshot?.quote(code);
    return basis == RateBasis.bank ? (q?.buy ?? q?.ref) : q?.ref;
  }

  final egpIn = give(from);
  final egpOut = get(to);
  if (egpIn == null || egpOut == null || egpOut == 0) return null;
  return amount * egpIn / egpOut;
}

/// التحويل: any currency to any other, at bank or official rates.
class ConverterScreen extends StatefulWidget {
  const ConverterScreen({super.key});

  @override
  State<ConverterScreen> createState() => _ConverterScreenState();
}

class _ConverterScreenState extends State<ConverterScreen> {
  String _from = 'USD';
  String _to = 'EGP';
  RateBasis _basis = RateBasis.bank;
  final _amount = TextEditingController(text: '100');
  double _turns = 0;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _swap() => setState(() {
    HapticFeedback.selectionClick();
    final t = _from;
    _from = _to;
    _to = t;
    _turns += 0.5;
  });

  Future<void> _pick(bool from) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _CurrencyPicker(selected: from ? _from : _to),
    );
    if (picked == null) return;
    setState(() {
      if (from) {
        if (picked == _to) _to = _from;
        _from = picked;
      } else {
        if (picked == _from) _from = _to;
        _to = picked;
      }
    });
  }

  /// [amount] of the "from" currency in [code], at the chosen basis.
  double? _convertTo(String code, double? amount, PriceSnapshot? snapshot) =>
      amount == null
      ? null
      : convert(
          amount: amount,
          from: _from,
          to: code,
          snapshot: snapshot,
          basis: _basis,
        );

  @override
  Widget build(BuildContext context) {
    final snapshot = context.select((PricesCubit c) => c.state.snapshot);
    final amount = parseNumber(_amount.text);
    final result = _convertTo(_to, amount, snapshot);

    return Scaffold(
      appBar: DahabyHeader(
        title: context.t('التحويل', 'Converter'),
        subtitle: context.t(
          'حوّل بين 14 عملة بسعر البنك',
          'Convert 14 currencies at bank rates',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 130),
        children: [
          _ConversionPanel(
            from: _from,
            to: _to,
            amount: _amount,
            result: result,
            turns: _turns,
            onAmountChanged: () => setState(() {}),
            onSwap: _swap,
            onPickFrom: () => _pick(true),
            onPickTo: () => _pick(false),
          ),
          const SizedBox(height: 14),
          _BasisToggle(
            value: _basis,
            onChanged: (b) => setState(() => _basis = b),
          ),
          const SizedBox(height: 12),
          _RatesCard(
            from: _from,
            to: _to,
            basis: _basis,
            snapshot: snapshot,
            amount: amount,
            result: result,
          ),
          const SizedBox(height: 12),
          _QuickAmounts(
            amount: amount,
            onPicked: (v) => setState(() => _amount.text = '$v'),
          ),
          const SizedBox(height: 18),
          _EveryCurrencySection(
            from: _from,
            to: _to,
            amount: amount,
            valueOf: (code) => _convertTo(code, amount, snapshot),
            onSelected: (code) => setState(() => _to = code),
          ),
          const SizedBox(height: 10),
          _BasisNote(basis: _basis),
        ],
      ),
    );
  }
}

/// Small rates (like 1 EGP in KWD) need more decimals.
String _fine(double? v) =>
    v == null ? '—' : (v < 0.1 ? v.toStringAsFixed(5) : egp(v));

/// The two currencies, with the swap button between them.
class _ConversionPanel extends StatelessWidget {
  const _ConversionPanel({
    super.key,
    required this.from,
    required this.to,
    required this.amount,
    required this.result,
    required this.turns,
    required this.onAmountChanged,
    required this.onSwap,
    required this.onPickFrom,
    required this.onPickTo,
  });

  final String from;
  final String to;
  final TextEditingController amount;
  final double? result;
  final double turns;
  final VoidCallback onAmountChanged;
  final VoidCallback onSwap;
  final VoidCallback onPickFrom;
  final VoidCallback onPickTo;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = MarketColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.panel,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Side(
            label: context.t('من', 'From'),
            code: from,
            onPick: onPickFrom,
            child: _AmountField(controller: amount, onChanged: onAmountChanged),
          ),
          _SwapDivider(turns: turns, onSwap: onSwap),
          _Side(
            label: context.t('إلى', 'To'),
            code: to,
            onPick: onPickTo,
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FittedBox(
                child: AnimatedNumber(
                  value: result,
                  format: egp,
                  style: text.headlineMedium?.copyWith(
                    color: Brand.gold,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AmountField extends StatelessWidget {
  const _AmountField({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final VoidCallback onChanged;

  static final _decimal = FilteringTextInputFormatter.allow(
    RegExp(r'[0-9٠-٩.,٫]'),
  );

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: (_) => onChanged(),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [_decimal],
      textAlign: TextAlign.end,
      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
        color: Colors.white,
        fontWeight: FontWeight.w800,
        fontFeatures: tabular,
      ),
      decoration: const InputDecoration(
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: EdgeInsets.zero,
        hintText: '0',
      ),
    );
  }
}

class _SwapDivider extends StatelessWidget {
  const _SwapDivider({super.key, required this.turns, required this.onSwap});

  final double turns;
  final VoidCallback onSwap;

  @override
  Widget build(BuildContext context) {
    final line = Expanded(
      child: Container(height: 1, color: const Color(0xFF243047)),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          line,
          AnimatedRotation(
            turns: turns,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutBack,
            child: Material(
              color: Brand.gold,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onSwap,
                child: const Padding(
                  padding: EdgeInsets.all(10),
                  child: Icon(
                    LucideIcons.arrowUpDown,
                    color: Brand.ink,
                    size: 22,
                  ),
                ),
              ),
            ),
          ),
          line,
        ],
      ),
    );
  }
}

/// Bank or official rate.
class _BasisToggle extends StatelessWidget {
  const _BasisToggle({super.key, required this.value, required this.onChanged});

  final RateBasis value;
  final ValueChanged<RateBasis> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final (b, label) in [
            (RateBasis.bank, context.t('سعر البنك', 'Bank rate')),
            (RateBasis.official, context.t('السعر الرسمي', 'Official rate')),
          ])
            Expanded(
              child: _BasisOption(
                key: Key('basis-${b.name}'),
                label: label,
                selected: b == value,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onChanged(b);
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _BasisOption extends StatelessWidget {
  const _BasisOption({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? scheme.surfaceContainerLowest : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            if (selected)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
          ],
        ),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// The rate both ways, and what the bank's spread costs.
class _RatesCard extends StatelessWidget {
  const _RatesCard({
    super.key,
    required this.from,
    required this.to,
    required this.basis,
    required this.snapshot,
    required this.amount,
    required this.result,
  });

  final String from;
  final String to;
  final RateBasis basis;
  final PriceSnapshot? snapshot;
  final double? amount;
  final double? result;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rate = convert(
      amount: 1,
      from: from,
      to: to,
      snapshot: snapshot,
      basis: basis,
    );
    final inverse = convert(
      amount: 1,
      from: to,
      to: from,
      snapshot: snapshot,
      basis: basis,
    );
    final amount = this.amount;
    final result = this.result;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: rate == null
          ? Text(
              context.t(
                'مفيش سعر للعملة دي دلوقتي.',
                'No rate for this currency right now.',
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _RateLine(
                  icon: LucideIcons.arrowRight,
                  text: '1 $from = ${_fine(rate)} $to',
                ),
                const SizedBox(height: 6),
                _RateLine(
                  icon: LucideIcons.arrowLeft,
                  text: '1 $to = ${_fine(inverse)} $from',
                ),
                if (basis == RateBasis.bank && amount != null && result != null)
                  _SpreadNote(
                    official: convert(
                      amount: amount,
                      from: from,
                      to: to,
                      snapshot: snapshot,
                      basis: RateBasis.official,
                    ),
                    result: result,
                    to: to,
                  ),
              ],
            ),
    );
  }
}

/// What the bank's spread costs against the official rate, when it costs
/// anything.
class _SpreadNote extends StatelessWidget {
  const _SpreadNote({
    super.key,
    required this.official,
    required this.result,
    required this.to,
  });

  final double? official;
  final double result;
  final String to;

  @override
  Widget build(BuildContext context) {
    final mid = official;
    if (mid == null || mid <= result) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final cost = mid - result;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Icon(LucideIcons.info, size: 15, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              context.t(
                'فرق البنك عن السعر الرسمي: ${_fine(cost)} $to (${(cost / mid * 100).toStringAsFixed(2)}%)',
                'Bank spread vs official: ${_fine(cost)} $to (${(cost / mid * 100).toStringAsFixed(2)}%)',
              ),
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAmounts extends StatelessWidget {
  const _QuickAmounts({
    super.key,
    required this.amount,
    required this.onPicked,
  });

  final double? amount;
  final ValueChanged<int> onPicked;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final v in const [50, 100, 500, 1000, 5000, 10000])
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                label: Text(egpWhole(v.toDouble())),
                selected: amount == v,
                showCheckmark: false,
                shape: const StadiumBorder(),
                onSelected: (_) {
                  HapticFeedback.selectionClick();
                  onPicked(v);
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _EveryCurrencyTitle extends StatelessWidget {
  const _EveryCurrencyTitle({
    super.key,
    required this.amount,
    required this.from,
  });

  final double? amount;
  final String from;

  @override
  Widget build(BuildContext context) {
    final shown = amount == null ? '' : quantity(amount!);
    return Text(
      context.t(
        '$shown ${shortName(from)} بكل العملات',
        '$shown ${shortName(from, en: true)} in every currency',
      ),
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    );
  }
}

/// The title and the list of the amount in every other currency.
class _EveryCurrencySection extends StatelessWidget {
  const _EveryCurrencySection({
    super.key,
    required this.from,
    required this.to,
    required this.amount,
    required this.valueOf,
    required this.onSelected,
  });

  final String from;
  final String to;
  final double? amount;
  final double? Function(String code) valueOf;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _EveryCurrencyTitle(amount: amount, from: from),
        const SizedBox(height: 8),
        _EveryCurrencyList(
          from: from,
          to: to,
          valueOf: valueOf,
          onSelected: onSelected,
        ),
      ],
    );
  }
}

/// The amount in every other currency; tapping one makes it the target.
class _EveryCurrencyList extends StatelessWidget {
  const _EveryCurrencyList({
    super.key,
    required this.from,
    required this.to,
    required this.valueOf,
    required this.onSelected,
  });

  final String from;
  final String to;
  final double? Function(String code) valueOf;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          for (final code in converterCodes)
            if (code != from)
              _CurrencyValueTile(
                code: code,
                value: valueOf(code),
                selected: code == to,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onSelected(code);
                },
              ),
        ],
      ),
    );
  }
}

class _CurrencyValueTile extends StatelessWidget {
  const _CurrencyValueTile({
    super.key,
    required this.code,
    required this.value,
    required this.selected,
    required this.onTap,
  });

  final String code;
  final double? value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      onTap: onTap,
      selected: selected,
      selectedTileColor: scheme.primaryContainer.withValues(alpha: 0.4),
      leading: AssetIcon(code, size: 36),
      title: Text(
        _currencyName(context, code),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(code),
      trailing: Text(
        egp(value),
        textDirection: TextDirection.ltr,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w800,
          fontFeatures: tabular,
        ),
      ),
    );
  }
}

class _BasisNote extends StatelessWidget {
  const _BasisNote({super.key, required this.basis});

  final RateBasis basis;

  @override
  Widget build(BuildContext context) {
    return Text(
      basis == RateBasis.bank
          ? context.t(
              'بسعر البنك: اللي البنك بيدفعه في العملة اللي معاك، واللي بياخده في العملة اللي عايزها.',
              'Bank rate: what the bank pays for the currency you have, and charges for the one you want.',
            )
          : context.t(
              'بالسعر الرسمي من غير فرق شراء وبيع.',
              'Official mid rate, with no buy/sell spread.',
            ),
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      textAlign: TextAlign.center,
    );
  }
}

/// The name shown for a currency code, with the pound named in full.
String _currencyName(BuildContext context, String code) => code == 'EGP'
    ? context.t('جنيه مصري', 'Egyptian pound')
    : context.assetName(code);

class _Side extends StatelessWidget {
  const _Side({
    super.key,
    required this.label,
    required this.code,
    required this.onPick,
    required this.child,
  });

  final String label;
  final String code;
  final VoidCallback onPick;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        InkWell(
          onTap: onPick,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: Row(
              children: [
                AssetIcon(code, size: 34),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        color: Color(0xFF8E9AB0),
                        fontSize: 11,
                        height: 1.2,
                      ),
                    ),
                    Text(
                      code == 'EGP' ? 'EGP' : code,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 4),
                const Icon(
                  LucideIcons.chevronDown,
                  color: Color(0xFF8E9AB0),
                  size: 18,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: child),
      ],
    );
  }
}

class _RateLine extends StatelessWidget {
  const _RateLine({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 15, color: scheme.primary),
        const SizedBox(width: 8),
        Text(
          text,
          textDirection: TextDirection.ltr,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: tabular,
          ),
        ),
      ],
    );
  }
}

class _CurrencyPicker extends StatefulWidget {
  const _CurrencyPicker({super.key, required this.selected});

  final String selected;

  @override
  State<_CurrencyPicker> createState() => _CurrencyPickerState();
}

class _CurrencyPickerState extends State<_CurrencyPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final codes = [
      for (final code in converterCodes)
        if (q.isEmpty ||
            code.toLowerCase().contains(q) ||
            _currencyName(context, code).toLowerCase().contains(q))
          code,
    ];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.92,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Text(
              context.t('اختار العملة', 'Choose a currency'),
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                hintText: context.t(
                  'دور باسم العملة أو الكود',
                  'Search by name or code',
                ),
                isDense: true,
              ),
            ),
          ),
          for (final code in codes)
            ListTile(
              leading: AssetIcon(code, size: 38),
              title: Text(
                _currencyName(context, code),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(code),
              trailing: code == widget.selected
                  ? const Icon(LucideIcons.check, color: Brand.gold)
                  : null,
              onTap: () => Navigator.pop(context, code),
            ),
        ],
      ),
    );
  }
}
