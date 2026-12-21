import 'package:dahaby/data/assistant_repository.dart';
import 'package:dahaby/data/chat_store.dart';
import 'package:dahaby/data/portfolio.dart';
import 'package:dahaby/logic/assistant_cubit.dart';
import 'package:dahaby/logic/portfolio_cubit.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryStore implements PortfolioStore {
  List<Holding> saved = const [];
  @override
  List<Holding> read() => saved;
  @override
  Future<void> write(List<Holding> holdings) async => saved = holdings;
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.answer);
  final ResponseBody Function(RequestOptions) answer;
  final sent = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? body,
    Future<void>? cancel,
  ) async {
    sent.add(options);
    return answer(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(String body, [int status = 200]) => ResponseBody.fromString(
  body,
  status,
  headers: {
    Headers.contentTypeHeader: ['application/json; charset=utf-8'],
  },
);

void main() {
  test('sends the conversation and portfolio, and reads proposals', () async {
    final adapter = _FakeAdapter(
      (_) => _json(
        '{"text":"جهزت لك الإضافة","actions":[{"id":"p1","type":"add",'
        '"holding":{"assetId":"gold21","quantity":10,"buyPriceEgp":4500}},'
        '{"id":"p2","type":"explode"}],'
        '"steps":["get_prices","propose_add_holding",7]}',
      ),
    );
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = adapter;
    final repo = AssistantRepository(dio: dio);
    final portfolio = PortfolioCubit(_MemoryStore());
    final cubit = AssistantCubit(repo, portfolio);

    await cubit.send('عندي 10 جرام 21');
    final sent = adapter.sent.single;
    expect(sent.path, '/ai/agent');
    expect((sent.data as Map)['messages'], [
      {'role': 'user', 'content': 'عندي 10 جرام 21'},
    ]);

    final reply = cubit.state.entries.last;
    expect(reply.fromUser, isFalse);
    expect(reply.steps, ['get_prices', 'propose_add_holding']);
    expect(reply.proposals.single.type, ProposalType.add);

    await cubit.confirm(1, reply.proposals.single);
    expect(portfolio.state.single.quantity, 10);
    expect(
      cubit.state.entries.last.statusOf(reply.proposals.single),
      ProposalStatus.applied,
    );
  });

  test('a failed message is taken back and offered again', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = _FakeAdapter(
        (_) => _json('{"error":"too many"}', 429),
      );
    final cubit = AssistantCubit(
      AssistantRepository(dio: dio),
      PortfolioCubit(_MemoryStore()),
    );
    await cubit.send('سؤال');
    expect(cubit.state.entries, isEmpty);
    expect(cubit.state.error, contains('كتير'));
    expect(cubit.state.failedText, 'سؤال');
  });

  test('only the last 20 turns are sent, starting with the user', () async {
    final adapter = _FakeAdapter((_) => _json('{"text":"تمام","actions":[]}'));
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = adapter;
    final repo = AssistantRepository(dio: dio);
    final turns = [
      for (var i = 0; i < 21; i++)
        i.isEven ? ChatTurn.user('q$i') : ChatTurn.assistant('a$i'),
    ];
    await repo.ask(turns, const []);
    final messages = (adapter.sent.single.data as Map)['messages'] as List;
    expect(messages.length, 19);
    expect((messages.first as Map)['role'], 'user');
    expect((messages.last as Map)['content'], 'q20');
  });

  test('saves each chat and opens an old one to continue it', () async {
    var n = 0;
    final adapter = _FakeAdapter((_) => _json('{"text":"reply ${++n}"}'));
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = adapter;
    final chats = MemoryChatStore();
    final cubit = AssistantCubit(
      AssistantRepository(dio: dio),
      PortfolioCubit(_MemoryStore()),
      chats: chats,
    )..useAccount('u1');

    await cubit.send('first question');
    cubit.newChat();
    await cubit.send('second question');

    final history = cubit.history;
    expect(history.length, 2);
    expect(history.first.title, 'second question');
    expect(history.last.messages.length, 2);

    cubit.open(history.last);
    expect(cubit.state.entries.first.text, 'first question');
    await cubit.send('follow up');
    expect(cubit.history.length, 2);
    expect(cubit.history.first.messages.length, 4);

    await cubit.deleteConversation(cubit.history.first.id);
    expect(cubit.history.length, 1);
    expect(cubit.state.entries, isEmpty);

    cubit.useAccount('u2');
    expect(cubit.history, isEmpty);
  });
}
