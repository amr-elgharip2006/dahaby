import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/assistant_repository.dart';
import '../data/chat_store.dart';
import 'portfolio_cubit.dart';

enum ProposalStatus { pending, applied, dismissed, failed }

class ChatEntry extends Equatable {
  const ChatEntry({
    required this.fromUser,
    required this.text,
    this.proposals = const [],
    this.status = const {},
    this.steps = const [],
    this.suggestions = const [],
  });

  final bool fromUser;
  final String text;
  final List<Proposal> proposals;
  final Map<String, ProposalStatus> status;

  final List<String> steps;

  final List<FollowUp> suggestions;

  ProposalStatus statusOf(Proposal p) => status[p.id] ?? ProposalStatus.pending;

  ChatEntry withStatus(String proposalId, ProposalStatus s) => ChatEntry(
    fromUser: fromUser,
    text: text,
    proposals: proposals,
    status: {...status, proposalId: s},
    steps: steps,
    suggestions: suggestions,
  );

  @override
  List<Object?> get props => [
    fromUser,
    text,
    proposals,
    status,
    steps,
    suggestions,
  ];
}

class AssistantState extends Equatable {
  const AssistantState({
    this.entries = const [],
    this.sending = false,
    this.error,
    this.failedText,
    this.conversationId,
  });

  final List<ChatEntry> entries;
  final bool sending;

  final String? error;

  final String? failedText;

  final String? conversationId;

  @override
  List<Object?> get props => [
    entries,
    sending,
    error,
    failedText,
    conversationId,
  ];
}

class AssistantCubit extends Cubit<AssistantState> {
  AssistantCubit(this._repository, this._portfolio, {ChatStore? chats})
    : _chats = chats ?? MemoryChatStore(),
      super(const AssistantState());

  final AssistantRepository _repository;
  final PortfolioCubit _portfolio;
  final ChatStore _chats;
  String? _userId;

  List<Conversation> get history {
    final user = _userId;
    return user == null ? const [] : _chats.read(user);
  }

  void useAccount(String? userId) {
    _userId = userId;
    emit(const AssistantState());
  }

  void newChat() => emit(const AssistantState());

  void open(Conversation conversation) => emit(
    AssistantState(
      conversationId: conversation.id,
      entries: [
        for (final m in conversation.messages)
          ChatEntry(fromUser: m.fromUser, text: m.text),
      ],
    ),
  );

  Future<void> deleteConversation(String id) async {
    final user = _userId;
    if (user == null) return;
    await _chats.delete(user, id);
    if (state.conversationId == id) newChat();
  }

  Future<void> send(String text) async {
    text = text.trim();
    if (text.isEmpty || state.sending) return;
    final entries = [...state.entries, ChatEntry(fromUser: true, text: text)];
    final id =
        state.conversationId ??
        DateTime.now().microsecondsSinceEpoch.toString();
    emit(AssistantState(entries: entries, sending: true, conversationId: id));
    try {
      final reply = await _repository.ask([
        for (final e in entries)
          e.fromUser ? ChatTurn.user(e.text) : ChatTurn.assistant(e.text),
      ], _portfolio.state);
      if (isClosed) return;
      final answered = [
        ...entries,
        ChatEntry(
          fromUser: false,
          text: reply.text,
          proposals: reply.proposals,
          steps: reply.steps,
          suggestions: reply.suggestions,
        ),
      ];
      emit(AssistantState(entries: answered, conversationId: id));
      await _save(id, answered);
    } on AssistantException catch (e) {
      if (isClosed) return;
      emit(
        AssistantState(
          entries: state.entries.sublist(0, state.entries.length - 1),
          error: e.message,
          failedText: text,
          conversationId: state.entries.length > 1 ? id : null,
        ),
      );
    }
  }

  Future<void> confirm(int entryIndex, Proposal p) async {
    final ok = await _portfolio.apply(p);
    _mark(entryIndex, p, ok ? ProposalStatus.applied : ProposalStatus.failed);
  }

  void dismiss(int entryIndex, Proposal p) =>
      _mark(entryIndex, p, ProposalStatus.dismissed);

  void clear() => emit(const AssistantState());

  void _mark(int index, Proposal p, ProposalStatus s) {
    if (isClosed || index >= state.entries.length) return;
    final entries = [...state.entries];
    entries[index] = entries[index].withStatus(p.id, s);
    emit(
      AssistantState(
        entries: entries,
        sending: state.sending,
        error: state.error,
        failedText: state.failedText,
        conversationId: state.conversationId,
      ),
    );
  }

  Future<void> _save(String id, List<ChatEntry> entries) async {
    final user = _userId;
    if (user == null || entries.isEmpty) return;
    final first = entries.firstWhere((e) => e.fromUser).text;
    await _chats.save(
      user,
      Conversation(
        id: id,
        title: first.length > 60 ? '${first.substring(0, 60)}…' : first,
        updatedAt: DateTime.now(),
        messages: [
          for (final e in entries)
            SavedMessage(fromUser: e.fromUser, text: e.text),
        ],
      ),
    );
  }
}
