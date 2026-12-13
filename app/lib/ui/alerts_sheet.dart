import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/push_repository.dart';
import '../logic/prices_cubit.dart';
import 'common.dart';
import 'l10n.dart';
import 'theme.dart';

/// "Tell me when the price goes above / below …" for one asset, with the
/// alerts already set for it.
Future<void> showAlertsSheet(BuildContext context, String assetId) {
  final push = context.read<PushRepository>();
  final prices = context.read<PricesCubit>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => MultiRepositoryProvider(
      providers: [RepositoryProvider.value(value: push)],
      child: BlocProvider.value(
        value: prices,
        child: _AlertsSheet(assetId: assetId),
      ),
    ),
  );
}

class _AlertsSheet extends StatefulWidget {
  const _AlertsSheet({super.key, required this.assetId});

  final String assetId;

  @override
  State<_AlertsSheet> createState() => _AlertsSheetState();
}

class _AlertsSheetState extends State<_AlertsSheet> {
  final _price = TextEditingController();
  bool _above = true;
  bool _busy = false;
  String? _error;
  List<PriceAlert>? _alerts;

  /// The price alerts watch: the buy price, or the reference price.
  double? get _now {
    final q = context.read<PricesCubit>().state.snapshot?.quote(widget.assetId);
    return q?.buy ?? q?.ref;
  }

  @override
  void initState() {
    super.initState();
    final now = _now;
    if (now != null) _price.text = (now * 1.02).round().toString();
    _load();
  }

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final all = await context.read<PushRepository>().alerts();
      if (mounted) {
        setState(
          () => _alerts = all.where((a) => a.asset == widget.assetId).toList(),
        );
      }
    } on PushException {
      if (mounted) setState(() => _alerts = const []);
    }
  }

  Future<void> _add() async {
    final value = double.tryParse(_price.text.trim());
    if (value == null || value <= 0) {
      setState(
        () => _error = context.t(
          'اكتب سعر أكبر من صفر',
          'Enter a price above zero',
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final alert = await context.read<PushRepository>().addAlert(
        widget.assetId,
        above: _above,
        price: value,
      );
      if (mounted) setState(() => _alerts = [alert, ...?_alerts]);
    } on PushException catch (e) {
      if (mounted) {
        setState(
          () => _error = e.message == 'offline'
              ? context.t('مفيش نت، جرّب تاني.', 'No connection, try again.')
              : context.t('مقدرناش نحفظ التنبيه.', 'Could not save the alert.'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(PriceAlert a) async {
    setState(() => _alerts = _alerts?.where((x) => x.id != a.id).toList());
    try {
      await context.read<PushRepository>().removeAlert(a.id);
    } on PushException {
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = _now;
    final supported = context.read<PushRepository>().supported;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.notifications_active_outlined,
                  color: Brand.gold,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    context.t(
                      'نبهني على ${context.assetName(widget.assetId)}',
                      'Alert me on ${context.assetName(widget.assetId)}',
                    ),
                    style: theme.textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            if (now != null) ...[
              const SizedBox(height: 6),
              Text(
                context.t(
                  'السعر دلوقتي ${price(now)} ${context.pound}',
                  'Now ${price(now)} ${context.pound}',
                ),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.hintColor,
                ),
              ),
            ],
            if (!supported) ...[
              const SizedBox(height: 10),
              Text(
                context.t(
                  'التنبيهات بتوصل على الموبايل بس، مش على المتصفح.',
                  'Alerts arrive on the phone app, not in the browser.',
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.hintColor,
                ),
              ),
            ],
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: true,
                  icon: const Icon(Icons.trending_up),
                  label: Text(context.t('يطلع فوق', 'Goes above')),
                ),
                ButtonSegment(
                  value: false,
                  icon: const Icon(Icons.trending_down),
                  label: Text(context.t('ينزل تحت', 'Goes below')),
                ),
              ],
              selected: {_above},
              onSelectionChanged: (s) => setState(() => _above = s.first),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _price,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: context.t('السعر', 'Price'),
                suffixText: context.pound,
                errorText: _error,
              ),
              onSubmitted: (_) => _add(),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _add,
              icon: const Icon(Icons.add_alert_outlined),
              label: Text(context.t('ضيف التنبيه', 'Add alert')),
            ),
            const SizedBox(height: 20),
            if (_alerts == null)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_alerts!.isEmpty)
              Text(
                context.t(
                  'مفيش تنبيهات على السعر ده لسه.',
                  'No alerts on this price yet.',
                ),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.hintColor,
                ),
              )
            else
              ..._alerts!.map(
                (a) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    a.above ? Icons.trending_up : Icons.trending_down,
                    color: a.firedAt != null ? theme.hintColor : Brand.gold,
                  ),
                  title: Text(
                    '${a.above ? context.t('يطلع فوق', 'Above') : context.t('ينزل تحت', 'Below')} '
                    '${price(a.price)} ${context.pound}',
                  ),
                  subtitle: Text(
                    a.firedAt != null
                        ? context.t('اتبعت ✓', 'Sent ✓')
                        : context.t('مستني السعر', 'Waiting'),
                  ),
                  trailing: IconButton(
                    tooltip: context.t('مسح', 'Delete'),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _remove(a),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
