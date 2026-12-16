import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/assets.dart';
import '../data/price_snapshot.dart';
import '../logic/prices_cubit.dart';
import '../logic/spark_cubit.dart';
import 'app_header.dart';
import 'asset_icon.dart';
import 'asset_screen.dart';
import 'common.dart';
import 'l10n.dart';
import 'theme.dart';
import 'ticker_tape.dart';

final _time = DateFormat('h:mm a', 'en_US');

/// What the ticker shows, in order.
const _tickerIds = [
  'gold21',
  'USD',
  'gold24',
  'goldPound',
  'EUR',
  'gold18',
  'silver999',
  'SAR',
  'GBP',
  'AED',
  'KWD',
];

/// السوق: every price on one board, with today's move and the last 30 days.
class MarketScreen extends StatefulWidget {
  const MarketScreen({super.key});

  @override
  State<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends State<MarketScreen> {
  AssetKind? _filter;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<PricesCubit>().state;
    final snapshot = state.snapshot;
    if (snapshot == null) {
      return Scaffold(
        appBar: _appBar(context, state.connection),
        body: state.connection == Connection.offline
            ? const _NoData()
            : const Center(child: CircularProgressIndicator()),
      );
    }
    final spark = context.watch<SparkCubit>().state;
    final world = snapshot.world;

    return Scaffold(
      appBar: _appBar(context, state.connection),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _Ticker(snapshot)),
            if (state.isStale) const SliverToBoxAdapter(child: _StaleBanner()),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              sliver: SliverToBoxAdapter(
                child: _HeroCards(snapshot: snapshot, spark: spark),
              ),
            ),
            if (world != null)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                sliver: SliverToBoxAdapter(child: _WorldStrip(world)),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
              sliver: SliverToBoxAdapter(
                child: _Filters(
                  value: _filter,
                  onChanged: (k) => setState(() => _filter = k),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverToBoxAdapter(
                child: _Board(
                  filter: _filter,
                  snapshot: snapshot,
                  spark: spark,
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
              sliver: SliverToBoxAdapter(child: _Footer(snapshot)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _refresh() async {
    context.read<PricesCubit>().retryNow();
    await context.read<SparkCubit>().load();
  }

  PreferredSizeWidget _appBar(BuildContext context, Connection connection) =>
      DahabyHeader(
        title: context.t('دهبي', 'Dahaby'),
        subtitle: context.t('بورصة الدهب والعملات', 'Gold & currency market'),
        actions: [_ConnectionChip(connection)],
      );
}

/// The scrolling tape of prices along the top.
class _Ticker extends StatelessWidget {
  const _Ticker(this.snapshot, {super.key});

  final PriceSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final world = snapshot.world;
    return TickerTape(
      items: [
        if (world != null)
          TickerItem(
            context.t('أونصة الذهب', 'Gold ounce'),
            world.goldOunceUsd,
            unit: r' $',
          ),
        for (final id in _tickerIds)
          if (snapshot.quote(id) case final q?)
            TickerItem(
              shortName(id, en: context.isEn),
              q.value,
              pct: q.changePct,
            ),
        if (world != null)
          TickerItem(
            context.t('أونصة الفضة', 'Silver ounce'),
            world.silverOunceUsd,
            unit: r' $',
          ),
      ],
    );
  }
}

/// Gold 21 and the dollar, side by side.
class _HeroCards extends StatelessWidget {
  const _HeroCards({super.key, required this.snapshot, required this.spark});

  final PriceSnapshot snapshot;
  final Map<String, List<double>> spark;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final id in const ['gold21', 'USD']) ...[
          if (id != 'gold21') const SizedBox(width: 12),
          Expanded(
            child: _HeroCard(
              assetId: id,
              quote: snapshot.quote(id),
              spark: spark[id] ?? const [],
            ),
          ),
        ],
      ],
    );
  }
}

/// Every asset that passes the filter and has a price, one row each.
class _Board extends StatelessWidget {
  const _Board({
    super.key,
    required this.filter,
    required this.snapshot,
    required this.spark,
  });

  final AssetKind? filter;
  final PriceSnapshot snapshot;
  final Map<String, List<double>> spark;

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final a in assets)
        if ((filter == null || a.kind == filter) &&
            snapshot.quote(a.id) != null)
          a,
    ];
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          const _BoardHeader(),
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: MarketColors.of(context).line,
              ),
            _BoardRow(
              asset: shown[i],
              quote: snapshot.quote(shown[i].id)!,
              spark: spark[shown[i].id] ?? const [],
            ),
          ],
        ],
      ),
    );
  }
}

class _ConnectionChip extends StatelessWidget {
  const _ConnectionChip(this.connection, {super.key});

  final Connection connection;

  @override
  Widget build(BuildContext context) {
    final colors = MarketColors.of(context);
    final (label, color) = switch (connection) {
      Connection.live => (context.t('مباشر', 'Live'), colors.gain),
      Connection.connecting => (context.t('بيتصل', 'Connecting'), colors.flat),
      Connection.offline => (context.t('مفيش نت', 'Offline'), colors.loss),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 4, 8, 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LiveDot(color: color, pulse: connection == Connection.live),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    super.key,
    required this.assetId,
    required this.quote,
    required this.spark,
  });

  final String assetId;
  final Quote? quote;
  final List<double> spark;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final asset = assetById(assetId)!;
    final q = quote;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openAsset(context, assetId),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _HeroTitle(assetId: assetId),
              const SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FittedBox(
                  child: AnimatedNumber(
                    value: q?.value,
                    format: asset.isCurrency ? egp : price,
                    style: text.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                    ),
                  ),
                ),
              ),
              Text(
                asset.isCurrency
                    ? context.t('جنيه للدولار · بيع', 'EGP per dollar · sell')
                    : context.t('جنيه للجرام · بيع', 'EGP per gram · sell'),
                style: text.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  ChangeBadge(pct: q?.changePct, dense: true),
                  const Spacer(),
                  Sparkline(values: spark, width: 58, height: 24),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The world ounce prices in USD and the official dollar rate.
class _WorldStrip extends StatelessWidget {
  const _WorldStrip(this.world, {super.key});

  final WorldPrices world;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: _WorldCell(
              label: context.t('أونصة الذهب عالمياً', 'World gold ounce'),
              value: world.goldOunceUsd,
            ),
          ),
          Container(width: 1, height: 30, color: scheme.outlineVariant),
          Expanded(
            child: _WorldCell(
              label: context.t('أونصة الفضة عالمياً', 'World silver ounce'),
              value: world.silverOunceUsd,
            ),
          ),
        ],
      ),
    );
  }
}

class _Filters extends StatelessWidget {
  const _Filters({super.key, required this.value, required this.onChanged});

  final AssetKind? value;
  final ValueChanged<AssetKind?> onChanged;

  @override
  Widget build(BuildContext context) {
    final options = <(AssetKind?, String)>[
      (null, context.t('الكل', 'All')),
      (AssetKind.gold, context.t('ذهب', 'Gold')),
      (AssetKind.silver, context.t('فضة', 'Silver')),
      (AssetKind.currency, context.t('عملات', 'Currencies')),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (kind, label) in options)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                label: Text(label),
                selected: value == kind,
                onSelected: (_) => onChanged(kind),
              ),
            ),
        ],
      ),
    );
  }
}

class _BoardHeader extends StatelessWidget {
  const _BoardHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontWeight: FontWeight.w600,
    );
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(child: Text(context.t('الأصل', 'Asset'), style: style)),
          SizedBox(
            width: 64,
            child: Text(
              context.t('30 يوم', '30 days'),
              style: style,
              textAlign: TextAlign.center,
            ),
          ),
          SizedBox(
            width: 104,
            child: Text(
              context.t('السعر · اليوم', 'Price · today'),
              style: style,
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }
}

class _BoardRow extends StatelessWidget {
  const _BoardRow({
    super.key,
    required this.asset,
    required this.quote,
    required this.spark,
  });

  final Asset asset;
  final Quote quote;
  final List<double> spark;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final muted = text.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
      fontFeatures: tabular,
    );
    final format = asset.isCurrency ? egp : price;
    final sub = quote.buy != null && quote.sell != null
        ? context.t(
            'شراء ${format(quote.buy)} · بيع ${format(quote.sell)}',
            'Buy ${format(quote.buy)} · Sell ${format(quote.sell)}',
          )
        : asset.isCurrency
        ? context.t('السعر الرسمي', 'Official rate')
        : context.t('السعر العالمي', 'World price');
    return InkWell(
      onTap: () => openAsset(context, asset.id),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            AssetIcon(asset.id),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.assetName(asset.id),
                    style: text.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(sub, style: muted, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            SizedBox(
              width: 64,
              child: Center(child: Sparkline(values: spark)),
            ),
            SizedBox(
              width: 104,
              child: _PriceCell(quote: quote, format: format),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroTitle extends StatelessWidget {
  const _HeroTitle({super.key, required this.assetId});

  final String assetId;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        AssetIcon(assetId, size: 34),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            shortName(assetId, en: context.isEn),
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

/// One world ounce price in USD, with its label.
class _WorldCell extends StatelessWidget {
  const _WorldCell({super.key, required this.label, required this.value});

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        Text(
          label,
          style: text.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        AnimatedNumber(
          value: value,
          format: (v) => '\$${egp(v)}',
          style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

/// A board row's price and today's change.
class _PriceCell extends StatelessWidget {
  const _PriceCell({super.key, required this.quote, required this.format});

  final Quote quote;
  final String Function(double?) format;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        AnimatedNumber(
          value: quote.value,
          format: format,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 2),
        ChangeBadge(pct: quote.changePct, dense: true),
      ],
    );
  }
}

class _StaleBanner extends StatelessWidget {
  const _StaleBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = MarketColors.of(context);
    return Container(
      width: double.infinity,
      color: colors.loss.withValues(alpha: 0.1),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Icon(LucideIcons.wifiOff, size: 16, color: colors.loss),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.t(
                'دي آخر أسعار وصلت، مش مباشرة دلوقتي.',
                'These are the last prices we got; they are not live right now.',
              ),
              style: TextStyle(color: colors.loss, fontWeight: FontWeight.w600),
            ),
          ),
          TextButton(
            onPressed: context.read<PricesCubit>().retryNow,
            child: Text(context.t('حاول تاني', 'Try again')),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer(this.snapshot, {super.key});

  final PriceSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final local = snapshot.localAsOf;
    return Column(
      children: [
        Text(
          context.t(
            'السعر = اللي التاجر أو البنك بيدفعه لو بعت. التغيير مقارنة بقفل امبارح.'
                '${local == null ? '' : '\nأسعار السوق المصري اتقرت الساعة ${_time.format(local.toLocal())}.'}',
            'Price = what a dealer or bank pays if you sell. Change is against yesterday\'s close.'
                '${local == null ? '' : '\nEgyptian market prices read at ${_time.format(local.toLocal())}.'}',
          ),
          style: style,
          textAlign: TextAlign.center,
        ),
        TextButton(
          onPressed: () => launchUrl(
            Uri.parse('https://getdaleelak.com'),
            mode: LaunchMode.externalApplication,
          ),
          child: Text(
            context.t(
              'أسعار السوق المصري من Daleelak',
              'Egyptian market prices from Daleelak',
            ),
          ),
        ),
      ],
    );
  }
}

class _NoData extends StatelessWidget {
  const _NoData({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.wifiOff,
              size: 56,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              context.t(
                'مش قادرين نوصل للأسعار دلوقتي.\nاتأكد إن النت شغال.',
                'We can\'t reach the prices right now.\\nCheck your connection.',
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: context.read<PricesCubit>().retryNow,
              child: Text(context.t('حاول تاني', 'Try again')),
            ),
          ],
        ),
      ),
    );
  }
}
