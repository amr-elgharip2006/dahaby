import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';

import '../config.dart';
import 'lang.dart';
import 'portfolio.dart';

enum ProposalType { add, update, remove }

/// A portfolio change the assistant suggested. Nothing changes until the
/// user confirms it in the app.
class Proposal extends Equatable {
  const Proposal({
    required this.id,
    required this.type,
    this.holding,
    this.holdingId,
    this.changes = const {},
  });

  final String id;
  final ProposalType type;

  /// For [ProposalType.add]: the new holding (its id is made on confirm).
  final Holding? holding;

  /// For update and remove: which holding.
  final String? holdingId;

  /// For update: the fields that change, as sent by the backend.
  final Map<String, dynamic> changes;

  static Proposal? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    if (id is! String) return null;
    switch (json['type']) {
      case 'add':
        final raw = json['holding'];
        if (raw is! Map) return null;
        final holding = Holding.fromJson({...raw, 'id': 'new'});
        if (holding == null) return null;
        return Proposal(id: id, type: ProposalType.add, holding: holding);
      case 'update':
        final changes = json['changes'];
        if (json['holdingId'] is! String || changes is! Map) return null;
        return Proposal(
          id: id,
          type: ProposalType.update,
          holdingId: json['holdingId'] as String,
          changes: Map<String, dynamic>.from(changes),
        );
      case 'remove':
        if (json['holdingId'] is! String) return null;
        return Proposal(
          id: id,
          type: ProposalType.remove,
          holdingId: json['holdingId'] as String,
        );
    }
    return null;
  }

  @override
  List<Object?> get props => [id, type, holding, holdingId, changes];
}

/// A next step the agent offers: the button shows [label] ("أحسبلك ...؟")
/// and tapping it sends [prompt] as the user's message.
class FollowUp extends Equatable {
  const FollowUp(this.label, [String? prompt]) : prompt = prompt ?? label;
  final String label;
  final String prompt;

  static FollowUp? fromJson(Object? j) {
    if (j is String && j.trim().isNotEmpty) return FollowUp(j.trim());
    if (j is! Map) return null;
    final label = j['label'];
    final prompt = j['prompt'];
    if (label is! String || label.trim().isEmpty) return null;
    return FollowUp(
      label.trim(),
      prompt is String && prompt.trim().isNotEmpty ? prompt.trim() : null,
    );
  }

  @override
  List<Object?> get props => [label, prompt];
}

class AgentReply {
  const AgentReply(
    this.text,
    this.proposals, [
    this.steps = const [],
    this.suggestions = const [],
  ]);
  final String text;
  final List<Proposal> proposals;

  /// The tools the agent used, in order (get_prices, convert, ...).
  final List<String> steps;

  /// Next steps the agent offers.
  final List<FollowUp> suggestions;
}

/// A message in the conversation sent to the backend.
class ChatTurn {
  const ChatTurn.user(this.text) : fromUser = true;
  const ChatTurn.assistant(this.text) : fromUser = false;

  final bool fromUser;
  final String text;

  Map<String, String> toJson() => {
    'role': fromUser ? 'user' : 'assistant',
    'content': text,
  };
}

class AssistantException implements Exception {
  const AssistantException(this.message);

  /// Arabic text to show the user.
  final String message;

  @override
  String toString() => 'AssistantException: $message';
}

/// Talks to the assistant agent on the Dahaby backend. The Claude key lives
/// on the server only.
class AssistantRepository {
  AssistantRepository({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: backendUrl,
              connectTimeout: const Duration(seconds: 10),
              // The agent may call several tools before it answers.
              receiveTimeout: const Duration(seconds: 150),
              headers: {if (appKey.isNotEmpty) 'x-app-key': appKey},
            ),
          );

  static const maxTurns = 20;
  final Dio _dio;

  Future<AgentReply> ask(List<ChatTurn> conversation, List<Holding> holdings) {
    return _post('/ai/agent', {
      'messages': [for (final t in _window(conversation)) t.toJson()],
      'lang': AppLang.isEnglish ? 'en' : 'ar',
      'portfolio': [for (final h in holdings) h.toJson()],
    });
  }

  /// A one-off look at the portfolio: break-even points, past ranges and
  /// what-if scenarios. Never advice or a forecast.
  Future<AgentReply> analysis(List<Holding> holdings) {
    return _post('/ai/analysis', {
      'lang': AppLang.isEnglish ? 'en' : 'ar',
      'portfolio': [for (final h in holdings) h.toJson()],
    });
  }

  /// The backend takes at most [maxTurns] messages, starting with the user.
  static List<ChatTurn> _window(List<ChatTurn> all) {
    var start = all.length > maxTurns ? all.length - maxTurns : 0;
    while (start < all.length && !all[start].fromUser) {
      start++;
    }
    return all.sublist(start);
  }

  Future<AgentReply> _post(String path, Map<String, dynamic> body) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(path, data: body);
      final data = res.data ?? const {};
      final text = data['text'];
      if (text is! String) {
        throw AssistantException(
          AppLang.t(
            'رد غير متوقع من السيرفر.',
            'Unexpected reply from the server.',
          ),
        );
      }
      final actions = data['actions'];
      final steps = data['steps'];
      final suggestions = data['suggestions'];
      return AgentReply(
        text,
        [
          if (actions is List)
            for (final p in actions.map(Proposal.fromJson)) ?p,
        ],
        [
          if (steps is List)
            for (final s in steps)
              if (s is String) s,
        ],
        [
          if (suggestions is List)
            for (final s in suggestions.take(3).map(FollowUp.fromJson)) ?s,
        ],
      );
    } on DioException catch (e) {
      throw AssistantException(_messageFor(e));
    }
  }

  static String _messageFor(DioException e) {
    final status = e.response?.statusCode;
    return switch (status) {
      null => AppLang.t(
        'مش قادرين نوصل للمساعد. اتأكد من الإنترنت وجرب تاني.',
        "Can't reach the assistant. Check your connection and try again.",
      ),
      429 => AppLang.t(
        'استخدمت المساعد كتير الساعة دي. جرب كمان شوية.',
        'You used the assistant a lot this hour. Try again soon.',
      ),
      422 => AppLang.t(
        'المساعد مش هيقدر يجاوب على ده. جرب تسأل بطريقة تانية.',
        "The assistant can't answer that. Try asking another way.",
      ),
      503 => AppLang.t(
        'المساعد مش متاح دلوقتي. جرب كمان شوية.',
        'The assistant is not available right now. Try again soon.',
      ),
      _ => AppLang.t(
        'حصلت مشكلة في المساعد ($status). جرب تاني.',
        'The assistant had a problem ($status). Try again.',
      ),
    };
  }
}
