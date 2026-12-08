import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/assets.dart';
import '../data/history_point.dart';
import '../data/price_repository.dart';
import '../data/price_snapshot.dart';
import '../logic/history_cubit.dart';
import '../logic/prices_cubit.dart';
import 'app_header.dart';
import 'alerts_sheet.dart';
import 'asset_icon.dart';
import 'assistant_panel.dart';
import 'common.dart';
import 'l10n.dart';
import 'market_history.dart';
import 'theme.dart';

final _dayMonth = DateFormat('d MMM', 'en_US');
final _dayMonthYear = DateFormat('d MMM yyyy', 'en_US');

/// Opens the full page of one asset: price, chart and history.
void openAsset(BuildContext context, String assetId) {
  final repository = context.read<PriceRepository>();
  Navigator.of(context).push(
    CupertinoPageRoute<void>(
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
      appBar: AppBar(
        title: Text(context.assetName(assetId)),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: context.t('نبهني على السعر', 'Price alert'),
            icon: const Icon(Icons.notifications_none_rounded),
            onPressed: () => showAlertsSheet(context, assetId),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [AssetDetail(assetId: assetId)],
      ),
    );
  }
}

/// الرسم: pick an asset and explore its price, now and back to 2016 for
/// the dollar. Uses the app's [HistoryCubit].
class ChartScreen extends StatelessWidget {
  const ChartScreen({super.key});

  static const choices = [
    'gold21',
    'USD',
    'gold24',
    'goldPound',
    'EUR',
    'SAR',
    'gold18',
    'silver999',
    'GBP',
    'AED',
    'KWD',
  ];

  @override
  Widget build(BuildContext context) {
    final selected = context.select((HistoryCubit c) => c.state.assetId);
    return Scaffold(
      appBar: DahabyHeader(
        title: context.t('الرسم البياني', 'Charts'),
        subtitle: context.t(
          'حركة الأسعار وتاريخ السوق',
          'Price moves and market history',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 130),
        children: [
          _AssetPicker(
            selected: selected,
            onPick: (id) {
              HapticFeedback.selectionClick();
              context.read<HistoryCubit>().load(assetId: id);
            },
          ),
          AssetDetail(key: ValueKey(selected), assetId: selected),
        ],
      ),
    );
  }
}

class _AssetPicker extends StatelessWidget {
  const _AssetPicker({required this.selected, required this.onPick});

  final String selected;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final snapshot = context.select((PricesCubit c) => c.state.snapshot);
    return SizedBox(
      height: 84,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
        itemCount: ChartScreen.choices.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final id = ChartScreen.choices[i];
          final on = id == selected;
          final pct = snapshot?.quote(id)?.changePct;
          return GestureDetector(
            key: Key('pick-$id'),
            onTap: () => onPick(id),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
              decoration: BoxDecoration(
                color: on ? scheme.onSurface : scheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  if (!on)
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                ],
              ),
              child: Row(
                children: [
                  AssetIcon(id, size: 38),
                  const SizedBox(width: 8),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        shortName(id, en: context.isEn),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: on ? scheme.surface : scheme.onSurface,
                        ),
                      ),
                      Text(
                        pct == null ? '—' : signedPct(pct),
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          fontFeatures: tabular,
                          color: MarketColors.of(context).forChange(pct),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The whole story of one asset: price (or the price on the day you touch on
/// the chart), the chart, the range, stats, today's quotes and history.
class AssetDetail extends StatefulWidget {
  const AssetDetail({super.key, required this.assetId});

  final String assetId;

  @override
  State<AssetDetail> createState() => _AssetDetailState();
}

class _AssetDetailState extends State<AssetDetail> {
  /// The point under the finger, while the user scrubs the chart.
  int? _touched;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final colors = MarketColors.of(context);
    final asset = assetById(widget.assetId)!;
    final quote = context.select(
      (PricesCubit c) => c.state.snapshot?.quote(widget.assetId),
    );
    final history = context.watch<HistoryCubit>().state;
    final ready =
        history.status == HistoryStatus.ready &&
        history.assetId == widget.assetId;
    final points = ready
        ? [
            for (final p in history.points)
              if (p.value != null) p,
          ]
        : const <HistoryPoint>[];
    final format = asset.isCurrency ? egp : price;

    // The headline: the touched day, or now.
    final touched = _touched != null && _touched! < points.length
        ? points[_touched!]
        : null;
    final shownValue = touched?.value ?? quote?.value;
    final first = points.isEmpty ? null : points.first.value;
    final periodChange = first == null || shownValue == null
        ? null
        : shownValue - first;
    final periodPct = periodChange == null || first == 0
        ? null
        : periodChange / first! * 100;
    final moveColor = colors.forChange(periodChange);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Headline.
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AssetIcon(widget.assetId, size: 30),
                  const SizedBox(width: 8),
                  Text(
                    context.assetName(widget.assetId),
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: AnimatedNumber(
                        value: shownValue,
                        format: format,
                        style: text.displayMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          height: 1.05,
                          letterSpacing: -1,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      context.pound,
                      style: text.titleMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  if (periodChange != null) ...[
                    Icon(
                      periodChange >= 0
                          ? LucideIcons.trendingUp
                          : LucideIcons.trendingDown,
                      size: 18,
                      color: moveColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${periodChange >= 0 ? '+' : '-'}${format(periodChange.abs())}  (${signedPct(periodPct ?? 0)})',
                      textDirection: TextDirection.ltr,
                      style: text.titleSmall?.copyWith(
                        color: moveColor,
                        fontWeight: FontWeight.w800,
                        fontFeatures: tabular,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      touched != null
                          ? _dayMonthYear.format(touched.date)
                          : _rangeLabel(context, history.days),
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Chart.
        Container(
          height: 250,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: switch (history.status) {
            _ when !ready && history.status != HistoryStatus.failed =>
              const Center(child: CupertinoActivityIndicator()),
            HistoryStatus.failed => Center(
              child: TextButton.icon(
                onPressed: () => context.read<HistoryCubit>().load(),
                icon: const Icon(LucideIcons.refreshCw, size: 18),
                label: Text(
                  context.t(
                    'مش قادرين نجيب التاريخ. حاول تاني',
                    "Couldn't load the history. Try again",
                  ),
                ),
              ),
            ),
            _ when points.length < 2 => Center(
              child: Text(
                context.t(
                  'مفيش بيانات كفاية للرسم لسه.',
                  'Not enough data to draw yet.',
                ),
              ),
            ),
            _ => _Chart(
              points: points,
              color: moveColor,
              onTouch: (i) {
                if (i != _touched) {
                  if (i != null) HapticFeedback.selectionClick();
                  setState(() => _touched = i);
                }
              },
            ),
          },
        ),

        // Range.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: _RangePicker(
            days: history.days,
            onPick: (d) {
              HapticFeedback.selectionClick();
              setState(() => _touched = null);
              context.read<HistoryCubit>().load(days: d);
            },
          ),
        ),
        if (HistoryCubit.isLong(history.days))
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text(
              asset.isCurrency
                  ? context.t(
                      'الفترات الطويلة بالسعر الرسمي، نقطة كل أسبوع.',
                      'Long ranges use the official rate, one point a week.',
                    )
                  : context.t(
                      'الفترات الطويلة بالسعر العالمي، نقطة كل أسبوع.',
                      'Long ranges use the world price, one point a week.',
                    ),
              textAlign: TextAlign.center,
              style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        const SizedBox(height: 18),

        // Stats for the range.
        if (points.length >= 2)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _Stats(points: points, format: format),
          ),
        const SizedBox(height: 12),

        // Today's quotes.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _QuoteGrid(quote: quote, asset: asset),
        ),

        // The pound against the dollar, back to 2016.
        if (widget.assetId == 'USD') ...[
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: PoundHistoryCard(today: quote?.ref ?? quote?.value),
          ),
        ],

        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            icon: const Icon(LucideIcons.sparkles),
            label: Text(
              context.t(
                'اسأل ليلى عن ${shortName(widget.assetId)}',
                'Ask Layla about ${shortName(widget.assetId, en: true)}',
              ),
            ),
            onPressed: () => AssistantLauncher.open(
              context,
              ask: context.t(
                'اشرحلي حركة ${asset.nameAr} في ${_rangeLabel(context, history.days)}',
                'Explain how ${asset.nameEn} moved over ${_rangeLabel(context, history.days)}',
              ),
            ),
          ),
        ),
      ],
    );
  }
}

String _rangeLabel(BuildContext context, int days) => switch (days) {
  7 => context.t('آخر أسبوع', 'the last week'),
  30 => context.t('آخر شهر', 'the last month'),
  90 => context.t('آخر 3 شهور', 'the last 3 months'),
  365 => context.t('آخر سنة', 'the last year'),
  _ => context.t('من مارس 2024', 'since March 2024'),
};

class _RangePicker extends StatelessWidget {
  const _RangePicker({required this.days, required this.onPick});

  final int days;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ranges = [
      (7, context.t('أسبوع', '1W')),
      (30, context.t('شهر', '1M')),
      (90, context.t('3 شهور', '3M')),
      (365, context.t('سنة', '1Y')),
      (HistoryCubit.allTime, context.t('الكل', 'All')),
    ];
    return Container(
      height: 42,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final (d, label) in ranges)
            Expanded(
              child: GestureDetector(
                key: Key('range-$d'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onPick(d),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: d == days
                        ? scheme.surfaceContainerLowest
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      if (d == days)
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
                      fontWeight: d == days ? FontWeight.w800 : FontWeight.w600,
                      fontSize: 13,
                      color: d == days
                          ? scheme.onSurface
                          : scheme.onSurfaceVariant,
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

class _Chart extends StatelessWidget {
  const _Chart({
    required this.points,
    required this.color,
    required this.onTouch,
  });

  final List<HistoryPoint> points;
  final Color color;
  final ValueChanged<int?> onTouch;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final spots = [
      for (var i = 0; i < points.length; i++)
        FlSpot(i.toDouble(), points[i].value!),
    ];
    final ys = spots.map((s) => s.y);
    final lo = ys.reduce((a, b) => a < b ? a : b);
    final hi = ys.reduce((a, b) => a > b ? a : b);
    final pad = hi == lo ? (hi.abs() * 0.01 + 1) : (hi - lo) * 0.14;

    return Directionality(
      // Time runs left to right, as on every price chart.
      textDirection: TextDirection.ltr,
      child: LineChart(
        duration: const Duration(milliseconds: 350),
        LineChartData(
          minY: lo - pad,
          maxY: hi + pad,
          clipData: const FlClipData.all(),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              color: color,
              barWidth: 2.6,
              isCurved: true,
              curveSmoothness: 0.2,
              preventCurveOverShooting: true,
              dotData: FlDotData(
                show: true,
                checkToShowDot: (s, _) => s.x == spots.last.x,
                getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                  radius: 4.5,
                  color: color,
                  strokeWidth: 3,
                  strokeColor: scheme.surface,
                ),
              ),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    color.withValues(alpha: 0.28),
                    color.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ],
          // A faint line at the starting price.
          extraLinesData: ExtraLinesData(
            horizontalLines: [
              HorizontalLine(
                y: spots.first.y,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                strokeWidth: 1,
                dashArray: [3, 5],
              ),
            ],
          ),
          borderData: FlBorderData(show: false),
          gridData: const FlGridData(show: false),
          titlesData: const FlTitlesData(show: false),
          lineTouchData: LineTouchData(
            handleBuiltInTouches: true,
            touchCallback: (event, response) {
              if (!event.isInterestedForInteractions ||
                  response?.lineBarSpots == null ||
                  response!.lineBarSpots!.isEmpty) {
                onTouch(null);
                return;
              }
              onTouch(response.lineBarSpots!.first.x.round());
            },
            getTouchedSpotIndicator: (bar, indexes) => [
              for (final _ in indexes)
                TouchedSpotIndicatorData(
                  FlLine(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                    strokeWidth: 1.2,
                  ),
                  FlDotData(
                    getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                      radius: 6,
                      color: color,
                      strokeWidth: 3,
                      strokeColor: scheme.surface,
                    ),
                  ),
                ),
            ],
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => Colors.transparent,
              getTooltipItems: (spots) => [
                for (final s in spots)
                  LineTooltipItem(
                    _dayMonth.format(points[s.x.round()].date),
                    TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.points, required this.format});

  final List<HistoryPoint> points;
  final String Function(double?) format;

  @override
  Widget build(BuildContext context) {
    final values = [for (final p in points) p.value!];
    final hi = values.reduce((a, b) => a > b ? a : b);
    final lo = values.reduce((a, b) => a < b ? a : b);
    final avg = values.reduce((a, b) => a + b) / values.length;
    final hiDay = points[values.indexOf(hi)].date;
    final loDay = points[values.indexOf(lo)].date;
    final swing = lo == 0 ? null : (hi - lo) / lo * 100;
    final cells = [
      (
        LucideIcons.arrowUpToLine,
        context.t('أعلى سعر', 'High'),
        format(hi),
        _dayMonth.format(hiDay),
      ),
      (
        LucideIcons.arrowDownToLine,
        context.t('أقل سعر', 'Low'),
        format(lo),
        _dayMonth.format(loDay),
      ),
      (
        LucideIcons.equal,
        context.t('المتوسط', 'Average'),
        format(avg),
        context.t('${points.length} نقطة', '${points.length} points'),
      ),
      (
        LucideIcons.activity,
        context.t('مدى الحركة', 'Swing'),
        swing == null ? '—' : '${swing.toStringAsFixed(1)}%',
        context.t('من الأقل للأعلى', 'low to high'),
      ),
    ];
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 2.05,
      children: [
        for (final (icon, label, value, hint) in cells)
          _Tile(icon: icon, label: label, value: value, hint: hint),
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
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 4, bottom: 8),
          child: Text(
            context.t('الأسعار دلوقتي', 'Prices now'),
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.05,
          children: [
            _Tile(
              icon: LucideIcons.shoppingCart,
              label: context.t('تشتري بـ', 'You buy at'),
              value: format(q?.buy),
              hint: context.t('اللي تدفعه', 'what you pay'),
            ),
            _Tile(
              icon: LucideIcons.handCoins,
              label: context.t('تبيع بـ', 'You sell at'),
              value: format(q?.sell),
              hint: context.t('اللي تاخده', 'what you get'),
            ),
            _Tile(
              icon: LucideIcons.globe,
              label: asset.isCurrency
                  ? context.t('الرسمي', 'Official')
                  : context.t('العالمي', 'World'),
              value: format(q?.ref),
              hint: context.t('المرجع', 'reference'),
            ),
            _Tile(
              icon: LucideIcons.arrowLeftRight,
              label: context.t('الفرق', 'Spread'),
              value: format(spread),
              hint: context.t('شراء − بيع', 'buy − sell'),
            ),
          ],
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.label,
    required this.value,
    required this.hint,
  });

  final IconData icon;
  final String label;
  final String value;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: scheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              textDirection: TextDirection.ltr,
              style: text.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                fontFeatures: tabular,
              ),
            ),
          ),
          Text(
            hint,
            style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
