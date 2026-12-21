import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class SavedMessage {
  const SavedMessage({required this.fromUser, required this.text});

  final bool fromUser;
  final String text;

  Map<String, Object> toJson() => {'fromUser': fromUser, 'text': text};

  static SavedMessage? fromJson(Object? json) {
    if (json is! Map) return null;
    final text = json['text'];
    if (text is! String) return null;
    return SavedMessage(fromUser: json['fromUser'] == true, text: text);
  }
}

class Conversation {
  const Conversation({
    required this.id,
    required this.title,
    required this.updatedAt,
    required this.messages,
  });

  final String id;
  final String title;
  final DateTime updatedAt;
  final List<SavedMessage> messages;

  Map<String, Object> toJson() => {
    'id': id,
    'title': title,
    'updatedAt': updatedAt.toIso8601String(),
    'messages': [for (final m in messages) m.toJson()],
  };

  static Conversation? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final title = json['title'];
    final updated = DateTime.tryParse('${json['updatedAt']}');
    final messages = json['messages'];
    if (id is! String || title is! String || updated == null) return null;
    if (messages is! List) return null;
    return Conversation(
      id: id,
      title: title,
      updatedAt: updated,
      messages: [for (final m in messages.map(SavedMessage.fromJson)) ?m],
    );
  }
}

abstract class ChatStore {
  List<Conversation> read(String userId);
  Future<void> save(String userId, Conversation conversation);
  Future<void> delete(String userId, String conversationId);
}

class PrefsChatStore implements ChatStore {
  PrefsChatStore(this._prefs);

  static const maxConversations = 50;
  final SharedPreferences _prefs;

  String _key(String userId) => 'chats:$userId';

  @override
  List<Conversation> read(String userId) {
    final raw = _prefs.getString(_key(userId));
    if (raw == null) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      final all = [for (final c in list.map(Conversation.fromJson)) ?c];
      return all..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    } on FormatException {
      return const [];
    }
  }

  @override
  Future<void> save(String userId, Conversation conversation) {
    final rest = read(userId).where((c) => c.id != conversation.id);
    final all = [conversation, ...rest].take(maxConversations);
    return _write(userId, all);
  }

  @override
  Future<void> delete(String userId, String conversationId) =>
      _write(userId, read(userId).where((c) => c.id != conversationId));

  Future<void> _write(String userId, Iterable<Conversation> all) => _prefs
      .setString(_key(userId), jsonEncode([for (final c in all) c.toJson()]));
}

class MemoryChatStore implements ChatStore {
  final Map<String, List<Conversation>> _byUser = {};

  @override
  List<Conversation> read(String userId) =>
      [...?_byUser[userId]]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  @override
  Future<void> save(String userId, Conversation conversation) async {
    _byUser[userId] = [
      conversation,
      ...read(userId).where((c) => c.id != conversation.id),
    ];
  }

  @override
  Future<void> delete(String userId, String conversationId) async {
    _byUser[userId] = read(
      userId,
    ).where((c) => c.id != conversationId).toList();
  }
}
