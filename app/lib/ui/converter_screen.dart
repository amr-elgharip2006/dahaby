import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/assets.dart';
import '../data/price_snapshot.dart';
import '../logic/prices_cubit.dart';
import 'asset_icon.dart';
import 'calculator_screen.dart' show parseNumber;
import 'common.dart';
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
      appBar: AppBar(title: const Text('تحويل العملات')),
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
                  label: 'من',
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
                  label: 'إلى',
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
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  rate == null
                      ? 'مفيش سعر للعملة دي دلوقتي.'
                      : '1 $_from = ${egp(rate)} $_to\n1 $_to = ${_fine(inverse)} $_from',
                  style: text.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontFeatures: tabular,
                    height: 1.6,
                  ),
                ),
              ),
              SegmentedButton<RateBasis>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: RateBasis.bank, label: Text('البنك')),
                  ButtonSegment(
                    value: RateBasis.official,
                    label: Text('الرسمي'),
                  ),
                ],
                selected: {_basis},
                onSelectionChanged: (s) => setState(() => _basis = s.first),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final v in const [100, 500, 1000, 5000, 10000])
                ActionChip(
                  label: Text(egpWhole(v.toDouble())),
                  onPressed: () => setState(() => _amount.text = '$v'),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            '${amount == null ? '' : quantity(amount)} ${shortName(_from)} بكل العملات',
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final code in converterCodes)
                  if (code != _from)
                    ListTile(
                      onTap: () => setState(() => _to = code),
                      selected: code == _to,
                      selectedTileColor: scheme.primaryContainer.withValues(
                        alpha: 0.4,
                      ),
                      leading: AssetIcon(code, size: 36),
                      title: Text(
                        shortName(code),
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
                ? 'بسعر البنك: اللي البنك بيدفعه في العملة اللي معاك، واللي بياخده في العملة اللي عايزها.'
                : 'بالسعر الرسمي من غير فرق شراء وبيع.',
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
                      code,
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

class _CurrencyPicker extends StatelessWidget {
  const _CurrencyPicker({required this.selected});

  final String selected;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.92,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'اختار العملة',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          for (final code in converterCodes)
            ListTile(
              leading: AssetIcon(code, size: 38),
              title: Text(shortName(code)),
              subtitle: Text(code),
              trailing: code == selected
                  ? const Icon(LucideIcons.check, color: Brand.gold)
                  : null,
              onTap: () => Navigator.pop(context, code),
            ),
        ],
      ),
    );
  }
}
