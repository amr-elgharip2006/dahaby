import 'package:fl_chart/fl_chart.dart';
import 'package:go_router/go_router.dart';
import '../router.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/assets.dart';
import '../data/history_point.dart';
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

/// Opens the full page of one asset: price, chart and history. The asset id
/// goes in the address (`/asset/gold21`), see `router.dart`.
void openAsset(BuildContext context, String assetId) {
  context.push(AppRoutes.asset(assetId));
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
  const _AssetPicker({super.key, required this.selected, required this.onPick});

  final String selected;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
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
          return _AssetPickerChip(
            assetId: id,
            selected: id == selected,
            changePct: snapshot?.quote(id)?.changePct,
            onTap: () => onPick(id),
          );
        },
      ),
    );
  }
}

/// One asset in the picker row: icon, short name and today's change.
class _AssetPickerChip extends StatelessWidget {
  const _AssetPickerChip({
    super.key,
    required this.assetId,
    required this.selected,
    required this.changePct,
    required this.onTap,
  });

  final String assetId;
  final bool selected;
  final double? changePct;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pct = changePct;
    return GestureDetector(
      key: Key('pick-$assetId'),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
        decoration: BoxDecoration(
          color: selected ? scheme.onSurface : scheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            if (!selected)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
          ],
        ),
        child: Row(
          children: [
            AssetIcon(assetId, size: 38),
            const SizedBox(width: 8),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  shortName(assetId, en: context.isEn),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: selected ? scheme.surface : scheme.onSurface,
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

  void _onTouch(int? i) {
    if (i != _touched) {
      if (i != null) HapticFeedback.selectionClick();
      setState(() => _touched = i);
    }
  }

  void _onPickRange(int days) {
    HapticFeedback.selectionClick();
    setState(() => _touched = null);
    context.read<HistoryCubit>().load(days: days);
  }

  /// The points that have a price, once this asset's history is in.
  List<HistoryPoint> _pricedPoints(HistoryState history, bool ready) => ready
      ? [
          for (final p in history.points)
            if (p.value != null) p,
        ]
      : const <HistoryPoint>[];

  @override
  Widget build(BuildContext context) {
    final asset = assetById(widget.assetId)!;
    final quote = context.select(
      (PricesCubit c) => c.state.snapshot?.quote(widget.assetId),
    );
    final history = context.watch<HistoryCubit>().state;
    final ready =
        history.status == HistoryStatus.ready &&
        history.assetId == widget.assetId;
    final points = _pricedPoints(history, ready);
    final format = asset.isCurrency ? egp : price;

    // The headline: the touched day, or now.
    final touched = _touched != null && _touched! < points.length
        ? points[_touched!]
        : null;
    final shownValue = touched?.value ?? quote?.value;
    final first = points.isEmpty ? null : points.first.value;
    final (periodChange, periodPct) = _moveFrom(first, shownValue);
    final moveColor = MarketColors.of(context).forChange(periodChange);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Headline(
          assetId: widget.assetId,
          value: shownValue,
          format: format,
          change: periodChange,
          changePct: periodPct,
          color: moveColor,
          caption: touched != null
              ? _dayMonthYear.format(touched.date)
              : _rangeLabel(context, history.days),
        ),
        const SizedBox(height: 10),
        _ChartArea(
          status: history.status,
          ready: ready,
          points: points,
          color: moveColor,
          onTouch: _onTouch,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: _RangePicker(days: history.days, onPick: _onPickRange),
        ),
        if (HistoryCubit.isLong(history.days))
          _LongRangeNote(isCurrency: asset.isCurrency),
        const SizedBox(height: 18),
        _AssetFacts(
          asset: asset,
          quote: quote,
          points: points,
          format: format,
          days: history.days,
        ),
      ],
    );
  }
}

/// Everything under the chart: range stats, today's quotes, the pound's
/// history for the dollar, and a button to ask Layla.
class _AssetFacts extends StatelessWidget {
  const _AssetFacts({
    super.key,
    required this.asset,
    required this.quote,
    required this.points,
    required this.format,
    required this.days,
  });

  final Asset asset;
  final Quote? quote;
  final List<HistoryPoint> points;
  final String Function(double?) format;
  final int days;

  @override
  Widget build(BuildContext context) {
    final quote = this.quote;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (points.length >= 2)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _Stats(points: points, format: format),
          ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _QuoteGrid(quote: quote, asset: asset),
        ),
        // The pound against the dollar, back to 2016.
        if (asset.id == 'USD') ...[
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: PoundHistoryCard(today: quote?.ref ?? quote?.value),
          ),
        ],
        const SizedBox(height: 16),
        _AskLaylaButton(asset: asset, days: days),
      ],
    );
  }
}

/// The asset's name, the shown price, and how much it moved over the range.
class _Headline extends StatelessWidget {
  const _Headline({
    super.key,
    required this.assetId,
    required this.value,
    required this.format,
    required this.change,
    required this.changePct,
    required this.color,
    required this.caption,
  });

  final String assetId;
  final double? value;
  final String Function(double?) format;
  final double? change;
  final double? changePct;
  final Color color;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AssetIcon(assetId, size: 30),
              const SizedBox(width: 8),
              Text(
                context.assetName(assetId),
                style: text.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _HeadlinePrice(value: value, format: format),
          const SizedBox(height: 2),
          _HeadlineMove(
            change: change,
            changePct: changePct,
            format: format,
            color: color,
            caption: caption,
          ),
        ],
      ),
    );
  }
}

/// The big price number with the pound sign after it.
class _HeadlinePrice extends StatelessWidget {
  const _HeadlinePrice({super.key, required this.value, required this.format});

  final double? value;
  final String Function(double?) format;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: AnimatedNumber(
              value: value,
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
            style: text.titleMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

/// The move over the range, and the day or range it covers.
class _HeadlineMove extends StatelessWidget {
  const _HeadlineMove({
    super.key,
    required this.change,
    required this.changePct,
    required this.format,
    required this.color,
    required this.caption,
  });

  final double? change;
  final double? changePct;
  final String Function(double?) format;
  final Color color;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final change = this.change;
    return Row(
      children: [
        if (change != null) ...[
          Icon(
            change >= 0 ? LucideIcons.trendingUp : LucideIcons.trendingDown,
            size: 18,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            '${change >= 0 ? '+' : '-'}${format(change.abs())}  (${signedPct(changePct ?? 0)})',
            textDirection: TextDirection.ltr,
            style: text.titleSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
              fontFeatures: tabular,
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            caption,
            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

/// The chart, or a spinner, a retry button or a "not enough data" line.
class _ChartArea extends StatelessWidget {
  const _ChartArea({
    super.key,
    required this.status,
    required this.ready,
    required this.points,
    required this.color,
    required this.onTouch,
  });

  final HistoryStatus status;
  final bool ready;
  final List<HistoryPoint> points;
  final Color color;
  final ValueChanged<int?> onTouch;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 250,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: switch (status) {
        _ when !ready && status != HistoryStatus.failed => const Center(
          child: CupertinoActivityIndicator(),
        ),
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
        _ => _Chart(points: points, color: color, onTouch: onTouch),
      },
    );
  }
}

/// Says where long ranges get their prices from.
class _LongRangeNote extends StatelessWidget {
  const _LongRangeNote({super.key, required this.isCurrency});

  final bool isCurrency;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: Text(
        isCurrency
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
    );
  }
}

/// Opens the assistant with a question about this asset's move.
class _AskLaylaButton extends StatelessWidget {
  const _AskLaylaButton({super.key, required this.asset, required this.days});

  final Asset asset;
  final int days;

  @override
  Widget build(BuildContext context) {
    return Padding(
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
            'اسأل ليلى عن ${shortName(asset.id)}',
            'Ask Layla about ${shortName(asset.id, en: true)}',
          ),
        ),
        onPressed: () => AssistantLauncher.open(
          context,
          ask: context.t(
            'اشرحلي حركة ${asset.nameAr} في ${_rangeLabel(context, days)}',
            'Explain how ${asset.nameEn} moved over ${_rangeLabel(context, days)}',
          ),
        ),
      ),
    );
  }
}

/// How far [value] is from [first], in pounds and in percent.
(double?, double?) _moveFrom(double? first, double? value) {
  final change = first == null || value == null ? null : value - first;
  final pct = change == null || first == 0 ? null : change / first! * 100;
  return (change, pct);
}

String _rangeLabel(BuildContext context, int days) => switch (days) {
  7 => context.t('آخر أسبوع', 'the last week'),
  30 => context.t('آخر شهر', 'the last month'),
  90 => context.t('آخر 3 شهور', 'the last 3 months'),
  365 => context.t('آخر سنة', 'the last year'),
  _ => context.t('من مارس 2024', 'since March 2024'),
};

class _RangePicker extends StatelessWidget {
  const _RangePicker({super.key, required this.days, required this.onPick});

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
              child: _RangeTab(
                days: d,
                label: label,
                selected: d == days,
                onTap: () => onPick(d),
              ),
            ),
        ],
      ),
    );
  }
}

/// One range in the picker, like "شهر".
class _RangeTab extends StatelessWidget {
  const _RangeTab({
    super.key,
    required this.days,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final int days;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      key: Key('range-$days'),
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
            fontSize: 13,
            color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _Chart extends StatelessWidget {
  const _Chart({
    super.key,
    required this.points,
    required this.color,
    required this.onTouch,
  });

  final List<HistoryPoint> points;
  final Color color;
  final ValueChanged<int?> onTouch;

  /// The price line, with a dot on the last point and a fade under it.
  LineChartBarData _line(List<FlSpot> spots, ColorScheme scheme) {
    return LineChartBarData(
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
          colors: [color.withValues(alpha: 0.28), color.withValues(alpha: 0.0)],
        ),
      ),
    );
  }

  /// Scrubbing: reports the touched point and shows its date.
  LineTouchData _touch(ColorScheme scheme) {
    return LineTouchData(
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
    );
  }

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
          lineBarsData: [_line(spots, scheme)],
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
          lineTouchData: _touch(scheme),
        ),
      ),
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({super.key, required this.points, required this.format});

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
  const _QuoteGrid({super.key, required this.quote, required this.asset});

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
    super.key,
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
