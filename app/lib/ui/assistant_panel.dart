import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/assistant_repository.dart';
import '../data/chat_store.dart';
import '../data/portfolio.dart';
import '../logic/assistant_cubit.dart';
import '../logic/auth_cubit.dart';
import '../logic/portfolio_cubit.dart';
import '../logic/prices_cubit.dart';
import 'assistant_avatar.dart';
import 'common.dart';
import 'l10n.dart';
import 'theme.dart';

List<(IconData, String)> _suggestions(BuildContext context) => [
  (
    LucideIcons.newspaper,
    context.t('لخص لي السوق ومحفظتي', 'Sum up the market and my portfolio'),
  ),
  (
    LucideIcons.chartSpline,
    context.t('الدهب عمل ايه الأسبوع ده؟', 'How did gold do this week?'),
  ),
  (
    LucideIcons.dollarSign,
    context.t(
      'الدولار طلع ولا نزل النهارده؟',
      'Is the dollar up or down today?',
    ),
  ),
  (
    LucideIcons.history,
    context.t('الدولار كان بكام من سنة؟', 'What was the dollar a year ago?'),
  ),
  (
    LucideIcons.plus,
    context.t(
      'عندي 10 جرام عيار 21 اشتريتهم بـ 50 ألف',
      'I have 10 g of 21K, bought for 50,000',
    ),
  ),
  (
    LucideIcons.arrowLeftRight,
    context.t(
      'لو بعت 500 دولار هاخد كام؟',
      'How much do I get for 500 dollars?',
    ),
  ),
];

List<FollowUp> followUps(
  BuildContext context,
  List<String> steps, [
  List<FollowUp> offered = const [],
]) {
  if (offered.isNotEmpty) return offered.take(3).toList();
  final out = <FollowUp>[];
  if (steps.contains('get_portfolio')) {
    out.add(
      FollowUp(
        context.t('أحسبلك نقطة التعادل؟', 'Shall I work out your break-even?'),
        context.t(
          'حلل محفظتي وقولي نقطة التعادل',
          'Analyse my portfolio and its break-even',
        ),
      ),
    );
  }
  if (steps.contains('get_price_history')) {
    out.add(
      FollowUp(
        context.t('أقارنلك بآخر 3 شهور؟', 'Shall I compare with 3 months?'),
        context.t('قارنها بآخر 3 شهور', 'Compare with the last 3 months'),
      ),
    );
  } else {
    out.add(
      FollowUp(
        context.t('أشوفلك الحركة آخر شهر؟', "Shall I show last month's move?"),
        context.t('وريني الحركة في آخر شهر', 'Show me the last month'),
      ),
    );
  }
  if (steps.contains('convert')) {
    out.add(
      FollowUp(
        context.t('أحولهملك يورو؟', 'Shall I convert to euros?'),
        context.t('ولو حولتهم يورو؟', 'And in euros?'),
      ),
    );
  }
  if (steps.any((s) => s.startsWith('propose_'))) {
    out.add(
      FollowUp(
        context.t('أحسبلك محفظتك بقت بكام؟', 'Shall I value your portfolio?'),
        context.t('محفظتي بقت بكام؟', 'What is my portfolio worth now?'),
      ),
    );
  } else {
    out.add(
      FollowUp(
        context.t('أشرحهولك ببساطة؟', 'Shall I explain it simply?'),
        context.t('اشرحلي ببساطة', 'Explain it simply'),
      ),
    );
  }
  return out.take(3).toList();
}

final appNavigatorKey = GlobalKey<NavigatorState>();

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

abstract final class AssistantLauncher {
  static final isOpen = ValueNotifier<bool>(false);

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
          initialChildSize: 0.96,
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

class AssistantBubble extends StatefulWidget {
  const AssistantBubble({super.key});

  @override
  State<AssistantBubble> createState() => _AssistantBubbleState();
}

class _AssistantBubbleState extends State<AssistantBubble>
    with SingleTickerProviderStateMixin {
  static const _size = 58.0;

  double _bottom = 100;
  bool _left = true;
  Offset? _drag;

  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  static bool _greeted = false;
  bool _hint = false;
  Timer? _hintTimer;

  @override
  void initState() {
    super.initState();
    if (!_greeted) {
      _hintTimer = Timer(const Duration(seconds: 3), () {
        if (!mounted || AssistantLauncher.isOpen.value) return;
        _greeted = true;
        setState(() => _hint = true);
        _hintTimer = Timer(const Duration(seconds: 9), () {
          if (mounted) setState(() => _hint = false);
        });
      });
    }
  }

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
    _hintTimer?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  void _open(String? ask) {
    setState(() => _hint = false);
    AssistantLauncher.open(context, ask: ask);
  }

  void _settle(Size size, double safeBottom) {
    setState(() {
      final at = _drag!;
      _left = at.dx + _size / 2 < size.width / 2;
      final fromBottom = size.height - safeBottom - at.dy - _size;
      _bottom = fromBottom.clamp(80, size.height - 200);
      _drag = null;
    });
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
        final mover = _todayMover(context);
        final hint = _hint && !hidden && _drag == null && mover != null;
        const hintWidth = 230.0;
        final restLeft = _left ? 14.0 : size.width - _size - 14;
        final left =
            _drag?.dx ?? (hint && !_left ? restLeft - hintWidth - 8 : restLeft);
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
                onTap: () => _open(hint ? mover.$2 : null),
                onPanStart: (d) => setState(() => _drag = Offset(left, top)),
                onPanUpdate: (d) => setState(() => _drag = _drag! + d.delta),
                onPanEnd: (_) => _settle(size, safeBottom),
                child: Semantics(
                  key: const Key('assistant-bubble'),
                  button: true,
                  label: context.t('اسأل ليلى', 'Ask Layla'),
                  child: _BubbleRow(
                    onLeft: _left,
                    pulse: _pulse,
                    size: _size,
                    hint: hint ? mover.$1 : null,
                    hintWidth: hintWidth,
                    onCloseHint: () => setState(() => _hint = false),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BubbleRow extends StatelessWidget {
  const _BubbleRow({
    super.key,
    required this.onLeft,
    required this.pulse,
    required this.size,
    required this.hint,
    required this.hintWidth,
    required this.onCloseHint,
  });

  final bool onLeft;
  final Animation<double> pulse;
  final double size;

  final String? hint;
  final double hintWidth;
  final VoidCallback onCloseHint;

  @override
  Widget build(BuildContext context) {
    final hint = this.hint;
    return Row(
      textDirection: onLeft ? TextDirection.ltr : TextDirection.rtl,
      mainAxisSize: MainAxisSize.min,
      children: [
        _BubbleFace(pulse: pulse, size: size),
        if (hint != null) ...[
          const SizedBox(width: 8),
          _HintBalloon(width: hintWidth, text: hint, onClose: onCloseHint),
        ],
      ],
    );
  }
}

class _HintBalloon extends StatelessWidget {
  const _HintBalloon({
    super.key,
    required this.width,
    required this.text,
    required this.onClose,
  });

  final double width;
  final String text;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutBack,
      builder: (context, v, child) => Opacity(
        opacity: v.clamp(0, 1),
        child: Transform.scale(scale: 0.8 + 0.2 * v, child: child),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          key: const Key('assistant-hint'),
          width: width,
          padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 4, 10),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Brand.gold.withValues(alpha: 0.45)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.16),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    height: 1.4,
                  ),
                ),
              ),
              GestureDetector(
                onTap: onClose,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    LucideIcons.x,
                    size: 14,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BubbleFace extends StatelessWidget {
  const _BubbleFace({super.key, required this.pulse, required this.size});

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
              builder: (context) => AssistantMascot(
                size: size - 5,
                thinking: context.select((AssistantCubit c) => c.state.sending),
              ),
            ),
          ),
          const PositionedDirectional(top: -2, end: -2, child: _AiBadge()),
        ],
      ),
    );
  }
}

class _AiBadge extends StatelessWidget {
  const _AiBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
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
    );
  }
}

class AssistantPanel extends StatefulWidget {
  const AssistantPanel({super.key, this.scroll});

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
                    : _Messages(state: state, scroll: _scroll, onPick: _send),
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
              _Composer(
                controller: _input,
                sending: state.sending,
                onSend: _send,
              ),
              const _Disclaimer(),
            ],
          );
        },
      ),
    );
  }
}

class _Messages extends StatelessWidget {
  const _Messages({
    super.key,
    required this.state,
    required this.scroll,
    required this.onPick,
  });

  final AssistantState state;
  final ScrollController scroll;
  final void Function(String) onPick;

  @override
  Widget build(BuildContext context) {
    return SelectionArea(
      child: ListView.builder(
        controller: scroll,
        padding: const EdgeInsets.all(16),
        itemCount: state.entries.length + 1,
        itemBuilder: (context, i) {
          if (i < state.entries.length) {
            return _Bubble(index: i, entry: state.entries[i]);
          }
          if (state.sending) return const _Typing();
          final last = state.entries.last;
          if (last.fromUser) return const SizedBox.shrink();
          return _FollowUps(
            options: followUps(context, last.steps, last.suggestions),
            onPick: onPick,
          );
        },
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    super.key,
    required this.controller,
    required this.sending,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool sending;
  final void Function([String?]) onSend;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 4,
              maxLength: 2000,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              decoration: InputDecoration(
                hintText: context.t(
                  'اسأل عن الأسعار أو قول عندك ايه...',
                  'Ask about prices or tell me what you own...',
                ),
                counterText: '',
                isDense: true,
                filled: true,
                fillColor: scheme.surfaceContainerHigh,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: sending ? null : onSend,
            icon: const Icon(LucideIcons.sendHorizontalDir),
          ),
        ],
      ),
    );
  }
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Text(
        context.t(
          'ليلى بتشرح الأرقام وبس، مش نصيحة بيع أو شرا.',
          'Layla explains numbers only; it is not advice to buy or sell.',
        ),
        style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
        textAlign: TextAlign.center,
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
      child: Row(
        children: [
          AssistantMascot(
            size: 44,
            thinking: context.select((AssistantCubit c) => c.state.sending),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.t('ليلى', 'Layla'),
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Text(
                    context.select((AssistantCubit c) => c.state.sending)
                        ? context.t('بتشتغل على طلبك...', 'Working on it...')
                        : context.t(
                            'مساعدتك الذكية · شايفة الأسعار ومحفظتك',
                            'Your AI assistant · sees prices and your portfolio',
                          ),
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
            key: const Key('chat-history'),
            tooltip: context.t('المحادثات القديمة', 'Past chats'),
            icon: const Icon(LucideIcons.history, size: 20),
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              isScrollControlled: true,
              builder: (_) => BlocProvider.value(
                value: context.read<AssistantCubit>(),
                child: const _HistorySheet(),
              ),
            ),
          ),
          IconButton(
            tooltip: context.t('محادثة جديدة', 'New chat'),
            icon: const Icon(LucideIcons.squarePen, size: 20),
            onPressed: context.read<AssistantCubit>().newChat,
          ),
          IconButton(
            tooltip: context.t('اقفل', 'Close'),
            icon: const Icon(LucideIcons.x, size: 20),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({super.key, required this.scroll, required this.onPick});

  final ScrollController scroll;
  final void Function(String) onPick;

  String _greeting(BuildContext context) {
    final h = DateTime.now().hour;
    final user = context.select((AuthCubit? c) => c?.state.user);
    final name = user?.name.split(' ').first;
    final hi = h < 12
        ? context.t('صباح الخير', 'Good morning')
        : h < 18
        ? context.t('أهلاً', 'Hello')
        : context.t('مساء الخير', 'Good evening');
    if (name == null || name.isEmpty) return hi;
    return context.isEn ? '$hi, $name' : '$hi يا $name';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final mover = _todayMover(context);
    return ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      children: [
        const Center(child: AssistantMascot(size: 96)),
        const SizedBox(height: 18),
        Text(
          _greeting(context),
          textAlign: TextAlign.center,
          style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          context.t(
            'أنا ليلى، مساعدتك في دهبي. بشوف الأسعار لحظة بلحظة وبفهم محفظتك. اسألني أي حاجة، أو قولي عندك ايه وأنا أجهزهولك.',
            'I am Layla, your Dahaby assistant. I watch prices live and understand your portfolio. Ask me anything, or tell me what you own and I will set it up.',
          ),
          textAlign: TextAlign.center,
          style: text.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.55,
          ),
        ),
        if (mover != null) ...[
          const SizedBox(height: 16),
          _InsightCard(text: mover.$1, ask: mover.$2, onPick: onPick),
        ],
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (icon, s) in _suggestions(context))
              ActionChip(
                avatar: Icon(icon, size: 16, color: scheme.primary),
                label: Text(s),
                shape: const StadiumBorder(),
                side: BorderSide(color: scheme.outlineVariant),
                backgroundColor: scheme.surfaceContainerLowest,
                onPressed: () => onPick(s),
              ),
          ],
        ),
      ],
    );
  }
}

(String, String)? _todayMover(BuildContext context) {
  final snap = context.select((PricesCubit? c) => c?.state.snapshot);
  if (snap == null) return null;
  (String, double)? best;
  for (final id in const ['gold21', 'USD', 'gold24', 'EUR', 'silver999']) {
    final pct = snap.quote(id)?.changePct;
    if (pct == null) continue;
    if (best == null || pct.abs() > best.$2.abs()) best = (id, pct);
  }
  if (best == null) return null;
  final (id, pct) = best;
  final name = context.assetName(id);
  final up = pct >= 0;
  final p = '${pct.abs().toStringAsFixed(2)}%';
  return (
    context.t(
      'أكبر حركة النهارده: $name ${up ? 'طالع' : 'نازل'} $p عن قفل امبارح.',
      'Biggest move today: $name is ${up ? 'up' : 'down'} $p from yesterday\'s close.',
    ),
    context.t(
      'ليه $name ${up ? 'طلع' : 'نزل'} النهارده؟',
      'Why did $name move today?',
    ),
  );
}

class _InsightCard extends StatelessWidget {
  const _InsightCard({
    super.key,
    required this.text,
    required this.ask,
    required this.onPick,
  });

  final String text;
  final String ask;
  final void Function(String) onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Brand.gold.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => onPick(ask),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(LucideIcons.zap, color: Brand.gold),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      text,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      ask,
                      style: TextStyle(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                context.isEn
                    ? LucideIcons.chevronRight
                    : LucideIcons.chevronLeft,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FollowUps extends StatelessWidget {
  const _FollowUps({super.key, required this.options, required this.onPick});

  final List<FollowUp> options;
  final void Function(String) onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final o in options)
            ActionChip(
              key: Key('follow-${o.label}'),
              avatar: Icon(
                LucideIcons.cornerDownLeft,
                size: 14,
                color: scheme.primary,
              ),
              label: Text(o.label),
              shape: const StadiumBorder(),
              side: BorderSide(color: scheme.primary.withValues(alpha: 0.35)),
              backgroundColor: scheme.primary.withValues(alpha: 0.06),
              onPressed: () => onPick(o.prompt),
            ),
        ],
      ),
    );
  }
}

class _Typing extends StatefulWidget {
  const _Typing({super.key});

  @override
  State<_Typing> createState() => _TypingState();
}

class _TypingState extends State<_Typing> {
  static const _lines = [
    ('بيقرا سؤالك...', 'Reading your question...'),
    ('بيشوف الأسعار دلوقتي...', 'Checking live prices...'),
    ('بيراجع محفظتك...', 'Looking at your portfolio...'),
    ('بيحسب...', 'Working it out...'),
    ('بيكتب الرد...', 'Writing the answer...'),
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
          const AssistantMascot(size: 30, thinking: true),
          const SizedBox(width: 10),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: Text(
              context.t(_lines[_i].$1, _lines[_i].$2),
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
  const _Bubble({super.key, required this.index, required this.entry});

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
                    const AssistantMascot(size: 24),
                    for (final step in entry.steps) _StepChip(step),
                  ],
                ),
              ),
            Container(
              margin: const EdgeInsets.symmetric(vertical: 4),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: user ? scheme.onSurface : scheme.surfaceContainerLowest,
                border: user ? null : Border.all(color: scheme.outlineVariant),
                borderRadius: BorderRadiusDirectional.only(
                  topStart: const Radius.circular(18),
                  topEnd: const Radius.circular(18),
                  bottomStart: Radius.circular(user ? 18 : 4),
                  bottomEnd: Radius.circular(user ? 4 : 18),
                ),
              ),
              child: Text(
                entry.text,
                style: TextStyle(
                  color: user ? scheme.surface : scheme.onSurface,
                  height: 1.55,
                ),
              ),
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
    super.key,
    required this.index,
    required this.proposal,
    required this.status,
  });

  final int index;
  final Proposal proposal;
  final ProposalStatus status;

  String _describe(BuildContext context, List<Holding> holdings) {
    String label(Holding h) =>
        '${quantity(h.quantity)} ${h.asset == null ? '' : context.unitName(h.asset!)} ${context.assetName(h.assetId)}';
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
            : context.t(
                ' بسعر ${egp(h.buyPriceEgp)} جنيه للوحدة',
                ' at ${egp(h.buyPriceEgp)} EGP each',
              );
        return context.t('إضافة ${label(h)}$price', 'Add ${label(h)}$price');
      case ProposalType.remove:
        final h = find(proposal.holdingId);
        return context.t(
          'مسح ${h == null ? 'عنصر من المحفظة' : label(h)}',
          'Remove ${h == null ? 'a holding' : label(h)}',
        );
      case ProposalType.update:
        final h = find(proposal.holdingId);
        final c = proposal.changes;
        final parts = [
          if (c['quantity'] is num)
            '${context.t('الكمية', 'amount')} '
                '${quantity((c['quantity'] as num).toDouble())}',
          if (c['buyPriceEgp'] is num)
            '${context.t('سعر الشراء', 'buy price')} '
                '${egp((c['buyPriceEgp'] as num).toDouble())}',
          if (c['boughtOn'] is String)
            '${context.t('التاريخ', 'date')} ${c['boughtOn']}',
          if (c['note'] is String) context.t('الملاحظة', 'note'),
        ];
        return context.t(
          'تعديل ${h == null ? 'عنصر' : context.assetName(h.assetId)}: ${parts.join('، ')}',
          'Edit ${h == null ? 'holding' : context.assetName(h.assetId)}: ${parts.join(', ')}',
        );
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
                  child: Text(
                    _describe(context, holdings),
                    style: text.bodyMedium,
                  ),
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
                      child: Text(context.t('تجاهل', 'Dismiss')),
                    ),
                    FilledButton.tonal(
                      onPressed: () => cubit.confirm(index, proposal),
                      child: Text(context.t('تأكيد', 'Confirm')),
                    ),
                  ],
                ),
                ProposalStatus.applied => _Status(
                  context.t('اتسجل في المحفظة ✓', 'Saved to your portfolio ✓'),
                ),
                ProposalStatus.dismissed => _Status(
                  context.t('اتجاهل', 'Dismissed'),
                ),
                ProposalStatus.failed => _Status(
                  context.t(
                    'مبقاش ينفع، العنصر اتغير أو اتمسح',
                    'No longer possible; the holding changed or was removed',
                  ),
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
  const _Status(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Text(text, style: Theme.of(context).textTheme.labelLarge),
  );
}

class _StepChip extends StatelessWidget {
  const _StepChip(this.tool, {super.key});

  final String tool;

  static (IconData, String) describe(BuildContext context, String tool) =>
      switch (tool) {
        'get_prices' => (
          LucideIcons.chartCandlestick,
          context.t('شافت الأسعار', 'Checked prices'),
        ),
        'get_price_history' => (
          LucideIcons.chartSpline,
          context.t('راجعت التاريخ', 'Read history'),
        ),
        'get_portfolio' => (
          LucideIcons.wallet,
          context.t('فتحت محفظتك', 'Opened portfolio'),
        ),
        'get_breakeven' => (
          LucideIcons.target,
          context.t('حسبت نقطة التعادل', 'Break-even'),
        ),
        'convert' => (
          LucideIcons.arrowLeftRight,
          context.t('حوّلت العملة', 'Converted'),
        ),
        'propose_add_holding' => (
          LucideIcons.plus,
          context.t('جهّزت إضافة', 'Prepared add'),
        ),
        'propose_update_holding' => (
          LucideIcons.pencil,
          context.t('جهّزت تعديل', 'Prepared edit'),
        ),
        'propose_remove_holding' => (
          LucideIcons.trash2,
          context.t('جهّزت حذف', 'Prepared removal'),
        ),
        'web_search' => (
          LucideIcons.newspaper,
          context.t('دوّرت في الأخبار', 'Searched the news'),
        ),
        _ => (LucideIcons.wrench, tool),
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, label) = describe(context, tool);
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

class _HistorySheet extends StatefulWidget {
  const _HistorySheet({super.key});

  @override
  State<_HistorySheet> createState() => _HistorySheetState();
}

class _HistorySheetState extends State<_HistorySheet> {
  Future<void> _delete(Conversation c) async {
    await context.read<AssistantCubit>().deleteConversation(c.id);
    if (mounted) setState(() {});
  }

  void _open(Conversation c) {
    context.read<AssistantCubit>().open(c);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final chats = context.read<AssistantCubit>().history;
    final current = context.select(
      (AssistantCubit c) => c.state.conversationId,
    );
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                context.t('المحادثات القديمة', 'Past chats'),
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            if (chats.isEmpty)
              const _NoChats()
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: chats.length,
                  itemBuilder: (context, i) => _ChatTile(
                    chat: chats[i],
                    current: chats[i].id == current,
                    onOpen: () => _open(chats[i]),
                    onDelete: () => _delete(chats[i]),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NoChats extends StatelessWidget {
  const _NoChats({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      child: Text(
        context.t(
          'لسه مفيش محادثات. أي محادثة مع ليلى هتتحفظ هنا.',
          'No chats yet. Every chat with Layla is saved here.',
        ),
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({
    super.key,
    required this.chat,
    required this.current,
    required this.onOpen,
    required this.onDelete,
  });

  final Conversation chat;
  final bool current;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final when = DateFormat('d MMM · HH:mm', 'en_US').format(chat.updatedAt);
    return ListTile(
      selected: current,
      leading: const Icon(LucideIcons.messagesSquare, size: 20),
      title: Text(chat.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '$when · ${chat.messages.length} ${context.t('رسالة', 'messages')}',
        style: TextStyle(color: scheme.onSurfaceVariant),
      ),
      trailing: IconButton(
        tooltip: context.t('امسح', 'Delete'),
        icon: const Icon(LucideIcons.trash2, size: 18),
        onPressed: onDelete,
      ),
      onTap: onOpen,
    );
  }
}
