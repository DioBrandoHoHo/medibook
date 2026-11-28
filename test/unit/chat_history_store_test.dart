import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:medibook/features/assistant/data/chat_history_store.dart';
import 'package:medibook/features/assistant/domain/chat_rules.dart';
import 'package:medibook/features/assistant/domain/entities/chat_message.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Kiểm thử lịch sử chat lưu trên máy (shared_preferences, theo uid).

ChatMessage _m(int i, {ChatMessageStatus status = ChatMessageStatus.done}) => ChatMessage(
      id: 'm$i',
      role: i.isEven ? ChatRole.user : ChatRole.assistant,
      text: 'tin $i',
      status: status,
      createdAt: DateTime(2026, 11, 28, 10, i % 60),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('lưu / đọc theo uid, mỗi uid riêng', () async {
    final store = PrefsChatHistoryStore();
    await store.save('u1', [_m(0), _m(1)]);
    await store.save('u2', [_m(2)]);

    final u1 = await store.load('u1');
    expect(u1.map((m) => m.text), ['tin 0', 'tin 1']);
    expect(u1[1].role, ChatRole.assistant);
    expect(u1[0].createdAt, DateTime(2026, 11, 28, 10, 0));
    expect((await store.load('u2')).single.text, 'tin 2');
    expect(await store.load('u3'), isEmpty);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('chat_history_u1'), isNotNull);
  });

  test('cắt còn 50 tin mới nhất', () async {
    final store = PrefsChatHistoryStore();
    await store.save('u1', [for (var i = 0; i < 60; i++) _m(i)]);
    final saved = await store.load('u1');
    expect(saved, hasLength(ChatRules.storeLimit));
    expect(saved.first.text, 'tin 10');
    expect(saved.last.text, 'tin 59');
  });

  test('clear() xoá đúng uid', () async {
    final store = PrefsChatHistoryStore();
    await store.save('u1', [_m(0)]);
    await store.save('u2', [_m(1)]);
    await store.clear('u1');
    expect(await store.load('u1'), isEmpty);
    expect(await store.load('u2'), hasLength(1));
  });

  test('dữ liệu hỏng -> rỗng, không lỗi', () async {
    SharedPreferences.setMockInitialValues({'chat_history_u1': '{không phải json'});
    expect(await PrefsChatHistoryStore().load('u1'), isEmpty);

    SharedPreferences.setMockInitialValues({
      'chat_history_u1': jsonEncode([
        {'id': 'x'},
        _m(0).toJson(),
      ]),
    });
    expect((await PrefsChatHistoryStore().load('u1')).single.text, 'tin 0');
  });

  test('tin đang hiện dở khi tắt app -> đọc lại là đã xong', () async {
    final store = PrefsChatHistoryStore();
    await store.save('u1', [_m(1, status: ChatMessageStatus.streaming)]);
    expect((await store.load('u1')).single.status, ChatMessageStatus.done);
  });

  test('MemoryChatHistoryStore cũng cắt còn 50 tin', () async {
    final store = MemoryChatHistoryStore();
    await store.save('u1', [for (var i = 0; i < 55; i++) _m(i)]);
    expect(await store.load('u1'), hasLength(ChatRules.storeLimit));
  });
}
