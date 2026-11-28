import 'package:http/http.dart' as http;

import '../domain/chat_rules.dart';
import '../domain/repositories/chat_repository.dart';
import 'demo_chat_repository.dart';
import 'http_chat_repository.dart';

/// Chọn nguồn trả lời mặc định:
/// - chạy với `--dart-define=CHAT_SERVER_URL=https://...` -> máy chủ riêng;
/// - không truyền -> chế độ demo (không mạng, không khoá).
ChatRepository createDefaultChatRepository({String serverUrl = ChatRules.serverUrl}) {
  final url = serverUrl.trim();
  if (url.isEmpty) return DemoChatRepository();
  return HttpChatRepository(baseUrl: url, client: http.Client());
}
