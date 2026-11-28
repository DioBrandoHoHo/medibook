/// Ai gửi tin nhắn.
enum ChatRole { user, assistant }

/// Trạng thái một tin nhắn.
enum ChatMessageStatus { sending, streaming, done, error }

/// Một tin nhắn trong khung chat.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.status,
    required this.createdAt,
    this.interrupted = false,
  });

  final String id;
  final ChatRole role;
  final String text;
  final ChatMessageStatus status;
  final DateTime createdAt;

  /// true = câu trả lời đang hiện dở thì bị lỗi (vẫn giữ phần chữ đã nhận).
  final bool interrupted;

  bool get isUser => role == ChatRole.user;

  ChatMessage copyWith({String? text, ChatMessageStatus? status, bool? interrupted}) => ChatMessage(
        id: id,
        role: role,
        text: text ?? this.text,
        status: status ?? this.status,
        createdAt: createdAt,
        interrupted: interrupted ?? this.interrupted,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role.name,
        'text': text,
        'status': status.name,
        'createdAt': createdAt.millisecondsSinceEpoch,
        if (interrupted) 'interrupted': true,
      };

  /// Đọc từ JSON; dữ liệu hỏng -> null.
  static ChatMessage? fromJson(Object? json) {
    if (json is! Map) return null;
    final role = ChatRole.values.where((r) => r.name == json['role']).firstOrNull;
    final status = ChatMessageStatus.values.where((s) => s.name == json['status']).firstOrNull;
    final id = json['id'];
    final text = json['text'];
    final created = json['createdAt'];
    if (role == null || status == null || id is! String || text is! String || created is! int) {
      return null;
    }
    return ChatMessage(
      id: id,
      role: role,
      text: text,
      // Tin đang chạy dở khi tắt app coi như đã xong.
      status: status == ChatMessageStatus.streaming || status == ChatMessageStatus.sending
          ? ChatMessageStatus.done
          : status,
      createdAt: DateTime.fromMillisecondsSinceEpoch(created),
      interrupted: json['interrupted'] == true,
    );
  }
}
