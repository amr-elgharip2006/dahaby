import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../data/assets.dart';
import '../data/portfolio.dart';
import '../logic/portfolio_cubit.dart';
import '../logic/prices_cubit.dart';
import 'common.dart';

final _day = DateFormat('d/M/yyyy', 'en_US');

/// محفظتي: what the user owns, what it is worth today, and the profit.
class PortfolioScreen extends StatelessWidget {
  const PortfolioScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final holdings = context.watch<PortfolioCubit>().state;
    final snapshot = context.select((PricesCubit c) => c.state.snapshot);
    final valuation = PortfolioValuation(holdings, snapshot);

    return Scaffold(
      appBar: AppBar(title: const Text('محفظتي')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showHoldingSheet(context),
        icon: const Icon(Icons.add),
        label: const Text('ضيف'),
      ),
      body: holdings.isEmpty
          ? const _Empty()
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                _TotalCard(valuation: valuation),
                const SizedBox(height: 16),
                for (final kind in AssetKind.values)
                  if (valuation.items.any(
                    (x) => x.holding.asset?.kind == kind,
                  )) ...[
                    SectionCard(
                      title: kindNameAr(kind),
                      children: [
                        for (final x in valuation.items)
                          if (x.holding.asset?.kind == kind) _HoldingTile(x),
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

class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.valuation});

  final PortfolioValuation valuation;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final onCard = scheme.onPrimaryContainer;
    final profit = valuation.totalProfit;
    final pct = valuation.totalProfitPct;
    final byKind = valuation.valueByKind;
    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'قيمة محفظتك النهارده',
              style: text.titleMedium?.copyWith(color: onCard),
            ),
            const SizedBox(height: 8),
            Text(
              '${egpWhole(valuation.totalValue)} جنيه',
              style: text.displaySmall?.copyWith(
                color: onCard,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (profit != null) ...[
              const SizedBox(height: 6),
              Text(
                '${profit >= 0 ? 'مكسب' : 'خسارة'} ${signedEgp(profit)} جنيه'
                '${pct == null ? '' : ' (${signedPct(pct)})'}',
                textDirection: TextDirection.rtl,
                style: text.titleSmall?.copyWith(
                  color: profitColor(context, profit),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (byKind.length > 1) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final e in byKind.entries)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text('${kindNameAr(e.key)}: ${egpWhole(e.value)}'),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 6),
            Text(
              'محسوبة باللي التاجر أو البنك هيدفعه لو بعت النهارده.',
              style: text.bodySmall?.copyWith(color: onCard),
            ),
          ],
        ),
      ),
    );
  }
}

class _HoldingTile extends StatelessWidget {
  const _HoldingTile(this.item);

  final HoldingValue item;

  @override
  Widget build(BuildContext context) {
    final h = item.holding;
    final asset = h.asset!;
    final text = Theme.of(context).textTheme;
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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(asset.nameAr, style: text.bodyLarge),
                  Text(details, style: text.bodySmall),
                  if (h.note != null && h.note!.isNotEmpty)
                    Text(h.note!, style: text.bodySmall),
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
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (profit != null)
                  Text(
                    '${signedEgp(profit)} (${signedPct(item.profitPct ?? 0)})',
                    textDirection: TextDirection.ltr,
                    style: text.bodySmall?.copyWith(
                      color: profitColor(context, profit),
                    ),
                  ),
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
              Icons.account_balance_wallet_outlined,
              size: 56,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 16),
            const Text(
              'محفظتك فاضية.\nضيف الذهب أو الفضة أو العملات اللي عندك، '
              'أو قول للمساعد "عندي 10 جرام عيار 21".',
              textAlign: TextAlign.center,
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
    showDragHandle: true,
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
                decoration: const InputDecoration(
                  labelText: 'النوع',
                  border: OutlineInputBorder(),
                ),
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
                  border: const OutlineInputBorder(),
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
                  border: const OutlineInputBorder(),
                ),
                validator: (v) => _positive(v, optional: true),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.event),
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
                  border: OutlineInputBorder(),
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
