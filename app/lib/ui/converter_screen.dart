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

  static final _decimal = FilteringTextInputFormatter.allow(
    RegExp(r'[0-9٠-٩.,٫]'),
  );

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

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final colors = MarketColors.of(context);
    final snapshot = context.select((PricesCubit c) => c.state.snapshot);
    final amount = parseNumber(_amount.text);
    final result = amount == null
        ? null
        : convert(
            amount: amount,
            from: _from,
            to: _to,
            snapshot: snapshot,
            basis: _basis,
          );
    final rate = convert(
      amount: 1,
      from: _from,
      to: _to,
      snapshot: snapshot,
      basis: _basis,
    );
    final inverse = convert(
      amount: 1,
      from: _to,
      to: _from,
      snapshot: snapshot,
      basis: _basis,
    );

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
          // The two currencies, with the swap button between them.
          Container(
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
                  code: _from,
                  onPick: () => _pick(true),
                  child: TextField(
                    controller: _amount,
                    onChanged: (_) => setState(() {}),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [_decimal],
                    textAlign: TextAlign.end,
                    style: text.headlineMedium?.copyWith(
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
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 1,
                          color: const Color(0xFF243047),
                        ),
                      ),
                      AnimatedRotation(
                        turns: _turns,
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeOutBack,
                        child: Material(
                          color: Brand.gold,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: _swap,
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
                      Expanded(
                        child: Container(
                          height: 1,
                          color: const Color(0xFF243047),
                        ),
                      ),
                    ],
                  ),
                ),
                _Side(
                  label: context.t('إلى', 'To'),
                  code: _to,
                  onPick: () => _pick(false),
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
          ),
          const SizedBox(height: 14),
          // Bank or official rate.
          Container(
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
                  (
                    RateBasis.official,
                    context.t('السعر الرسمي', 'Official rate'),
                  ),
                ])
                  Expanded(
                    child: GestureDetector(
                      key: Key('basis-${b.name}'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _basis = b);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: b == _basis
                              ? scheme.surfaceContainerLowest
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            if (b == _basis)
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
                            fontWeight: b == _basis
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: b == _basis
                                ? scheme.onSurface
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // The rate both ways, and what the bank's spread costs.
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.6),
              ),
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
                        text: '1 $_from = ${_fine(rate)} $_to',
                      ),
                      const SizedBox(height: 6),
                      _RateLine(
                        icon: LucideIcons.arrowLeft,
                        text: '1 $_to = ${_fine(inverse)} $_from',
                      ),
                      if (_basis == RateBasis.bank &&
                          amount != null &&
                          result != null)
                        Builder(
                          builder: (context) {
                            final mid = convert(
                              amount: amount,
                              from: _from,
                              to: _to,
                              snapshot: snapshot,
                              basis: RateBasis.official,
                            );
                            if (mid == null || mid <= result) {
                              return const SizedBox.shrink();
                            }
                            final cost = mid - result;
                            return Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Row(
                                children: [
                                  Icon(
                                    LucideIcons.info,
                                    size: 15,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      context.t(
                                        'فرق البنك عن السعر الرسمي: ${_fine(cost)} $_to (${(cost / mid * 100).toStringAsFixed(2)}%)',
                                        'Bank spread vs official: ${_fine(cost)} $_to (${(cost / mid * 100).toStringAsFixed(2)}%)',
                                      ),
                                      style: text.labelMedium?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          SizedBox(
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
                        setState(() => _amount.text = '$v');
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            context.t(
              '${amount == null ? '' : quantity(amount)} ${shortName(_from)} بكل العملات',
              '${amount == null ? '' : quantity(amount)} ${shortName(_from, en: true)} in every currency',
            ),
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Container(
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
                  if (code != _from)
                    ListTile(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _to = code);
                      },
                      selected: code == _to,
                      selectedTileColor: scheme.primaryContainer.withValues(
                        alpha: 0.4,
                      ),
                      leading: AssetIcon(code, size: 36),
                      title: Text(
                        code == 'EGP'
                            ? context.t('جنيه مصري', 'Egyptian pound')
                            : context.assetName(code),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(code),
                      trailing: Text(
                        egp(
                          amount == null
                              ? null
                              : convert(
                                  amount: amount,
                                  from: _from,
                                  to: code,
                                  snapshot: snapshot,
                                  basis: _basis,
                                ),
                        ),
                        textDirection: TextDirection.ltr,
                        style: text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontFeatures: tabular,
                        ),
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _basis == RateBasis.bank
                ? context.t(
                    'بسعر البنك: اللي البنك بيدفعه في العملة اللي معاك، واللي بياخده في العملة اللي عايزها.',
                    'Bank rate: what the bank pays for the currency you have, and charges for the one you want.',
                  )
                : context.t(
                    'بالسعر الرسمي من غير فرق شراء وبيع.',
                    'Official mid rate, with no buy/sell spread.',
                  ),
            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  /// Small rates (like 1 EGP in KWD) need more decimals.
  static String _fine(double? v) =>
      v == null ? '—' : (v < 0.1 ? v.toStringAsFixed(5) : egp(v));
}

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

  String _name(BuildContext context, String code) => code == 'EGP'
      ? context.t('جنيه مصري', 'Egyptian pound')
      : context.assetName(code);

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final codes = [
      for (final code in converterCodes)
        if (q.isEmpty ||
            code.toLowerCase().contains(q) ||
            _name(context, code).toLowerCase().contains(q))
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
                _name(context, code),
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
