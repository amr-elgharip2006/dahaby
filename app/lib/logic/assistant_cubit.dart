import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/assistant_repository.dart';
import 'portfolio_cubit.dart';

enum ProposalStatus { pending, applied, dismissed, failed }

/// One bubble in the chat. Assistant bubbles may carry proposals.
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

  /// What the agent did before answering, shown above its reply.
  final List<String> steps;

  /// What the agent suggests the user might ask next.
  final List<String> suggestions;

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
  });

  final List<ChatEntry> entries;
  final bool sending;

  /// Arabic error from the last attempt, shown under the chat.
  final String? error;

  /// The message that failed, so the input can offer it again.
  final String? failedText;

  @override
  List<Object?> get props => [entries, sending, error, failedText];
}

/// Runs the chat with the assistant agent and applies the portfolio changes
/// the user confirms.
class AssistantCubit extends Cubit<AssistantState> {
  AssistantCubit(this._repository, this._portfolio)
    : super(const AssistantState());

  final AssistantRepository _repository;
  final PortfolioCubit _portfolio;

  Future<void> send(String text) async {
    text = text.trim();
    if (text.isEmpty || state.sending) return;
    final entries = [...state.entries, ChatEntry(fromUser: true, text: text)];
    emit(AssistantState(entries: entries, sending: true));
    try {
      final reply = await _repository.ask([
        for (final e in entries)
          e.fromUser ? ChatTurn.user(e.text) : ChatTurn.assistant(e.text),
      ], _portfolio.state);
      if (isClosed) return;
      emit(
        AssistantState(
          entries: [
            ...entries,
            ChatEntry(
              fromUser: false,
              text: reply.text,
              proposals: reply.proposals,
              steps: reply.steps,
              suggestions: reply.suggestions,
            ),
          ],
        ),
      );
    } on AssistantException catch (e) {
      if (isClosed) return;
      // Drop the unanswered message so the conversation keeps alternating.
      emit(
        AssistantState(
          entries: state.entries.sublist(0, state.entries.length - 1),
          error: e.message,
          failedText: text,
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
      ),
    );
  }
}
