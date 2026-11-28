import 'dart:async';

import 'package:medibook/features/assistant/domain/chat_context.dart';
import 'package:medibook/features/assistant/domain/entities/chat_message.dart';
import 'package:medibook/features/assistant/domain/repositories/chat_repository.dart';

/// Repository chat giả: mỗi lần `send` trả về một StreamController để test tự đẩy chữ / lỗi.
/// CHỈ dùng cho test.
class FakeChatRepository implements ChatRepository {
  FakeChatRepository({this.isDemo = false});

  @override
  final bool isDemo;

  /// Các lần gọi `send` (history, context).
  final List<({List<ChatMessage> history, ChatContext context})> calls = [];

  /// Stream của từng lần gọi, theo thứ tự.
  final List<StreamController<String>> streams = [];

  StreamController<String> get last => streams.last;

  @override
  Stream<String> send({required List<ChatMessage> history, required ChatContext context}) {
    calls.add((history: history, context: context));
    // sync: true -> chữ / lỗi tới controller ngay khi test đẩy vào (không chờ microtask).
    final c = StreamController<String>(sync: true);
    streams.add(c);
    return c.stream;
  }
}
