import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'common.dart';
import 'l10n.dart';
import 'theme.dart';

/// One turning point for the Egyptian pound against the dollar.
class PoundEvent {
  const PoundEvent({
    required this.date,
    required this.before,
    required this.after,
    required this.titleAr,
    required this.titleEn,
    required this.bodyAr,
    required this.bodyEn,
  });

  final DateTime date;

  /// Official EGP per USD just before and right after.
  final double before;
  final double after;
  final String titleAr;
  final String titleEn;
  final String bodyAr;
  final String bodyEn;

  double get changePct => (after - before) / before * 100;
}

/// The big moves since 2016, from the Central Bank of Egypt's official
/// rate (rounded). Fixed history, so it ships with the app.
final poundEvents = [
  PoundEvent(
    date: DateTime(2016, 11, 3),
    before: 8.88,
    after: 15.77,
    titleAr: 'التعويم الأول',
    titleEn: 'The first float',
    bodyAr:
        'البنك المركزي حرّر سعر الصرف، والدولار قفز من حوالي 8.9 لـ 16 جنيه تقريبًا في أسابيع.',
    bodyEn:
        'The central bank let the pound float; the dollar jumped from about 8.9 to around 16 within weeks.',
  ),
  PoundEvent(
    date: DateTime(2022, 3, 21),
    before: 15.70,
    after: 18.27,
    titleAr: 'خفض مارس 2022',
    titleEn: 'March 2022 cut',
    bodyAr:
        'بعد سنين من الثبات حوالين 15.7، الجنيه اتخفض مرة واحدة مع بداية أزمة الحرب في أوكرانيا.',
    bodyEn:
        'After years steady near 15.7, the pound was cut in one step as the war in Ukraine began.',
  ),
  PoundEvent(
    date: DateTime(2022, 10, 27),
    before: 19.70,
    after: 23.10,
    titleAr: 'خفض أكتوبر 2022',
    titleEn: 'October 2022 cut',
    bodyAr:
        'مع اتفاق جديد مع صندوق النقد، السعر بقى أكثر مرونة والدولار عدّى 23 جنيه.',
    bodyEn:
        'With a new IMF deal the rate became more flexible and the dollar passed 23 pounds.',
  ),
  PoundEvent(
    date: DateTime(2023, 1, 4),
    before: 24.70,
    after: 29.80,
    titleAr: 'خفض يناير 2023',
    titleEn: 'January 2023 cut',
    bodyAr:
        'الجنيه نزل تاني في أيام، والدولار وصل حوالي 30 جنيه وفضل ثابت رسميًا لحد 2024.',
    bodyEn:
        'The pound fell again within days; the dollar reached about 30 and stayed there officially until 2024.',
  ),
  PoundEvent(
    date: DateTime(2024, 3, 6),
    before: 30.90,
    after: 49.50,
    titleAr: 'تعويم مارس 2024',
    titleEn: 'The March 2024 float',
    bodyAr:
        'بعد فجوة كبيرة مع السوق الموازية، السعر اتحرر والدولار رسميًا بقى حوالي 49.5 جنيه في يوم واحد.',
    bodyEn:
        'After a wide gap with the parallel market, the rate was freed and the official dollar hit about 49.5 in one day.',
  ),
];

/// "The pound through the years": what the dollar cost then and now, and
/// the events in between.
class PoundHistoryCard extends StatelessWidget {
  const PoundHistoryCard({super.key, required this.today});

  /// Today's official EGP per USD, when known.
  final double? today;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final colors = MarketColors.of(context);
    final start = poundEvents.first.before;
    final now = today;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.history, size: 20, color: scheme.primary),
              const SizedBox(width: 8),
              Text(
                context.t('الجنيه عبر السنين', 'The pound through the years'),
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _Then(
                label: context.t('أكتوبر 2016', 'Oct 2016'),
                value: egp(start),
              ),
              Expanded(
                child: Icon(
                  context.isEn ? LucideIcons.arrowRight : LucideIcons.arrowLeft,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              _Then(
                label: context.t('النهارده', 'Today'),
                value: egp(now),
                color: colors.loss,
              ),
            ],
          ),
          if (now != null) ...[
            const SizedBox(height: 10),
            Text(
              context.t(
                'الدولار بقى بـ ${(now / start).toStringAsFixed(1)} أضعاف سعره قبل التعويم الأول، يعني الـ 1000 جنيه سنة 2016 كانت بتجيب ${(1000 / start).round()} دولار، ودلوقتي بتجيب ${(1000 / now).round()}.',
                'The dollar now costs ${(now / start).toStringAsFixed(1)}× what it did before the first float: 1000 pounds bought ${(1000 / start).round()} dollars in 2016, and buys ${(1000 / now).round()} today.',
              ),
              style: text.bodyMedium?.copyWith(height: 1.5),
            ),
          ],
          const SizedBox(height: 14),
          for (var i = poundEvents.length - 1; i >= 0; i--)
            _EventRow(event: poundEvents[i], last: i == 0),
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 6),
            child: Text(
              context.t(
                'الأرقام تقريبية من السعر الرسمي للبنك المركزي.',
                'Approximate figures from the central bank\'s official rate.',
              ),
              style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _Then extends StatelessWidget {
  const _Then({
    super.key,
    required this.label,
    required this.value,
    this.color,
  });

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: text.labelMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          textDirection: TextDirection.ltr,
          style: text.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            fontFeatures: tabular,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({super.key, required this.event, required this.last});

  final PoundEvent event;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final colors = MarketColors.of(context);
    final months = context.isEn
        ? const [
            'Jan',
            'Feb',
            'Mar',
            'Apr',
            'May',
            'Jun',
            'Jul',
            'Aug',
            'Sep',
            'Oct',
            'Nov',
            'Dec',
          ]
        : const [
            'يناير',
            'فبراير',
            'مارس',
            'أبريل',
            'مايو',
            'يونيو',
            'يوليو',
            'أغسطس',
            'سبتمبر',
            'أكتوبر',
            'نوفمبر',
            'ديسمبر',
          ];
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 22,
            child: Column(
              children: [
                const SizedBox(height: 4),
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.loss,
                    border: Border.all(color: scheme.surface, width: 2),
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(width: 2, color: scheme.outlineVariant),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.t(event.titleAr, event.titleEn),
                          style: text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '${months[event.date.month - 1]} ${event.date.year}',
                        style: text.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${egp(event.before)} → ${egp(event.after)}   ${signedPct(event.changePct)}',
                    textDirection: TextDirection.ltr,
                    style: text.labelLarge?.copyWith(
                      color: colors.loss,
                      fontWeight: FontWeight.w800,
                      fontFeatures: tabular,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    context.t(event.bodyAr, event.bodyEn),
                    style: text.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
