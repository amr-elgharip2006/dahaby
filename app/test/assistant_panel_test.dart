import 'package:dahaby/data/assistant_repository.dart';
import 'package:dahaby/data/chat_store.dart';
import 'package:dahaby/data/portfolio.dart';
import 'package:dahaby/logic/assistant_cubit.dart';
import 'package:dahaby/logic/portfolio_cubit.dart';
import 'package:dahaby/ui/assistant_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryStore implements PortfolioStore {
  @override
  List<Holding> read() => const [];
  @override
  Future<void> write(List<Holding> holdings) async {}
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('one swipe scrolls a long reply from Layla', (tester) async {
    final portfolio = PortfolioCubit(_MemoryStore());
    final cubit = AssistantCubit(
      AssistantRepository(),
      portfolio,
      chats: MemoryChatStore(),
    );
    addTearDown(cubit.close);
    addTearDown(portfolio.close);
    final long = List.filled(120, 'Gold went up today by a little.').join(' ');
    cubit.open(
      Conversation(
        id: 'c1',
        title: 'gold',
        updatedAt: DateTime(2026, 12, 21),
        messages: [
          const SavedMessage(fromUser: true, text: 'gold?'),
          SavedMessage(fromUser: false, text: long),
        ],
      ),
    );
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: portfolio),
          BlocProvider.value(value: cubit),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => AssistantLauncher.open(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await _settle(tester);

    final list = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    final position = tester.state<ScrollableState>(list).position;
    position.jumpTo(0);
    await tester.pump();
    final middle = tester.getCenter(list);
    expect(
      tester
          .hitTestOnBinding(middle)
          .path
          .any((e) => e.target is RenderParagraph),
      isTrue,
    );

    await tester.dragFrom(middle, const Offset(0, -300));
    await _settle(tester);
    final down = position.pixels;
    expect(down, greaterThan(200));

    await tester.dragFrom(middle, const Offset(0, 200));
    await _settle(tester);
    expect(position.pixels, lessThan(down));
  });
}
