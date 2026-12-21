import 'package:dahaby/data/chat_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('chats stay after the app is reopened', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await PrefsChatStore(prefs).save(
      'u1',
      Conversation(
        id: 'c1',
        title: 'gold today',
        updatedAt: DateTime(2026, 12, 20),
        messages: const [
          SavedMessage(fromUser: true, text: 'gold today'),
          SavedMessage(fromUser: false, text: 'up 1%'),
        ],
      ),
    );

    final reopened = PrefsChatStore(await SharedPreferences.getInstance());
    final chats = reopened.read('u1');
    expect(chats.single.title, 'gold today');
    expect(chats.single.messages.last.text, 'up 1%');
    expect(reopened.read('u2'), isEmpty);

    await reopened.delete('u1', 'c1');
    expect(reopened.read('u1'), isEmpty);
  });
}
