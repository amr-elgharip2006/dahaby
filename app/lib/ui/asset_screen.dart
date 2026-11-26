import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/assets.dart';
import '../data/history_point.dart';
import '../data/price_repository.dart';
import '../data/price_snapshot.dart';
import '../logic/history_cubit.dart';
import '../logic/prices_cubit.dart';
import 'asset_icon.dart';
import 'assistant_panel.dart';
import 'common.dart';
import 'theme.dart';

final _dayMonth = DateFormat('d/M', 'en_US');
final _axis = NumberFormat.compact(locale: 'en_US');

/// Opens the full page of one asset: price, bid/ask and its chart.
void openAsset(BuildContext context, String assetId) {
  final repository = context.read<PriceRepository>();
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider(
        create: (_) => HistoryCubit(repository, assetId: assetId)..load(),
        child: AssetScreen(assetId: assetId),
      ),
    ),
  );
}

/// One asset on its own page.
class AssetScreen extends StatelessWidget {
  const AssetScreen({super.key, required this.assetId});

  final String assetId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(assetById(assetId)?.nameAr ?? assetId)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
        children: [AssetDetail(assetId: assetId)],
      ),
    );
  }
}

/// الرسم: pick an asset and see its chart. Uses the app's [HistoryCubit].
class ChartScreen extends StatelessWidget {
  const ChartScreen({super.key});

  static const _choices = [
    'gold21',
    'gold24',
    'gold18',
    'goldPound',
    'USD',
    'EUR',
    'SAR',
    'silver999',
    'GBP',
    'AED',
    'KWD',
  ];

  @override
  Widget build(BuildContext context) {
    final selected = context.select((HistoryCubit c) => c.state.assetId);
    return Scaffold(
      appBar: AppBar(title: const Text('الرسم البياني')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final id in _choices)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      avatar: AssetIcon(id, size: 24),
                      label: Text(shortName(id)),
                      selected: selected == id,
                      onSelected: (_) =>
                          context.read<HistoryCubit>().load(assetId: id),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: AssetDetail(assetId: selected),
          ),
        ],
      ),
    );
  }
}

/// Price, today's move, bid/ask and the chart of one asset. Reads the
/// nearest [HistoryCubit] for the chart.
class AssetDetail extends StatelessWidget {
  const AssetDetail({super.key, required this.assetId});

  final String assetId;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final asset = assetById(assetId)!;
    final quote = context.select(
      (PricesCubit c) => c.state.snapshot?.quote(assetId),
    );
    final format = asset.isCurrency ? egp : price;
    final change = quote?.change;
    final unit = asset.isCurrency
        ? '1 ${asset.id}'
        : asset.unitAr == 'جنيه'
        ? 'القطعة'
        : 'الجرام';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            AssetIcon(assetId, size: 52),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    asset.nameAr,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'بالجنيه لـ$unit · ${kindNameAr(asset.kind)}',
                    style: text.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            AnimatedNumber(
              value: quote?.value,
              format: format,
              style: text.displaySmall?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.05,
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('جنيه', style: text.titleMedium),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            ChangeBadge(pct: quote?.changePct),
            const SizedBox(width: 8),
            if (change != null)
              Text(
                '${change >= 0 ? '+' : '-'}${format(change.abs())} النهارده',
                style: text.labelLarge?.copyWith(
                  color: MarketColors.of(context).forChange(change),
                  fontWeight: FontWeight.w700,
                  fontFeatures: tabular,
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        _QuoteGrid(quote: quote, asset: asset),
        const SizedBox(height: 16),
        const _HistoryCard(),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          icon: const Icon(LucideIcons.sparkles),
          label: Text('اسأل دهبي عن ${shortName(assetId)}'),
          onPressed: () => AssistantLauncher.open(
            context,
            ask: 'اشرحلي حركة ${asset.nameAr} في آخر شهر',
          ),
        ),
      ],
    );
  }
}

class _QuoteGrid extends StatelessWidget {
  const _QuoteGrid({required this.quote, required this.asset});

  final Quote? quote;
  final Asset asset;

  @override
  Widget build(BuildContext context) {
    final q = quote;
    final format = asset.isCurrency ? egp : price;
    final spread = q?.buy != null && q?.sell != null ? q!.buy! - q.sell! : null;
    final cells = [
      ('تشتري بـ', q?.buy, 'اللي تدفعه'),
      ('تبيع بـ', q?.sell, 'اللي تاخده'),
      (asset.isCurrency ? 'الرسمي' : 'العالمي', q?.ref, 'المرجع'),
      ('الفرق', spread, 'شراء − بيع'),
    ];
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 2.3,
      children: [
        for (final (label, value, hint) in cells)
          _Cell(label: label, value: format(value), hint: hint),
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.label, required this.value, required this.hint});

  final String label;
  final String value;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '$label  ·  $hint',
            style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            value,
            textDirection: TextDirection.ltr,
            style: text.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard();

  static const _ranges = [
    (7, 'أسبوع'),
    (30, 'شهر'),
    (90, '3 شهور'),
    (365, 'سنة'),
  ];

  @override
  Widget build(BuildContext context) {
    final state = context.watch<HistoryCubit>().state;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                for (final (days, label) in _ranges)
                  ButtonSegment(value: days, label: Text(label)),
              ],
              selected: {state.days},
              onSelectionChanged: (s) =>
                  context.read<HistoryCubit>().load(days: s.first),
            ),
            const SizedBox(height: 12),
            switch (state.status) {
              HistoryStatus.loading => const SizedBox(
                height: 240,
                child: Center(child: CircularProgressIndicator()),
              ),
              HistoryStatus.failed => SizedBox(
                height: 240,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('مش قادرين نجيب التاريخ دلوقتي.'),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: () => context.read<HistoryCubit>().load(),
                        child: const Text('حاول تاني'),
                      ),
                    ],
                  ),
                ),
              ),
              HistoryStatus.ready => _Chart(points: state.points),
            },
          ],
        ),
      ),
    );
  }
}

class _Chart extends StatelessWidget {
  const _Chart({required this.points});

  final List<HistoryPoint> points;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final colors = MarketColors.of(context);
    final spots = [
      for (var i = 0; i < points.length; i++)
        if (points[i].value != null) FlSpot(i.toDouble(), points[i].value!),
    ];
    if (spots.length < 2) {
      return const SizedBox(
        height: 200,
        child: Center(child: Text('مفيش بيانات كفاية للرسم لسه.')),
      );
    }
    final ys = spots.map((s) => s.y);
    final lo = ys.reduce((a, b) => a < b ? a : b);
    final hi = ys.reduce((a, b) => a > b ? a : b);
    final pad = hi == lo ? (hi.abs() * 0.01 + 1) : (hi - lo) * 0.12;
    final change = spots.last.y - spots.first.y;
    final pct = spots.first.y == 0 ? null : change / spots.first.y * 100;
    final color = colors.forChange(change);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 240,
          // Time runs left to right, as on every price chart.
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: LineChart(
              LineChartData(
                minY: lo - pad,
                maxY: hi + pad,
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    color: color,
                    barWidth: 2.4,
                    isCurved: true,
                    curveSmoothness: 0.18,
                    preventCurveOverShooting: true,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          color.withValues(alpha: 0.25),
                          color.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ],
                borderData: FlBorderData(show: false),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: scheme.outlineVariant,
                    strokeWidth: 1,
                    dashArray: [4, 4],
                  ),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  leftTitles: const AxisTitles(),
                  rightTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 44,
                      getTitlesWidget: (value, meta) {
                        if (value == meta.min || value == meta.max) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Text(
                            hi < 1000
                                ? value.toStringAsFixed(1)
                                : _axis.format(value),
                            style: text.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: (points.length / 4).ceilToDouble(),
                      reservedSize: 26,
                      getTitlesWidget: (value, meta) {
                        final i = value.round();
                        if (i != value || i < 0 || i >= points.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _dayMonth.format(points[i].date),
                            style: text.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => colors.panel,
                    getTooltipItems: (touched) => [
                      for (final s in touched)
                        LineTooltipItem(
                          '${_dayMonth.format(points[s.x.round()].date)}\n${egp(s.y)}',
                          const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _Stat(label: 'أعلى', value: price(hi)),
            _Stat(label: 'أقل', value: price(lo)),
            Expanded(
              child: Column(
                children: [
                  Text(
                    'في الفترة',
                    style: text.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  ChangeBadge(pct: pct, dense: true),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: text.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            textDirection: TextDirection.ltr,
            style: text.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
    );
  }
}
