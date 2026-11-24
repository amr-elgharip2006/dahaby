import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/assets.dart';
import '../data/assistant_repository.dart';
import '../data/portfolio.dart';
import '../logic/assistant_cubit.dart';
import '../logic/portfolio_cubit.dart';
import 'common.dart';

const _suggestions = [
  'لخص لي السوق ومحفظتي',
  'الدهب عمل ايه الأسبوع ده؟',
  'عندي 10 جرام عيار 21 اشتريتهم بـ 50 ألف',
  'لو بعت 500 دولار هاخد كام؟',
];

/// Chat with "دهبي", the assistant agent. It reads live prices and the
/// portfolio, and proposes portfolio changes the user confirms here.
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send([String? text]) {
    final message = (text ?? _input.text).trim();
    if (message.isEmpty) return;
    _input.clear();
    context.read<AssistantCubit>().send(message);
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('اسأل دهبي'),
        actions: [
          IconButton(
            tooltip: 'محادثة جديدة',
            icon: const Icon(Icons.refresh),
            onPressed: context.read<AssistantCubit>().clear,
          ),
        ],
      ),
      body: BlocConsumer<AssistantCubit, AssistantState>(
        listener: (context, state) {
          _scrollToEnd();
          if (state.failedText != null && _input.text.isEmpty) {
            _input.text = state.failedText!;
          }
        },
        builder: (context, state) {
          return Column(
            children: [
              Expanded(
                child: state.entries.isEmpty
                    ? _Welcome(onPick: _send)
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.all(16),
                        itemCount:
                            state.entries.length + (state.sending ? 1 : 0),
                        itemBuilder: (context, i) => i == state.entries.length
                            ? const _Typing()
                            : _Bubble(index: i, entry: state.entries[i]),
                      ),
              ),
              if (state.error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: Text(
                    state.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 2000,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: const InputDecoration(
                          hintText: 'اكتب سؤالك أو قول عندك ايه...',
                          border: OutlineInputBorder(),
                          counterText: '',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: state.sending ? null : _send,
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  'المساعد بيشرح الأرقام وبس، مش نصيحة استثمارية.',
                  style: muted,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.onPick});

  final void Function(String) onPick;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Icon(
          Icons.auto_awesome,
          size: 48,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 12),
        const Text(
          'أنا دهبي. اسألني عن أسعار الذهب والعملات، أو قولي عندك ايه '
          'وأنا أجهز لك المحفظة وتأكدها انت.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in _suggestions)
              ActionChip(label: Text(s), onPressed: () => onPick(s)),
          ],
        ),
      ],
    );
  }
}

class _Typing extends StatelessWidget {
  const _Typing();

  @override
  Widget build(BuildContext context) {
    return const Align(
      alignment: AlignmentDirectional.centerStart,
      child: Padding(
        padding: EdgeInsets.all(12),
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.index, required this.entry});

  final int index;
  final ChatEntry entry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final user = entry.fromUser;
    return Align(
      alignment: user
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.85,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              margin: const EdgeInsets.symmetric(vertical: 4),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: user
                    ? scheme.primaryContainer
                    : scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(16),
              ),
              child: SelectableText(entry.text),
            ),
            for (final p in entry.proposals)
              _ProposalCard(
                index: index,
                proposal: p,
                status: entry.statusOf(p),
              ),
          ],
        ),
      ),
    );
  }
}

class _ProposalCard extends StatelessWidget {
  const _ProposalCard({
    required this.index,
    required this.proposal,
    required this.status,
  });

  final int index;
  final Proposal proposal;
  final ProposalStatus status;

  String _describe(List<Holding> holdings) {
    String label(Holding h) =>
        '${quantity(h.quantity)} ${h.asset?.unitAr ?? ''} ${h.asset?.nameAr ?? h.assetId}';
    Holding? find(String? id) {
      for (final h in holdings) {
        if (h.id == id) return h;
      }
      return null;
    }

    switch (proposal.type) {
      case ProposalType.add:
        final h = proposal.holding!;
        final price = h.buyPriceEgp == null
            ? ''
            : ' بسعر ${egp(h.buyPriceEgp)} جنيه لل${h.asset?.isCurrency == true ? 'وحدة' : h.asset?.unitAr}';
        return 'إضافة ${label(h)}$price';
      case ProposalType.remove:
        final h = find(proposal.holdingId);
        return 'مسح ${h == null ? 'عنصر من المحفظة' : label(h)}';
      case ProposalType.update:
        final h = find(proposal.holdingId);
        final c = proposal.changes;
        final parts = [
          if (c['quantity'] is num)
            'الكمية ${quantity((c['quantity'] as num).toDouble())}',
          if (c['buyPriceEgp'] is num)
            'سعر الشراء ${egp((c['buyPriceEgp'] as num).toDouble())}',
          if (c['boughtOn'] is String) 'التاريخ ${c['boughtOn']}',
          if (c['note'] is String) 'الملاحظة',
        ];
        return 'تعديل ${h == null ? 'عنصر' : assetById(h.assetId)?.nameAr ?? ''}: ${parts.join('، ')}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final holdings = context.watch<PortfolioCubit>().state;
    final cubit = context.read<AssistantCubit>();
    final text = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.account_balance_wallet_outlined, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(_describe(holdings), style: text.bodyMedium),
                ),
              ],
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: switch (status) {
                ProposalStatus.pending => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: () => cubit.dismiss(index, proposal),
                      child: const Text('تجاهل'),
                    ),
                    FilledButton.tonal(
                      onPressed: () => cubit.confirm(index, proposal),
                      child: const Text('تأكيد'),
                    ),
                  ],
                ),
                ProposalStatus.applied => const _Status('اتسجل في المحفظة ✓'),
                ProposalStatus.dismissed => const _Status('اتجاهل'),
                ProposalStatus.failed => const _Status(
                  'مبقاش ينفع، العنصر اتغير أو اتمسح',
                ),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Text(text, style: Theme.of(context).textTheme.labelLarge),
  );
}
