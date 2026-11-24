import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:url_launcher/url_launcher.dart';

import '../data/assets.dart';
import '../data/price_snapshot.dart';
import '../logic/prices_cubit.dart';
import 'common.dart';

final _clock = DateFormat('HH:mm:ss', 'en_US');
final _clockShort = DateFormat('HH:mm', 'en_US');
final _usd = NumberFormat('#,##0.00', 'en_US');

/// Big numbers without decimals so three columns fit on a phone.
String _price(double? v) =>
    v == null ? '—' : (v >= 1000 ? egpWhole(v) : egp(v));

class PricesScreen extends StatelessWidget {
  const PricesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('دهبي'),
        actions: [
          BlocSelector<PricesCubit, PricesState, Connection>(
            selector: (state) => state.connection,
            builder: (context, connection) => Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: _ConnectionChip(connection),
            ),
          ),
        ],
      ),
      body: BlocBuilder<PricesCubit, PricesState>(
        builder: (context, state) {
          final snapshot = state.snapshot;
          if (snapshot == null) {
            return state.connection == Connection.offline
                ? const _NoData()
                : const Center(child: CircularProgressIndicator());
          }
          return _PricesList(snapshot: snapshot, isStale: state.isStale);
        },
      ),
    );
  }
}

class _PricesList extends StatelessWidget {
  const _PricesList({required this.snapshot, required this.isStale});

  final PriceSnapshot snapshot;
  final bool isStale;

  List<Widget> _rows(AssetKind kind) => [
    for (final a in assets.where((a) => a.kind == kind))
      if (snapshot.quote(a.id) != null)
        _QuoteRow(asset: a, quote: snapshot.quote(a.id)!),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final local = snapshot.localAsOf;
    final localNote = local == null
        ? ''
        : ' · آخر قراءة ${_clockShort.format(local.toLocal())}';
    final gold = _rows(AssetKind.gold);
    final silver = _rows(AssetKind.silver);
    final currencies = _rows(AssetKind.currency);
    final world = snapshot.world;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (isStale) _StaleBanner(updatedAt: snapshot.updatedAt),
        _HeroCard(
          quote: snapshot.quote('gold21'),
          updatedAt: snapshot.updatedAt,
        ),
        if (gold.isNotEmpty) ...[
          const SizedBox(height: 16),
          SectionCard(
            title: 'الذهب',
            subtitle: 'جنيه للجرام، والجنيه الذهب بالقطعة$localNote',
            children: [
              const _QuoteHeader(refLabel: 'عالمي'),
              ...gold,
            ],
          ),
        ],
        if (silver.isNotEmpty) ...[
          const SizedBox(height: 16),
          SectionCard(
            title: 'الفضة',
            subtitle: 'جنيه للجرام',
            children: [
              const _QuoteHeader(refLabel: 'عالمي'),
              ...silver,
            ],
          ),
        ],
        if (currencies.isNotEmpty) ...[
          const SizedBox(height: 16),
          SectionCard(
            title: 'العملات',
            subtitle: 'جنيه لكل وحدة · أفضل سعر في البنوك والسعر الرسمي',
            children: [
              const _QuoteHeader(refLabel: 'رسمي'),
              ...currencies,
            ],
          ),
        ],
        if (world != null) ...[
          const SizedBox(height: 16),
          SectionCard(
            title: 'البورصة العالمية',
            subtitle: 'دولار للأونصة · بتتحدث لوحدها',
            children: [
              _UsdRow(label: 'أونصة الذهب', value: world.goldOunceUsd),
              _UsdRow(label: 'أونصة الفضة', value: world.silverOunceUsd),
            ],
          ),
        ],
        const SizedBox(height: 20),
        Text(
          'تشتري بـ = اللي تدفعه للتاجر أو البنك. تبيع بـ = اللي هيدفعهولك. '
          'الأسعار استرشادية وليست نصيحة استثمارية.',
          textAlign: TextAlign.center,
          style: muted,
        ),
        const SizedBox(height: 4),
        Center(
          child: TextButton(
            onPressed: () => launchUrl(
              Uri.parse('https://getdaleelak.com'),
              mode: LaunchMode.externalApplication,
            ),
            child: const Text('أسعار السوق المصري من Daleelak'),
          ),
        ),
      ],
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.quote, required this.updatedAt});

  final Quote? quote;
  final DateTime updatedAt;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final onCard = scheme.onPrimaryContainer;
    final q = quote;
    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'جرام الذهب عيار 21',
              style: text.titleMedium?.copyWith(color: onCard),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                AnimatedNumber(
                  value: q?.ref ?? q?.value,
                  style: text.displaySmall?.copyWith(
                    color: onCard,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                Text('جنيه', style: text.titleMedium?.copyWith(color: onCard)),
              ],
            ),
            const SizedBox(height: 8),
            if (q?.buy != null || q?.sell != null)
              Text(
                'عند الصاغة: تشتري بـ ${_price(q?.buy)} · تبيع بـ ${_price(q?.sell)}',
                style: text.bodyMedium?.copyWith(color: onCard),
              ),
            Text(
              '${q?.ref != null ? 'سعر عالمي' : 'سعر الصاغة'} · آخر تغيير ${_clock.format(updatedAt.toLocal())}',
              style: text.bodySmall?.copyWith(color: onCard),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuoteHeader extends StatelessWidget {
  const _QuoteHeader({required this.refLabel});

  final String refLabel;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    Widget cell(String s) => Expanded(
      flex: 3,
      child: Text(s, style: style, textAlign: TextAlign.left),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          const Expanded(flex: 4, child: SizedBox()),
          cell('تشتري بـ'),
          cell('تبيع بـ'),
          cell(refLabel),
        ],
      ),
    );
  }
}

class _QuoteRow extends StatelessWidget {
  const _QuoteRow({required this.asset, required this.quote});

  final Asset asset;
  final Quote quote;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final number = text.bodyMedium?.copyWith(fontWeight: FontWeight.w600);
    final muted = text.bodyMedium?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    Widget cell(double? v, TextStyle? style) => Expanded(
      flex: 3,
      child: Text(
        _price(v),
        style: style,
        textAlign: TextAlign.left,
        textDirection: TextDirection.ltr,
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(flex: 4, child: Text(asset.nameAr, style: text.bodyLarge)),
          cell(quote.buy, number),
          cell(quote.sell, number),
          cell(quote.ref, muted),
        ],
      ),
    );
  }
}

class _UsdRow extends StatelessWidget {
  const _UsdRow({required this.label, required this.value});

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(child: Text(label, style: text.bodyLarge)),
          Text(
            '\$${_usd.format(value)}',
            textDirection: TextDirection.ltr,
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _ConnectionChip extends StatelessWidget {
  const _ConnectionChip(this.connection);

  final Connection connection;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (label, color) = switch (connection) {
      Connection.live => ('مباشر', Colors.green.shade600),
      Connection.connecting => ('جاري الاتصال', scheme.outline),
      Connection.offline => ('غير متصل', scheme.error),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.labelLarge),
      ],
    );
  }
}

class _StaleBanner extends StatelessWidget {
  const _StaleBanner({required this.updatedAt});

  final DateTime updatedAt;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final when = DateFormat('d/M HH:mm', 'en_US').format(updatedAt.toLocal());
    return Card(
      color: scheme.errorContainer,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 4, 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'غير محدث · آخر أسعار من $when',
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
            TextButton(
              onPressed: context.read<PricesCubit>().retryNow,
              child: const Text('حاول تاني'),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoData extends StatelessWidget {
  const _NoData();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off,
              size: 48,
              color: Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(height: 16),
            const Text(
              'مش قادرين نوصل للسيرفر.\nاتأكد من الإنترنت وجرب تاني.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: context.read<PricesCubit>().retryNow,
              child: const Text('حاول تاني'),
            ),
          ],
        ),
      ),
    );
  }
}
