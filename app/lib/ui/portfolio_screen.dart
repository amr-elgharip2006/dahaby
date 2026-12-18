import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/assets.dart';
import '../data/portfolio.dart';
import '../data/price_snapshot.dart';
import '../logic/portfolio_cubit.dart';
import '../logic/prices_cubit.dart';
import 'asset_icon.dart';
import 'common.dart';
import 'theme.dart';

final _day = DateFormat('d/M/yyyy', 'en_US');

/// How much the holdings moved today, from yesterday's close.
double? todayChange(PortfolioValuation valuation, PriceSnapshot? snapshot) {
  double? sum;
  for (final x in valuation.items) {
    final c = snapshot?.quote(x.holding.assetId)?.change;
    if (c == null) continue;
    sum = (sum ?? 0) + c * x.holding.quantity;
  }
  return sum;
}

/// محفظتي: what the user owns, what it is worth today, and the profit.
class PortfolioScreen extends StatelessWidget {
  const PortfolioScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final holdings = context.watch<PortfolioCubit>().state;
    final snapshot = context.select((PricesCubit c) => c.state.snapshot);
    final valuation = PortfolioValuation(holdings, snapshot);

    return Scaffold(
      appBar: AppBar(
        title: const Text('محفظتي'),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
              onPressed: () => showHoldingSheet(context),
              icon: const Icon(LucideIcons.plus, size: 18),
              label: const Text('ضيف'),
            ),
          ),
        ],
      ),
      body: holdings.isEmpty
          ? const _Empty()
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
              children: [
                _TotalCard(
                  valuation: valuation,
                  today: todayChange(valuation, snapshot),
                ),
                const SizedBox(height: 16),
                for (final kind in AssetKind.values)
                  if (valuation.items.any(
                    (x) => x.holding.asset?.kind == kind,
                  )) ...[
                    SectionCard(
                      title: kindNameAr(kind),
                      trailing: Text(
                        egpWhole(valuation.valueByKind[kind]),
                        textDirection: TextDirection.ltr,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: tabular,
                        ),
                      ),
                      children: [
                        for (final x in valuation.items)
                          if (x.holding.asset?.kind == kind)
                            _HoldingTile(
                              x,
                              snapshot?.quote(x.holding.assetId)?.changePct,
                            ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                if (valuation.hasUnpriced)
                  Text(
                    'فيه حاجات مالهاش سعر دلوقتي ومش محسوبة في الإجمالي.',
                    style: Theme.of(context).textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
              ],
            ),
    );
  }
}

/// The account card: total value, today's move, profit, and how the money is
/// split between gold, silver and currencies.
class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.valuation, required this.today});

  final PortfolioValuation valuation;
  final double? today;

  static const _kindColors = {
    AssetKind.gold: Color(0xFFE2B032),
    AssetKind.silver: Color(0xFFB4BECC),
    AssetKind.currency: Color(0xFF3B82F6),
  };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = MarketColors.of(context);
    const muted = Color(0xFFB9C2D3);
    final profit = valuation.totalProfit;
    final pct = valuation.totalProfitPct;
    final byKind = valuation.valueByKind;
    final total = valuation.totalValue;
    final t = today;

    Widget figure(String label, double? v, double? p) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.labelMedium?.copyWith(color: muted)),
          Text(
            v == null
                ? '—'
                : '${signedEgp(v)}${p == null ? '' : '  ${signedPct(p)}'}',
            textDirection: TextDirection.ltr,
            style: text.titleSmall?.copyWith(
              color: v == null ? muted : colors.forChange(v),
              fontWeight: FontWeight.w800,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.panel,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'قيمة محفظتك النهارده',
            style: text.titleSmall?.copyWith(color: muted),
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AnimatedNumber(
                value: total,
                format: egpWhole,
                style: text.displaySmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  'جنيه',
                  style: text.titleMedium?.copyWith(color: muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              figure(
                'النهارده',
                t,
                t == null || total - t == 0 ? null : t / (total - t) * 100,
              ),
              figure('مكسبك من الأول', profit, pct),
            ],
          ),
          if (byKind.isNotEmpty && total > 0) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 8,
                child: Row(
                  children: [
                    for (final e in byKind.entries)
                      Expanded(
                        flex: (e.value / total * 1000).round().clamp(1, 1000),
                        child: Container(color: _kindColors[e.key]),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                for (final e in byKind.entries)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: _kindColors[e.key],
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${kindNameAr(e.key)} ${(e.value / total * 100).round()}%',
                        style: text.labelMedium?.copyWith(color: muted),
                      ),
                    ],
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'محسوبة باللي التاجر أو البنك هيدفعه لو بعت النهارده.',
            style: text.labelSmall?.copyWith(color: muted),
          ),
        ],
      ),
    );
  }
}

class _HoldingTile extends StatelessWidget {
  const _HoldingTile(this.item, this.todayPct);

  final HoldingValue item;
  final double? todayPct;

  @override
  Widget build(BuildContext context) {
    final h = item.holding;
    final asset = h.asset!;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final profit = item.profit;
    final details = [
      '${quantity(h.quantity)} ${asset.unitAr}',
      if (h.buyPriceEgp != null) 'اشتريت بـ ${egp(h.buyPriceEgp)}',
      if (h.boughtOn != null) _day.format(h.boughtOn!),
    ].join(' · ');
    return InkWell(
      onTap: () => showHoldingSheet(context, existing: h),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            AssetIcon(asset.id, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    asset.nameAr,
                    style: text.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    details,
                    style: text.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (h.note != null && h.note!.isNotEmpty)
                    Text(
                      h.note!,
                      style: text.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  egpWhole(item.value),
                  textDirection: TextDirection.ltr,
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFeatures: tabular,
                  ),
                ),
                if (profit != null)
                  Text(
                    '${signedEgp(profit)} (${signedPct(item.profitPct ?? 0)})',
                    textDirection: TextDirection.ltr,
                    style: text.labelSmall?.copyWith(
                      color: profitColor(context, profit),
                      fontWeight: FontWeight.w700,
                    ),
                  )
                else
                  ChangeBadge(pct: todayPct, dense: true),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.wallet,
              size: 64,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 16),
            const Text(
              'محفظتك فاضية.\nضيف الذهب أو الفضة أو العملات اللي عندك، '
              'أو قول للمساعد "عندي 10 جرام عيار 21".',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => showHoldingSheet(context),
              icon: const Icon(LucideIcons.plus, size: 18),
              label: const Text('ضيف أول حاجة'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Add or edit a holding. Saves through [PortfolioCubit].
Future<void> showHoldingSheet(BuildContext context, {Holding? existing}) {
  final cubit = context.read<PortfolioCubit>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: _HoldingForm(existing: existing),
    ),
  );
}

class _HoldingForm extends StatefulWidget {
  const _HoldingForm({this.existing});

  final Holding? existing;

  @override
  State<_HoldingForm> createState() => _HoldingFormState();
}

class _HoldingFormState extends State<_HoldingForm> {
  final _form = GlobalKey<FormState>();
  late String _assetId = widget.existing?.assetId ?? 'gold21';
  late final _quantity = TextEditingController(
    text: widget.existing == null
        ? ''
        : quantity(widget.existing!.quantity).replaceAll(',', ''),
  );
  late final _price = TextEditingController(
    text: widget.existing?.buyPriceEgp?.toString() ?? '',
  );
  late final _note = TextEditingController(text: widget.existing?.note ?? '');
  late DateTime? _boughtOn = widget.existing?.boughtOn;

  static final _decimal = FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'));

  @override
  void dispose() {
    _quantity.dispose();
    _price.dispose();
    _note.dispose();
    super.dispose();
  }

  String? _positive(String? v, {bool optional = false}) {
    if ((v == null || v.trim().isEmpty) && optional) return null;
    final n = double.tryParse(v?.trim() ?? '');
    return n == null || n <= 0 ? 'اكتب رقم أكبر من صفر' : null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final cubit = context.read<PortfolioCubit>();
    final price = double.tryParse(_price.text.trim());
    final note = _note.text.trim();
    final holding = Holding(
      id: widget.existing?.id ?? Holding.newId(),
      assetId: _assetId,
      quantity: double.parse(_quantity.text.trim()),
      buyPriceEgp: price,
      boughtOn: _boughtOn,
      note: note.isEmpty ? null : note,
    );
    if (widget.existing == null) {
      await cubit.add(holding);
    } else {
      await cubit.replace(holding);
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    await context.read<PortfolioCubit>().remove(widget.existing!.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final asset = assetById(_assetId)!;
    final unit = asset.isCurrency ? 'وحدة' : asset.unitAr;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.existing == null ? 'ضيف للمحفظة' : 'تعديل',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _assetId,
                decoration: const InputDecoration(labelText: 'النوع'),
                items: [
                  for (final a in assets)
                    DropdownMenuItem(
                      value: a.id,
                      child: Text(
                        '${a.nameAr}${a.isCurrency ? ' (${a.id})' : ''}',
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _assetId = v ?? _assetId),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _quantity,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [_decimal],
                decoration: InputDecoration(
                  labelText: 'الكمية',
                  suffixText: asset.unitAr,
                ),
                validator: _positive,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [_decimal],
                decoration: InputDecoration(
                  labelText: 'سعر الشراء لل$unit (اختياري)',
                  helperText: 'عشان نحسب مكسبك أو خسارتك',
                  suffixText: 'جنيه',
                ),
                validator: (v) => _positive(v, optional: true),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(LucideIcons.calendarDays, size: 18),
                label: Text(
                  _boughtOn == null
                      ? 'تاريخ الشراء (اختياري)'
                      : _day.format(_boughtOn!),
                ),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _boughtOn ?? DateTime.now(),
                    firstDate: DateTime(1980),
                    lastDate: DateTime.now(),
                  );
                  if (picked != null) setState(() => _boughtOn = picked);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _note,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'ملاحظة (اختياري)',
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(onPressed: _save, child: const Text('حفظ')),
              if (widget.existing != null)
                TextButton(
                  onPressed: _delete,
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  child: const Text('امسح'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
