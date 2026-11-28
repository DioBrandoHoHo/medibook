import '../../../core/constants/app_strings.dart';
import '../../../core/errors/app_failure.dart';

/// Lỗi riêng của Trợ lý MediBook.
///
/// `AppFailure` là `sealed class` nên không thể kế thừa từ file khác. Vì vậy lỗi chat dùng
/// `NetworkFailure` sẵn có cho mất mạng, còn các lỗi khác là [ChatFailure] (cũng implements
/// `Exception`) – không phải sửa `app_failure.dart`.
sealed class ChatFailure implements Exception {
  const ChatFailure(this.message, {this.canRetry = true});

  final String message;

  /// Có hiện nút "Thử lại" hay không.
  final bool canRetry;

  @override
  String toString() => '$runtimeType: $message';
}

/// Hết lượt hỏi trong ngày (HTTP 429).
class ChatLimitFailure extends ChatFailure {
  ChatLimitFailure([int? limit])
      : super(AppStrings.chatErrLimit(limit), canRetry: false);
}

/// Phiên đăng nhập hết hạn (HTTP 401).
class ChatSessionFailure extends ChatFailure {
  const ChatSessionFailure() : super(AppStrings.chatErrSession, canRetry: false);
}

/// Trợ lý phản hồi quá lâu.
class ChatTimeoutFailure extends ChatFailure {
  const ChatTimeoutFailure() : super(AppStrings.chatErrTimeout);
}

/// Máy chủ lỗi (HTTP 5xx / dữ liệu hỏng).
class ChatUnavailableFailure extends ChatFailure {
  const ChatUnavailableFailure() : super(AppStrings.chatErrUnavailable);
}

/// Đổi lỗi bất kỳ thành (thông báo, có thử lại không).
({String message, bool canRetry}) describeChatError(Object error) => switch (error) {
      ChatFailure(:final message, :final canRetry) => (message: message, canRetry: canRetry),
      NetworkFailure() => (message: AppStrings.chatErrNetwork, canRetry: true),
      AppFailure(:final message) => (message: message, canRetry: true),
      _ => (message: AppStrings.chatErrUnavailable, canRetry: true),
    };
