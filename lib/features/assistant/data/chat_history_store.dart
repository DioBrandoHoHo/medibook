import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/chat_rules.dart';
import '../domain/entities/chat_message.dart';

/// Lịch sử hội thoại lưu trên máy, mỗi tài khoản (uid) một bản riêng.
abstract interface class ChatHistoryStore {
  Future<List<ChatMessage>> load(String uid);

  /// Lưu, chỉ giữ [ChatRules.storeLimit] tin mới nhất.
  Future<void> save(String uid, List<ChatMessage> messages);

  Future<void> clear(String uid);
}

/// Giữ tối đa [ChatRules.storeLimit] tin mới nhất.
List<ChatMessage> trimHistory(List<ChatMessage> messages) =>
    messages.length <= ChatRules.storeLimit
        ? List.of(messages)
        : messages.sublist(messages.length - ChatRules.storeLimit);

/// Bản thật dùng `shared_preferences` (khoá `chat_history_<uid>`, JSON).
class PrefsChatHistoryStore implements ChatHistoryStore {
  Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  static String keyOf(String uid) => 'chat_history_$uid';

  @override
  Future<List<ChatMessage>> load(String uid) async {
    final raw = (await _prefs())?.getString(keyOf(uid));
    if (raw == null) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return list.map(ChatMessage.fromJson).whereType<ChatMessage>().toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> save(String uid, List<ChatMessage> messages) async {
    final data = trimHistory(messages).map((m) => m.toJson()).toList();
    await (await _prefs())?.setString(keyOf(uid), jsonEncode(data));
  }

  @override
  Future<void> clear(String uid) async => (await _prefs())?.remove(keyOf(uid));
}

/// Bản lưu trong bộ nhớ (dùng cho test).
class MemoryChatHistoryStore implements ChatHistoryStore {
  final Map<String, List<ChatMessage>> data = {};

  @override
  Future<List<ChatMessage>> load(String uid) async => List.of(data[uid] ?? const []);

  @override
  Future<void> save(String uid, List<ChatMessage> messages) async =>
      data[uid] = trimHistory(messages);

  @override
  Future<void> clear(String uid) async => data.remove(uid);
}
