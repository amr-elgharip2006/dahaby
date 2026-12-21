import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/assets.dart';
import '../data/portfolio.dart';
import '../data/history_point.dart';
import '../data/price_repository.dart';
import '../data/price_snapshot.dart';
import '../logic/portfolio_cubit.dart';
import '../logic/prices_cubit.dart';
import '../data/assistant_repository.dart';
import '../data/lang.dart';
import 'app_header.dart';
import 'asset_icon.dart';
import 'assistant_avatar.dart';
import 'common.dart';
import 'l10n.dart';
import 'theme.dart';

final _day = DateFormat('d/M/yyyy', 'en_US');

double? todayChange(PortfolioValuation valuation, PriceSnapshot? snapshot) {
  double? sum;
  for (final x in valuation.items) {
    final c = snapshot?.quote(x.holding.assetId)?.change;
    if (c == null) continue;
    sum = (sum ?? 0) + c * x.holding.quantity;
  }
  return sum;
}

class PortfolioScreen extends StatelessWidget {
  const PortfolioScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final holdings = context.watch<PortfolioCubit>().state;
    final snapshot = context.select((PricesCubit c) => c.state.snapshot);
    final valuation = PortfolioValuation(holdings, snapshot);

    return Scaffold(
      appBar: DahabyHeader(
        title: context.t('محفظتي', 'Portfolio'),
        subtitle: context.t(
          'اللي عندك وقيمته النهارده',
          'What you own, valued today',
        ),
        actions: [
          IconButton.filled(
            key: const Key('add-holding'),
            tooltip: context.t('ضيف', 'Add'),
            onPressed: () {
              HapticFeedback.lightImpact();
              showHoldingSheet(context);
            },
            icon: const Icon(LucideIcons.plus, size: 20),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: holdings.isEmpty
          ? const _Empty()
          : _HoldingsList(valuation: valuation, snapshot: snapshot),
    );
  }
}

class _HoldingsList extends StatelessWidget {
  const _HoldingsList({
    super.key,
    required this.valuation,
    required this.snapshot,
  });

  final PortfolioValuation valuation;
  final PriceSnapshot? snapshot;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 130),
      children: [
        _TotalCard(
          valuation: valuation,
          today: todayChange(valuation, snapshot),
        ),
        const SizedBox(height: 14),
        const _AnalysisCard(),
        const SizedBox(height: 18),
        for (final kind in AssetKind.values)
          if (valuation.items.any((x) => x.holding.asset?.kind == kind)) ...[
            _KindHeader(kind: kind, value: valuation.valueByKind[kind]),
            for (final x in valuation.items)
              if (x.holding.asset?.kind == kind)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _HoldingCard(
                    x,
                    snapshot?.quote(x.holding.assetId)?.changePct,
                  ),
                ),
            const SizedBox(height: 8),
          ],
        if (valuation.hasUnpriced)
          Text(
            context.t(
              'فيه حاجات مالهاش سعر دلوقتي ومش محسوبة في الإجمالي.',
              'Some holdings have no price right now and are left out of the total.',
            ),
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
      ],
    );
  }
}

class _KindHeader extends StatelessWidget {
  const _KindHeader({super.key, required this.kind, required this.value});

  final AssetKind kind;
  final double? value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(4, 0, 4, 8),
      child: Row(
        children: [
          Text(
            context.kindName(kind),
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const Spacer(),
          Text(
            '${egpWhole(value)} ${context.pound}',
            style: text.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: tabular,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({super.key, required this.valuation, required this.today});

  final PortfolioValuation valuation;
  final double? today;

  static const _muted = Color(0xFFB9C2D3);

  static const _kindColors = {
    AssetKind.gold: Color(0xFFF2C94C),
    AssetKind.silver: Color(0xFFC9D1DC),
    AssetKind.currency: Color(0xFF6EA8FF),
  };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final byKind = valuation.valueByKind;
    final total = valuation.totalValue;
    final t = today;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF1C2433), Color(0xFF0E131C)],
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.t('قيمة محفظتك النهارده', 'Your portfolio today'),
            style: text.titleSmall?.copyWith(color: _muted),
          ),
          const SizedBox(height: 4),
          _TotalValue(total: total),
          const SizedBox(height: 14),
          _TotalFigures(
            today: t,
            todayPct: t == null || total - t == 0
                ? null
                : t / (total - t) * 100,
            profit: valuation.totalProfit,
            profitPct: valuation.totalProfitPct,
          ),
          if (byKind.isNotEmpty && total > 0) ...[
            const SizedBox(height: 16),
            _KindSplit(byKind: byKind, total: total),
          ],
          const SizedBox(height: 10),
          Text(
            context.t(
              'محسوبة باللي التاجر أو البنك هيدفعه لو بعت النهارده.',
              'Valued at what a dealer or bank would pay if you sold today.',
            ),
            style: text.labelSmall?.copyWith(color: _muted),
          ),
        ],
      ),
    );
  }
}

class _TotalValue extends StatelessWidget {
  const _TotalValue({super.key, required this.total});

  final double total;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: AnimatedNumber(
              value: total,
              format: egpWhole,
              style: text.displaySmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            context.pound,
            style: text.titleMedium?.copyWith(color: _TotalCard._muted),
          ),
        ),
      ],
    );
  }
}

class _TotalFigures extends StatelessWidget {
  const _TotalFigures({
    super.key,
    required this.today,
    required this.todayPct,
    required this.profit,
    required this.profitPct,
  });

  final double? today;
  final double? todayPct;
  final double? profit;
  final double? profitPct;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _Figure(
            label: context.t('النهارده', 'Today'),
            value: today,
            pct: todayPct,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _Figure(
            label: context.t('مكسبك من الأول', 'Total profit'),
            value: profit,
            pct: profitPct,
          ),
        ),
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({
    super.key,
    required this.label,
    required this.value,
    required this.pct,
  });

  final String label;
  final double? value;
  final double? pct;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const muted = _TotalCard._muted;
    final v = value;
    final p = pct;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.labelMedium?.copyWith(color: muted)),
          const SizedBox(height: 2),
          Text(
            v == null
                ? '—'
                : '${signedEgp(v)}${p == null ? '' : '  ${signedPct(p)}'}',
            textDirection: TextDirection.ltr,
            style: text.titleSmall?.copyWith(
              color: v == null ? muted : MarketColors.of(context).forChange(v),
              fontWeight: FontWeight.w800,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
    );
  }
}

class _KindSplit extends StatelessWidget {
  const _KindSplit({super.key, required this.byKind, required this.total});

  final Map<AssetKind, double> byKind;
  final double total;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const colors = _TotalCard._kindColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 8,
            child: Row(
              children: [
                for (final e in byKind.entries)
                  Expanded(
                    flex: (e.value / total * 1000).round().clamp(1, 1000),
                    child: Container(color: colors[e.key]),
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
                      color: colors[e.key],
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${context.kindName(e.key)} ${(e.value / total * 100).round()}%',
                    style: text.labelMedium?.copyWith(color: _TotalCard._muted),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _AnalysisCard extends StatefulWidget {
  const _AnalysisCard({super.key});

  @override
  State<_AnalysisCard> createState() => _AnalysisCardState();
}

class _AnalysisCardState extends State<_AnalysisCard> {
  bool _busy = false;
  String? _text;
  String? _error;

  Future<void> _run() async {
    HapticFeedback.mediumImpact();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final reply = await context.read<AssistantRepository>().analysis(
        context.read<PortfolioCubit>().state,
      );
      if (mounted) setState(() => _text = reply.text);
    } on AssistantException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return AnimatedSize(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
            colors: [
              Brand.gold.withValues(alpha: 0.16),
              const Color(0xFF8B5CF6).withValues(alpha: 0.10),
            ],
          ),
          border: Border.all(color: Brand.gold.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _AnalysisHeader(),
            if (_text != null) ...[
              const SizedBox(height: 12),
              SelectableText(
                _text!,
                style: text.bodyMedium?.copyWith(height: 1.6),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: text.bodySmall?.copyWith(color: scheme.error),
              ),
            ],
            const SizedBox(height: 12),
            _AnalyseButton(
              busy: _busy,
              hasResult: _text != null,
              onPressed: _run,
            ),
            const SizedBox(height: 6),
            Text(
              context.t(
                'ده تحليل للأرقام وسيناريوهات، مش توقع ولا نصيحة بالشراء أو البيع.',
                'Numbers and scenarios only, not a forecast or advice to buy or sell.',
              ),
              textAlign: TextAlign.center,
              style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnalysisHeader extends StatelessWidget {
  const _AnalysisHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        const AssistantMascot(size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.t(
                  'تحليل ليلى لمحفظتك',
                  "Layla's look at your portfolio",
                ),
                style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              Text(
                context.t(
                  'نقطة التعادل لكل أصل، وسيناريوهات لو السعر اتحرك',
                  'Break-even for each holding, and what-if scenarios',
                ),
                style: text.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AnalyseButton extends StatelessWidget {
  const _AnalyseButton({
    super.key,
    required this.busy,
    required this.hasResult,
    required this.onPressed,
  });

  final bool busy;
  final bool hasResult;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FilledButton.icon(
      key: const Key('analyze'),
      style: FilledButton.styleFrom(
        backgroundColor: scheme.onSurface,
        foregroundColor: scheme.surface,
        minimumSize: const Size.fromHeight(46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: busy ? null : onPressed,
      icon: busy
          ? const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(LucideIcons.sparkles, size: 18),
      label: Text(
        busy
            ? context.t('بيحلل...', 'Analysing...')
            : !hasResult
            ? context.t('حلل محفظتي', 'Analyse my portfolio')
            : context.t('حلل تاني', 'Analyse again'),
      ),
    );
  }
}

class _HoldingCard extends StatelessWidget {
  const _HoldingCard(this.item, this.todayPct, {super.key});

  final HoldingValue item;
  final double? todayPct;

  @override
  Widget build(BuildContext context) {
    final h = item.holding;
    final asset = h.asset!;
    final scheme = Theme.of(context).colorScheme;
    final details = [
      '${quantity(h.quantity)} ${context.unitName(asset)}',
      if (h.buyPriceEgp != null)
        context.t(
          'اشتريت بـ ${egp(h.buyPriceEgp)}',
          'Bought at ${egp(h.buyPriceEgp)}',
        ),
      if (h.boughtOn != null) _day.format(h.boughtOn!),
    ].join(' · ');

    final unit = item.unitValue;
    final paid = h.buyPriceEgp;
    final breakEven = unit == null || paid == null || unit == 0
        ? null
        : (paid - unit) / unit * 100;

    return Material(
      color: scheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showHoldingSheet(context, existing: h),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Row(
                children: [
                  AssetIcon(asset.id, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _HoldingTitle(
                      assetId: asset.id,
                      details: details,
                      note: h.note,
                    ),
                  ),
                  _HoldingWorth(item: item, todayPct: todayPct),
                ],
              ),
              if (breakEven != null) ...[
                const SizedBox(height: 10),
                _BreakEvenNote(breakEven: breakEven, paid: paid),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _HoldingTitle extends StatelessWidget {
  const _HoldingTitle({
    super.key,
    required this.assetId,
    required this.details,
    required this.note,
  });

  final String assetId;
  final String details;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final note = this.note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.assetName(assetId),
          style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        Text(
          details,
          style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        if (note != null && note.isNotEmpty)
          Text(
            note,
            style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
      ],
    );
  }
}

class _HoldingWorth extends StatelessWidget {
  const _HoldingWorth({super.key, required this.item, required this.todayPct});

  final HoldingValue item;
  final double? todayPct;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final profit = item.profit;
    return Column(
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
    );
  }
}

class _BreakEvenNote extends StatelessWidget {
  const _BreakEvenNote({
    super.key,
    required this.breakEven,
    required this.paid,
  });

  final double breakEven;
  final double? paid;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = MarketColors.of(context);
    final above = breakEven <= 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: (above ? colors.gain : colors.loss).withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            above ? LucideIcons.circleCheck : LucideIcons.target,
            size: 15,
            color: above ? colors.gain : colors.loss,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              above
                  ? context.t(
                      'فوق سعر شرائك بـ ${(-breakEven).toStringAsFixed(1)}%',
                      '${(-breakEven).toStringAsFixed(1)}% above what you paid',
                    )
                  : context.t(
                      'محتاج يطلع ${breakEven.toStringAsFixed(1)}% (لـ ${egp(paid)}) عشان ترجع لرأس مالك',
                      'Needs to rise ${breakEven.toStringAsFixed(1)}% (to ${egp(paid)}) to break even',
                    ),
              style: text.labelMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Brand.gold.withValues(alpha: 0.14),
              ),
              child: const Icon(
                LucideIcons.wallet,
                size: 44,
                color: Brand.gold,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              context.t('محفظتك فاضية', 'Your portfolio is empty'),
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              context.t(
                'ضيف الذهب أو الفضة أو العملات اللي عندك، أو قول للمساعد "عندي 10 جرام عيار 21".',
                'Add the gold, silver or currency you own, or tell the assistant "I have 10 g of 21K".',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, height: 1.5),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () => showHoldingSheet(context),
              icon: const Icon(LucideIcons.plus, size: 18),
              label: Text(context.t('ضيف أول حاجة', 'Add your first holding')),
            ),
          ],
        ),
      ),
    );
  }
}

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
  const _HoldingForm({super.key, this.existing});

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
  late bool _total = widget.existing == null;
  bool _autoFilled = false;
  bool _lookingUp = false;
  String? _priceNote;

  @override
  void initState() {
    super.initState();
    _quantity.addListener(_refresh);
    _price.addListener(_refresh);
  }

  void _refresh() => setState(() {});

  double? get _amount => double.tryParse(_quantity.text.trim());

  double? get _unitPrice {
    final entered = double.tryParse(_price.text.trim());
    if (entered == null) return null;
    if (!_total) return entered;
    final amount = _amount;
    return amount == null || amount <= 0 ? null : entered / amount;
  }

  void _setMode(bool total) {
    final unit = _unitPrice;
    final amount = _amount;
    setState(() {
      _total = total;
      if (unit != null && amount != null) {
        _price.text = _plain(total ? unit * amount : unit);
      }
    });
  }

  static String _plain(double v) =>
      v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  Future<void> _pickDate(DateTime day) async {
    setState(() {
      _boughtOn = day;
      _priceNote = null;
    });
    if (_price.text.trim().isNotEmpty && !_autoFilled) return;
    setState(() => _lookingUp = true);
    HistoryPoint? point;
    try {
      point = await context.read<PriceRepository>().priceOn(_assetId, day);
    } catch (_) {
      point = null;
    }
    if (!mounted) return;
    final unit = point?.buy ?? point?.value;
    final amount = _amount;
    setState(() {
      _lookingUp = false;
      if (unit == null) {
        _priceNote = AppLang.t(
          'مفيش سعر متسجل لليوم ده، اكتبه إنت',
          'No saved price for that day, type it in',
        );
        return;
      }
      _autoFilled = true;
      _price.text = _plain(_total && amount != null ? unit * amount : unit);
      if (_total && amount == null) _total = false;
      _priceNote = AppLang.t(
        'اتحط سعر يوم ${_day.format(point!.date)} لوحده، تقدر تغيّره',
        'Filled with the price on ${_day.format(point.date)}, you can change it',
      );
    });
  }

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
    return n == null || n <= 0
        ? AppLang.t('اكتب رقم أكبر من صفر', 'Enter a number above zero')
        : null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final cubit = context.read<PortfolioCubit>();
    final price = _unitPrice;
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
    final unit = asset.isCurrency
        ? context.t('الوحدة', 'unit')
        : context.unitName(asset);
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
                widget.existing == null
                    ? context.t('ضيف للمحفظة', 'Add to portfolio')
                    : context.t('تعديل', 'Edit'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              _AssetDropdown(
                assetId: _assetId,
                onChanged: (v) => setState(() => _assetId = v ?? _assetId),
              ),
              const SizedBox(height: 12),
              _NumberField(
                controller: _quantity,
                label: context.t('الكمية', 'Amount'),
                suffix: context.unitName(asset),
                validator: _positive,
              ),
              const SizedBox(height: 12),
              _PurchaseDateButton(
                date: _boughtOn,
                busy: _lookingUp,
                onPicked: _pickDate,
              ),
              const SizedBox(height: 12),
              _PriceModeToggle(total: _total, unit: unit, onChanged: _setMode),
              const SizedBox(height: 8),
              _BuyPriceField(
                controller: _price,
                unit: unit,
                total: _total,
                note: _priceNote,
                validator: (v) => _positive(v, optional: true),
                onTyped: () => _autoFilled = false,
              ),
              _CostPreview(unitPrice: _unitPrice, amount: _amount, unit: unit),
              const SizedBox(height: 12),
              _NoteField(controller: _note),
              const SizedBox(height: 8),
              _FormButtons(
                onSave: _save,
                onDelete: widget.existing == null ? null : _delete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FormButtons extends StatelessWidget {
  const _FormButtons({super.key, required this.onSave, this.onDelete});

  final VoidCallback onSave;

  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final onDelete = this.onDelete;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(onPressed: onSave, child: Text(context.t('حفظ', 'Save'))),
        if (onDelete != null)
          TextButton(
            onPressed: onDelete,
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: Text(context.t('امسح', 'Delete')),
          ),
      ],
    );
  }
}

class _NoteField extends StatelessWidget {
  const _NoteField({super.key, required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      maxLength: 200,
      decoration: InputDecoration(
        labelText: context.t('ملاحظة (اختياري)', 'Note (optional)'),
      ),
    );
  }
}

class _BuyPriceField extends StatelessWidget {
  const _BuyPriceField({
    super.key,
    required this.controller,
    required this.unit,
    required this.total,
    required this.validator,
    required this.onTyped,
    this.note,
  });

  final TextEditingController controller;
  final String unit;
  final bool total;
  final String? note;
  final FormFieldValidator<String> validator;
  final VoidCallback onTyped;

  @override
  Widget build(BuildContext context) {
    return _NumberField(
      key: const Key('buy-price'),
      controller: controller,
      label: total
          ? context.t('دفعت كام كله؟ (اختياري)', 'Total you paid (optional)')
          : context.t(
              'سعر الشراء لل$unit (اختياري)',
              'Buy price per $unit (optional)',
            ),
      helper:
          note ??
          context.t(
            'عشان نحسب مكسبك أو خسارتك',
            'So we can work out your profit or loss',
          ),
      suffix: context.pound,
      validator: validator,
      onChanged: (_) => onTyped(),
    );
  }
}

class _PriceModeToggle extends StatelessWidget {
  const _PriceModeToggle({
    super.key,
    required this.total,
    required this.unit,
    required this.onChanged,
  });

  final bool total;
  final String unit;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<bool>(
      showSelectedIcon: false,
      segments: [
        ButtonSegment(
          value: true,
          label: Text(context.t('المبلغ كله', 'Total paid')),
        ),
        ButtonSegment(
          value: false,
          label: Text(context.t('سعر ال$unit', 'Per $unit')),
        ),
      ],
      selected: {total},
      onSelectionChanged: (v) => onChanged(v.first),
    );
  }
}

class _CostPreview extends StatelessWidget {
  const _CostPreview({
    super.key,
    required this.unitPrice,
    required this.amount,
    required this.unit,
  });

  final double? unitPrice;
  final double? amount;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final unitPrice = this.unitPrice;
    final amount = this.amount;
    if (unitPrice == null || amount == null || amount <= 0) {
      return const SizedBox(height: 4);
    }
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 12, top: 6),
      child: Text(
        context.t(
          'يعني ال$unit بـ ${egp(unitPrice)} ${context.pound} · الإجمالي ${egp(unitPrice * amount)} ${context.pound}',
          '${egp(unitPrice)} ${context.pound} per $unit · ${egp(unitPrice * amount)} ${context.pound} in total',
        ),
        key: const Key('cost-preview'),
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    super.key,
    required this.controller,
    required this.label,
    required this.suffix,
    required this.validator,
    this.helper,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final String suffix;
  final String? helper;
  final FormFieldValidator<String> validator;
  final ValueChanged<String>? onChanged;

  static final _decimal = FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'));

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [_decimal],
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        suffixText: suffix,
        helperMaxLines: 2,
      ),
      validator: validator,
      onChanged: onChanged,
    );
  }
}

class _AssetDropdown extends StatelessWidget {
  const _AssetDropdown({
    super.key,
    required this.assetId,
    required this.onChanged,
  });

  final String assetId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: assetId,
      decoration: InputDecoration(labelText: context.t('النوع', 'Type')),
      items: [
        for (final a in assets)
          DropdownMenuItem(
            value: a.id,
            child: Text(
              '${context.assetName(a.id)}${a.isCurrency ? ' (${a.id})' : ''}',
            ),
          ),
      ],
      onChanged: onChanged,
    );
  }
}

class _PurchaseDateButton extends StatelessWidget {
  const _PurchaseDateButton({
    super.key,
    required this.date,
    required this.onPicked,
    this.busy = false,
  });

  final DateTime? date;
  final ValueChanged<DateTime> onPicked;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final date = this.date;
    return OutlinedButton.icon(
      icon: busy
          ? const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(LucideIcons.calendarDays, size: 18),
      label: Text(
        date == null
            ? context.t('تاريخ الشراء (اختياري)', 'Purchase date (optional)')
            : _day.format(date),
      ),
      onPressed: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: date ?? DateTime.now(),
          firstDate: DateTime(1980),
          lastDate: DateTime.now(),
        );
        if (picked != null) onPicked(picked);
      },
    );
  }
}
