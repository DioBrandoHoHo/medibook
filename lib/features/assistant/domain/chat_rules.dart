/// Hằng số của Trợ lý MediBook.
abstract final class ChatRules {
  /// Số ký tự tối đa của một câu hỏi.
  static const maxInput = 500;

  /// Số tin gần nhất gửi kèm làm ngữ cảnh hội thoại.
  static const historyLimit = 10;

  /// Số tin tối đa lưu trên máy (bỏ tin cũ nhất).
  static const storeLimit = 50;

  /// Không có đoạn chữ mới trong chừng này -> báo quá thời gian.
  static const timeout = Duration(seconds: 30);

  /// Server URL truyền bằng `--dart-define=CHAT_SERVER_URL=https://...`.
  /// Rỗng = chế độ demo.
  static const serverUrl = String.fromEnvironment('CHAT_SERVER_URL');
}
