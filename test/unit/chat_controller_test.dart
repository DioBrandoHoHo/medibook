import 'package:flutter_test/flutter_test.dart';
import 'package:medibook/core/constants/app_strings.dart';
import 'package:medibook/core/errors/app_failure.dart';
import 'package:medibook/features/assistant/data/chat_history_store.dart';
import 'package:medibook/features/assistant/domain/chat_context.dart';
import 'package:medibook/features/assistant/domain/chat_failures.dart';
import 'package:medibook/features/assistant/domain/chat_rules.dart';
import 'package:medibook/features/assistant/domain/entities/chat_message.dart';
import 'package:medibook/features/assistant/presentation/controllers/chat_controller.dart';

import '../mocks/fake_chat.dart';

// Kiểm thử ChatController (KE_HOACH_CHATBOT_AI_2.md mục 7).

Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  late FakeChatRepository repo;
  late MemoryChatHistoryStore store;
  late ChatController c;

  setUp(() async {
    repo = FakeChatRepository();
    store = MemoryChatHistoryStore();
    c = ChatController(
      repository: repo,
      store: store,
      context: () => const ChatContext(specialties: ['Da liễu']),
    );
    await c.load('u1');
  });

  tearDown(() {
    // Một số test đã tự dispose.
    try {
      c.dispose();
    } on AssertionError catch (_) {}
  });

  test('gửi tin -> có tin user + tin assistant, chữ nối đúng thứ tự', () async {
    expect(c.send('  Hủy lịch thế nào? '), isTrue);
    expect(c.messages, hasLength(2));
    expect(c.messages[0].role, ChatRole.user);
    expect(c.messages[0].text, 'Hủy lịch thế nào?');
    expect(c.messages[1].role, ChatRole.assistant);
    expect(c.messages[1].status, ChatMessageStatus.streaming);
    expect(c.isSending, isTrue);

    repo.last.add('Xin ');
    await _flush();
    expect(c.messages[1].text, 'Xin ');
    repo.last.add('chào');
    repo.last.add('!');
    await repo.last.close();
    await _flush();

    expect(c.messages[1].text, 'Xin chào!');
    expect(c.messages[1].status, ChatMessageStatus.done);
    expect(c.isSending, isFalse);
    expect(store.data['u1'], hasLength(2));
    // Ngữ cảnh gửi đi: tin cuối là câu hỏi, có danh sách chuyên khoa.
    expect(repo.calls.single.history.last.text, 'Hủy lịch thế nào?');
    expect(repo.calls.single.context.specialties, ['Da liễu']);
  });

  test('không gửi tin rỗng / quá 500 ký tự / khi đang gửi', () async {
    expect(c.send('   '), isFalse);
    expect(c.validate(''), AppStrings.chatErrEmpty);
    expect(c.send('a' * (ChatRules.maxInput + 1)), isFalse);
    expect(c.validate('a' * (ChatRules.maxInput + 1)), isNotNull);
    expect(c.send('a' * ChatRules.maxInput), isTrue);
    expect(c.send('câu thứ hai'), isFalse);
    expect(repo.calls, hasLength(1));
    expect(c.messages, hasLength(2));
  });

  test('chỉ gửi kèm 10 tin gần nhất', () async {
    for (var i = 0; i < 8; i++) {
      c.send('câu $i');
      repo.last.add('đáp $i');
      await repo.last.close();
      await _flush();
    }
    c.send('câu cuối');
    final history = repo.calls.last.history;
    expect(history, hasLength(ChatRules.historyLimit));
    expect(history.last.text, 'câu cuối');
  });

  test('lỗi mạng giữa stream -> giữ chữ đã nhận, trạng thái error, retry() gửi lại', () async {
    c.send('Giờ làm việc?');
    repo.last.add('Phòng khám ');
    await _flush();
    repo.last.addError(const NetworkFailure());
    await _flush();

    final reply = c.messages.last;
    expect(reply.text, 'Phòng khám ');
    expect(reply.status, ChatMessageStatus.error);
    expect(reply.interrupted, isTrue);
    expect(c.errorMessage, AppStrings.chatErrNetwork);
    expect(c.canRetry, isTrue);
    expect(c.isSending, isFalse);

    expect(c.retry(), isTrue);
    expect(repo.calls, hasLength(2));
    expect(repo.calls.last.history.last.text, 'Giờ làm việc?');
    expect(c.messages, hasLength(2));
    expect(c.errorMessage, isNull);
    repo.last.add('làm việc 07:30');
    await repo.last.close();
    await _flush();
    expect(c.messages.last.text, 'làm việc 07:30');
    expect(c.messages.last.status, ChatMessageStatus.done);
  });

  test('429 -> thông báo hết lượt, không có thử lại', () async {
    c.send('xin chào');
    repo.last.addError(ChatLimitFailure(30));
    await _flush();
    expect(c.errorMessage, AppStrings.chatErrLimit(30));
    expect(c.errorMessage, contains('30 lượt'));
    expect(c.canRetry, isFalse);
    expect(c.retry(), isFalse);
  });

  test('401 -> báo phiên hết hạn', () async {
    c.send('xin chào');
    repo.last.addError(const ChatSessionFailure());
    await _flush();
    expect(c.errorMessage, AppStrings.chatErrSession);
    expect(c.canRetry, isFalse);
  });

  test('quá thời gian không có đoạn mới -> lỗi timeout, có thử lại', () async {
    c.dispose();
    c = ChatController(
      repository: repo,
      store: store,
      timeout: const Duration(milliseconds: 20),
    );
    await c.load('u1');
    c.send('xin chào');
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(c.errorMessage, AppStrings.chatErrTimeout);
    expect(c.canRetry, isTrue);
  });

  test('stream xong mà không có chữ -> báo trợ lý gặp sự cố', () async {
    c.send('xin chào');
    await repo.last.close();
    await _flush();
    expect(c.errorMessage, AppStrings.chatErrUnavailable);
    // Không để lại bong bóng trả lời rỗng; tin cuối là câu hỏi để Thử lại.
    expect(c.messages, hasLength(1));
    expect(c.messages.last.isUser, isTrue);
    expect(c.retry(), isTrue);
    expect(repo.calls, hasLength(2));
  });

  test('mất mạng trước khi có chữ -> không có bong bóng rỗng, Thử lại được', () async {
    c.send('xin chào');
    repo.last.addError(const NetworkFailure());
    await _flush();
    expect(c.messages.map((m) => m.isUser), [true]);
    expect(c.errorMessage, AppStrings.chatErrNetwork);
    expect(c.canRetry, isTrue);
    expect(store.data['u1']!.single.text, 'xin chào');
  });

  test('clear() xoá tin và lịch sử của đúng uid', () async {
    store.data['u2'] = [
      ChatMessage(
        id: 'x',
        role: ChatRole.user,
        text: 'khác',
        status: ChatMessageStatus.done,
        createdAt: DateTime(2026),
      ),
    ];
    c.send('xin chào');
    repo.last.add('chào');
    await repo.last.close();
    await _flush();
    expect(store.data['u1'], isNotEmpty);

    await c.clear();
    expect(c.messages, isEmpty);
    expect(store.data.containsKey('u1'), isFalse);
    expect(store.data['u2'], hasLength(1));
  });

  test('load() đọc lịch sử theo uid', () async {
    store.data['u9'] = [
      ChatMessage(
        id: 'a',
        role: ChatRole.user,
        text: 'cũ',
        status: ChatMessageStatus.done,
        createdAt: DateTime(2026),
      ),
    ];
    final other = ChatController(repository: repo, store: store);
    await other.load('u9');
    expect(other.messages.single.text, 'cũ');
    other.dispose();
  });

  test('dispose() hủy subscription, không notify sau dispose', () async {
    var notified = 0;
    c.addListener(() => notified++);
    c.send('xin chào');
    final stream = repo.last;
    final before = notified;
    c.dispose();
    expect(stream.hasListener, isFalse);
    // Không lỗi dù vẫn đẩy dữ liệu sau khi dispose.
    stream.add('muộn');
    await _flush();
    expect(notified, before);
  });
}
