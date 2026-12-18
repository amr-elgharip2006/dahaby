import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/assets.dart';
import '../data/assistant_repository.dart';
import '../data/portfolio.dart';
import '../logic/assistant_cubit.dart';
import '../logic/portfolio_cubit.dart';
import 'common.dart';
import 'assistant_avatar.dart';
import 'theme.dart';

const _suggestions = [
  'لخص لي السوق ومحفظتي',
  'الدهب عمل ايه الأسبوع ده؟',
  'الدولار طلع ولا نزل النهارده؟',
  'عندي 10 جرام عيار 21 اشتريتهم بـ 50 ألف',
  'لو بعت 500 دولار هاخد كام؟',
];

/// The app's navigator, so the floating assistant can open its sheet from
/// above every page.
final appNavigatorKey = GlobalKey<NavigatorState>();

/// Counts the sheets and dialogs on screen, so the floating button can step
/// aside while one is open. Pages pushed on top keep the button.
class PopupObserver extends NavigatorObserver {
  static final open = ValueNotifier<int>(0);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) open.value++;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute && open.value > 0) open.value--;
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute && open.value > 0) open.value--;
  }
}

/// Opens the assistant from anywhere: the floating button or a page button.
abstract final class AssistantLauncher {
  /// True while the assistant sheet is on screen.
  static final isOpen = ValueNotifier<bool>(false);

  /// Opens the chat. With [ask], sends that question right away.
  static Future<void> open(BuildContext context, {String? ask}) async {
    if (ask != null) context.read<AssistantCubit>().send(ask);
    if (isOpen.value) return;
    final sheetContext = appNavigatorKey.currentContext ?? context;
    isOpen.value = true;
    try {
      await showModalBottomSheet<void>(
        context: sheetContext,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: false,
        builder: (_) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.9,
          minChildSize: 0.5,
          maxChildSize: 0.96,
          builder: (context, scroll) => AssistantPanel(scroll: scroll),
        ),
      );
    } finally {
      isOpen.value = false;
    }
  }
}

/// The floating "دهبي" button. Sits above every page, can be dragged to
/// either side, and opens the assistant sheet.
class AssistantBubble extends StatefulWidget {
  const AssistantBubble({super.key});

  @override
  State<AssistantBubble> createState() => _AssistantBubbleState();
}

class _AssistantBubbleState extends State<AssistantBubble>
    with SingleTickerProviderStateMixin {
  static const _size = 58.0;

  /// Distance from the bottom edge, and which side the bubble rests on.
  double _bottom = 100;
  bool _left = true;
  Offset? _drag;

  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final size = media.size;
    final safeBottom = media.padding.bottom;
    return ListenableBuilder(
      listenable: Listenable.merge([
        AssistantLauncher.isOpen,
        PopupObserver.open,
      ]),
      builder: (context, _) {
        final hidden =
            AssistantLauncher.isOpen.value ||
            PopupObserver.open.value > 0 ||
            media.viewInsets.bottom > 0;
        final restLeft = _left ? 14.0 : size.width - _size - 14;
        final left = _drag?.dx ?? restLeft;
        final top = _drag?.dy ?? size.height - safeBottom - _bottom - _size;
        return AnimatedPositioned(
          duration: _drag == null
              ? const Duration(milliseconds: 260)
              : Duration.zero,
          curve: Curves.easeOutBack,
          left: left,
          top: top,
          child: IgnorePointer(
            ignoring: hidden,
            child: AnimatedScale(
              scale: hidden ? 0 : 1,
              duration: const Duration(milliseconds: 200),
              child: GestureDetector(
                onTap: () => AssistantLauncher.open(context),
                onPanStart: (d) => setState(() => _drag = Offset(left, top)),
                onPanUpdate: (d) => setState(() => _drag = _drag! + d.delta),
                onPanEnd: (_) => setState(() {
                  final at = _drag!;
                  _left = at.dx + _size / 2 < size.width / 2;
                  final fromBottom = size.height - safeBottom - at.dy - _size;
                  _bottom = fromBottom.clamp(80, size.height - 200);
                  _drag = null;
                }),
                child: Semantics(
                  key: const Key('assistant-bubble'),
                  button: true,
                  label: 'اسأل دهبي',
                  child: _BubbleFace(pulse: _pulse, size: _size),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BubbleFace extends StatelessWidget {
  const _BubbleFace({required this.pulse, required this.size});

  final Animation<double> pulse;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: pulse,
            builder: (context, _) => Container(
              width: size + 18 * pulse.value,
              height: size + 18 * pulse.value,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Brand.gold.withValues(alpha: 0.30 * (1 - pulse.value)),
              ),
            ),
          ),
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Builder(
              builder: (context) => AssistantAvatar(
                size: size - 5,
                thinking: context.select((AssistantCubit c) => c.state.sending),
              ),
            ),
          ),
          PositionedDirectional(
            top: -2,
            end: -2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: MarketColors.of(context).panel,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              child: const Text(
                'AI',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  height: 1.3,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The chat with "دهبي", the assistant agent. It reads live prices and the
/// portfolio, and proposes portfolio changes the user confirms here.
class AssistantPanel extends StatefulWidget {
  const AssistantPanel({super.key, this.scroll});

  /// The sheet's controller, so dragging the list drags the sheet.
  final ScrollController? scroll;

  @override
  State<AssistantPanel> createState() => _AssistantPanelState();
}

class _AssistantPanelState extends State<AssistantPanel> {
  final _input = TextEditingController();
  late final ScrollController _scroll = widget.scroll ?? ScrollController();

  @override
  void dispose() {
    _input.dispose();
    if (widget.scroll == null) _scroll.dispose();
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
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: BlocConsumer<AssistantCubit, AssistantState>(
        listener: (context, state) {
          _scrollToEnd();
          if (state.failedText != null && _input.text.isEmpty) {
            _input.text = state.failedText!;
          }
        },
        builder: (context, state) {
          return Column(
            children: [
              const _Header(),
              Divider(height: 1, color: scheme.outlineVariant),
              Expanded(
                child: state.entries.isEmpty
                    ? _Welcome(scroll: _scroll, onPick: _send)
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
                    style: TextStyle(color: scheme.error),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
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
                          hintText: 'اسأل عن الأسعار أو قول عندك ايه...',
                          counterText: '',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: state.sending ? null : _send,
                      icon: const Icon(LucideIcons.sendHorizontalDir),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Text(
                  'دهبي بيشرح الأرقام وبس، مش نصيحة بيع أو شرا.',
                  style: text.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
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

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
      child: Row(
        children: [
          AssistantAvatar(
            size: 44,
            thinking: context.select((AssistantCubit c) => c.state.sending),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'اسأل دهبي',
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Text(
                    context.select((AssistantCubit c) => c.state.sending)
                        ? 'بيشتغل على طلبك...'
                        : 'وكيل ذكي شايف الأسعار ومحفظتك',
                    key: ValueKey(
                      context.select((AssistantCubit c) => c.state.sending),
                    ),
                    style: text.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'محادثة جديدة',
            icon: const Icon(LucideIcons.refreshCw, size: 20),
            onPressed: context.read<AssistantCubit>().clear,
          ),
          IconButton(
            tooltip: 'اقفل',
            icon: const Icon(LucideIcons.x, size: 20),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.scroll, required this.onPick});

  final ScrollController scroll;
  final void Function(String) onPick;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListView(
      controller: scroll,
      padding: const EdgeInsets.all(20),
      children: [
        const Center(child: AssistantAvatar(size: 84)),
        const SizedBox(height: 14),
        Text(
          'أهلاً، أنا دهبي',
          style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          'اسألني عن أسعار الدهب والفضة والدولار، أو قولي عندك ايه '
          'وأنا أجهزلك المحفظة وتأكدها انت.',
        ),
        const SizedBox(height: 18),
        for (final s in _suggestions)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                alignment: AlignmentDirectional.centerStart,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => onPick(s),
              child: Text(s),
            ),
          ),
      ],
    );
  }
}

class _Typing extends StatefulWidget {
  const _Typing();

  @override
  State<_Typing> createState() => _TypingState();
}

/// The avatar thinking, with a line that walks through what an agent does.
class _TypingState extends State<_Typing> {
  static const _lines = [
    'بيقرا سؤالك...',
    'بيشوف الأسعار دلوقتي...',
    'بيراجع محفظتك...',
    'بيحسب...',
    'بيكتب الرد...',
  ];
  int _i = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 1600), (_) {
      if (_i < _lines.length - 1) setState(() => _i++);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          const AssistantAvatar(size: 30, thinking: true),
          const SizedBox(width: 10),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: Text(
              _lines[_i],
              key: ValueKey(_i),
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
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
            if (!user)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 2),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const AssistantAvatar(size: 24),
                    for (final step in entry.steps) _StepChip(step),
                  ],
                ),
              ),
            Container(
              margin: const EdgeInsets.symmetric(vertical: 4),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: user
                    ? scheme.primaryContainer
                    : scheme.surfaceContainerLowest,
                border: user ? null : Border.all(color: scheme.outlineVariant),
                borderRadius: BorderRadiusDirectional.only(
                  topStart: const Radius.circular(18),
                  topEnd: const Radius.circular(18),
                  bottomStart: Radius.circular(user ? 18 : 4),
                  bottomEnd: Radius.circular(user ? 4 : 18),
                ),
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
                const Icon(LucideIcons.wallet, size: 20),
                const SizedBox(width: 8),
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

/// One thing the agent did, like "شاف الأسعار".
class _StepChip extends StatelessWidget {
  const _StepChip(this.tool);

  final String tool;

  static (IconData, String) describe(String tool) => switch (tool) {
    'get_prices' => (LucideIcons.chartCandlestick, 'شاف الأسعار'),
    'get_price_history' => (LucideIcons.chartSpline, 'راجع التاريخ'),
    'get_portfolio' => (LucideIcons.wallet, 'فتح محفظتك'),
    'convert' => (LucideIcons.arrowLeftRight, 'حوّل العملة'),
    'propose_add_holding' => (LucideIcons.plus, 'جهّز إضافة'),
    'propose_update_holding' => (LucideIcons.pencil, 'جهّز تعديل'),
    'propose_remove_holding' => (LucideIcons.trash2, 'جهّز حذف'),
    _ => (LucideIcons.wrench, tool),
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, label) = describe(tool);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: scheme.onPrimaryContainer),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: scheme.onPrimaryContainer,
            ),
          ),
        ],
      ),
    );
  }
}
