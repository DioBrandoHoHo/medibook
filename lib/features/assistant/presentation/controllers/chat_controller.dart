import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/constants/app_strings.dart';
import '../../data/chat_history_store.dart';
import '../../domain/chat_context.dart';
import '../../domain/chat_failures.dart';
import '../../domain/chat_rules.dart';
import '../../domain/entities/chat_message.dart';
import '../../domain/repositories/chat_repository.dart';

/// Trạng thái khung chat của Trợ lý MediBook.
class ChatController extends ChangeNotifier {
  ChatController({
    required this.repository,
    required this.store,
    ChatContext Function()? context,
    DateTime Function()? clock,
    this.timeout = ChatRules.timeout,
  })  : _context = context ?? (() => ChatContext.empty),
        _clock = clock ?? DateTime.now;

  final ChatRepository repository;
  final ChatHistoryStore store;
  final ChatContext Function() _context;
  final DateTime Function() _clock;

  /// Không có đoạn chữ mới trong chừng này -> lỗi quá thời gian.
  final Duration timeout;

  String? _uid;
  List<ChatMessage> _messages = const [];
  bool _loaded = false;
  bool _isSending = false;
  String? _errorMessage;
  bool _canRetry = false;
  StreamSubscription<String>? _subscription;
  Timer? _timer;
  bool _disposed = false;
  int _seq = 0;

  List<ChatMessage> get messages => _messages;
  bool get isLoaded => _loaded;
  bool get isSending => _isSending;
  bool get isDemo => repository.isDemo;

  /// Lỗi của lần gửi gần nhất (null = không lỗi).
  String? get errorMessage => _errorMessage;

  /// Có hiện nút "Thử lại" không.
  bool get canRetry => _errorMessage != null && _canRetry && !_isSending;

  /// Đọc lịch sử của tài khoản [uid].
  Future<void> load(String uid) async {
    _uid = uid;
    final saved = await store.load(uid);
    if (_disposed || _uid != uid) return;
    _messages = List.unmodifiable(saved);
    _loaded = true;
    _notify();
  }

  /// Lý do không gửi được [text] (null = gửi được).
  String? validate(String text) {
    final t = text.trim();
    if (t.isEmpty) return AppStrings.chatErrEmpty;
    if (t.length > ChatRules.maxInput) return AppStrings.chatErrTooLong(ChatRules.maxInput);
    return null;
  }

  /// Gửi câu hỏi. Trả false nếu không gửi (rỗng, quá dài, đang chờ câu trả lời trước).
  bool send(String text) {
    if (_isSending || _disposed || validate(text) != null) return false;
    final user = ChatMessage(
      id: _nextId(),
      role: ChatRole.user,
      text: text.trim(),
      status: ChatMessageStatus.done,
      createdAt: _clock(),
    );
    _messages = List.unmodifiable([..._messages, user]);
    _start();
    return true;
  }

  /// Gửi lại câu hỏi cuối sau khi lỗi.
  bool retry() {
    if (!canRetry || _messages.isEmpty) return false;
    final last = _messages.last;
    if (!last.isUser && last.status == ChatMessageStatus.error) {
      _messages = List.unmodifiable(_messages.sublist(0, _messages.length - 1));
    }
    if (_messages.isEmpty || !_messages.last.isUser) return false;
    _start();
    return true;
  }

  /// Xoá cuộc trò chuyện của tài khoản hiện tại.
  Future<void> clear() async {
    _timer?.cancel();
    final sub = _subscription;
    _subscription = null;
    _isSending = false;
    unawaited(sub?.cancel());
    _messages = const [];
    _errorMessage = null;
    _notify();
    final uid = _uid;
    if (uid != null) await store.clear(uid);
  }

  void _start() {
    // Ngữ cảnh hội thoại: các tin đã xong gần nhất (tin cuối là câu hỏi mới).
    final history = _messages
        .where((m) => m.status == ChatMessageStatus.done && m.text.isNotEmpty)
        .toList();
    final recent = history.length <= ChatRules.historyLimit
        ? history
        : history.sublist(history.length - ChatRules.historyLimit);

    final reply = ChatMessage(
      id: _nextId(),
      role: ChatRole.assistant,
      text: '',
      status: ChatMessageStatus.streaming,
      createdAt: _clock(),
    );
    _messages = List.unmodifiable([..._messages, reply]);
    _isSending = true;
    _errorMessage = null;
    _notify();

    Stream<String> stream;
    try {
      stream = repository.send(history: recent, context: _context());
    } catch (e) {
      _fail(reply.id, e);
      return;
    }
    _restartTimer(reply.id);
    _subscription = stream.listen(
      (chunk) {
        _restartTimer(reply.id);
        _update(reply.id, (m) => m.copyWith(text: m.text + chunk));
      },
      onError: (Object e) {
        _subscription?.cancel();
        _fail(reply.id, e);
      },
      onDone: () => _finish(reply.id),
      cancelOnError: true,
    );
  }

  /// Đếm lại thời gian chờ đoạn chữ tiếp theo.
  void _restartTimer(String id) {
    _timer?.cancel();
    _timer = Timer(timeout, () {
      _subscription?.cancel();
      _fail(id, const ChatTimeoutFailure());
    });
  }

  void _update(String id, ChatMessage Function(ChatMessage) change) {
    if (_disposed) return;
    _messages = List.unmodifiable([
      for (final m in _messages) m.id == id ? change(m) : m,
    ]);
    _notify();
  }

  void _finish(String id) {
    if (_disposed) return;
    _timer?.cancel();
    _subscription = null;
    _isSending = false;
    final reply = _messages.where((m) => m.id == id).firstOrNull;
    if (reply != null && reply.text.trim().isEmpty) {
      // Máy chủ không trả chữ nào -> coi là lỗi.
      _fail(id, const ChatUnavailableFailure());
      return;
    }
    _update(id, (m) => m.copyWith(status: ChatMessageStatus.done));
    _save();
  }

  void _fail(String id, Object error) {
    if (_disposed) return;
    _timer?.cancel();
    _subscription = null;
    _isSending = false;
    final info = describeChatError(error);
    _errorMessage = info.message;
    _canRetry = info.canRetry;
    final reply = _messages.where((m) => m.id == id).firstOrNull;
    if (reply != null && reply.text.isEmpty) {
      // Chưa nhận chữ nào -> bỏ bong bóng trả lời rỗng, chỉ hiện dòng lỗi + Thử lại.
      _messages = List.unmodifiable(_messages.where((m) => m.id != id));
      _notify();
    } else {
      _update(
        id,
        (m) => m.copyWith(status: ChatMessageStatus.error, interrupted: m.text.isNotEmpty),
      );
    }
    _save();
  }

  void _save() {
    final uid = _uid;
    if (uid == null) return;
    // Không lưu tin lỗi rỗng.
    final keep = _messages
        .where((m) => !(m.status == ChatMessageStatus.error && m.text.isEmpty))
        .toList();
    unawaited(store.save(uid, keep).catchError((Object _) {}));
  }

  String _nextId() => '${_clock().microsecondsSinceEpoch}_${_seq++}';

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _subscription?.cancel();
    _subscription = null;
    super.dispose();
  }
}
