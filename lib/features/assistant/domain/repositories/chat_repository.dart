import '../chat_context.dart';
import '../entities/chat_message.dart';

/// Nguồn câu trả lời của trợ lý.
abstract interface class ChatRepository {
  /// true = câu trả lời mẫu, không dùng AI thật.
  bool get isDemo;

  /// Gửi [history] (tin cuối là câu hỏi mới) và nhận câu trả lời từng đoạn chữ.
  Stream<String> send({required List<ChatMessage> history, required ChatContext context});
}
