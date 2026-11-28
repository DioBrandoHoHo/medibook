import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:medibook/core/errors/app_failure.dart';
import 'package:medibook/features/assistant/data/chat_setup.dart';
import 'package:medibook/features/assistant/data/demo_chat_repository.dart';
import 'package:medibook/features/assistant/data/http_chat_repository.dart';
import 'package:medibook/features/assistant/domain/chat_context.dart';
import 'package:medibook/features/assistant/domain/chat_failures.dart';
import 'package:medibook/features/assistant/domain/entities/chat_message.dart';

// Kiểm thử HttpChatRepository với HTTP client giả (đọc SSE, đổi mã lỗi).

final _history = [
  ChatMessage(
    id: '1',
    role: ChatRole.user,
    text: 'Hủy lịch thế nào?',
    status: ChatMessageStatus.done,
    createdAt: DateTime(2026),
  ),
];

const _ctx = ChatContext(
  specialties: ['Da liễu'],
  doctors: [ChatDoctor(name: 'BS. A', specialty: 'Da liễu')],
);

/// Trả về [chunks] (chuỗi UTF-8 cắt tuỳ ý) với mã [status].
MockClient _client(
  List<String> chunks, {
  int status = 200,
  void Function(http.BaseRequest)? onRequest,
  Object? errorAfter,
}) {
  return MockClient.streaming((request, bodyStream) async {
    onRequest?.call(request);
    await bodyStream.drain<void>();
    final bytes = utf8.encode(chunks.join());
    // Cắt byte thành mảnh 7 byte để kiểm tra ghép lại đúng (kể cả giữa ký tự tiếng Việt).
    final pieces = [
      for (var i = 0; i < bytes.length; i += 7) bytes.sublist(i, (i + 7).clamp(0, bytes.length)),
    ];
    final controller = StreamController<List<int>>();
    () async {
      for (final p in pieces) {
        controller.add(p);
        await Future<void>.delayed(Duration.zero);
      }
      if (errorAfter != null) controller.addError(errorAfter);
      await controller.close();
    }();
    return http.StreamedResponse(controller.stream, status);
  });
}

HttpChatRepository _repo(http.Client client, {String? token = 'tok'}) => HttpChatRepository(
      baseUrl: 'https://chat.example.com',
      client: client,
      idToken: () async => token,
    );

String _sse(Object payload) => 'data: ${jsonEncode(payload)}\n\n';

void main() {
  test('đọc SSE thành từng đoạn chữ, gửi đúng header và body', () async {
    late http.Request sent;
    final client = _client(
      [_sse({'delta': 'Lịch đã '}), _sse({'delta': 'xác nhận hủy trước 2 giờ.'}), 'data: [DONE]\n\n'],
      onRequest: (r) => sent = r as http.Request,
    );
    final parts = await _repo(client).send(history: _history, context: _ctx).toList();
    expect(parts, ['Lịch đã ', 'xác nhận hủy trước 2 giờ.']);

    expect(sent.url.toString(), 'https://chat.example.com/chat');
    expect(sent.headers['Authorization'], 'Bearer tok');
    final body = jsonDecode(sent.body) as Map<String, dynamic>;
    expect(body['messages'], [
      {'role': 'user', 'content': 'Hủy lịch thế nào?'},
    ]);
    expect(body['context'], {
      'specialties': ['Da liễu'],
      'doctors': [
        {'name': 'BS. A', 'specialty': 'Da liễu'},
      ],
    });
    // Không có khoá API trong yêu cầu.
    expect(sent.body.contains('key'), isFalse);
  });

  test('chưa đăng nhập (không có token) -> phiên hết hạn', () async {
    final stream = _repo(_client([]), token: null).send(history: _history, context: _ctx);
    await expectLater(stream, emitsError(isA<ChatSessionFailure>()));
  });

  test('mất mạng khi làm mới token -> NetworkFailure (không báo hết phiên)', () async {
    final repo = HttpChatRepository(
      baseUrl: 'https://chat.example.com',
      client: _client([]),
      idToken: () async => throw FirebaseAuthException(code: 'network-request-failed'),
    );
    await expectLater(
      repo.send(history: _history, context: _ctx),
      emitsError(isA<NetworkFailure>()),
    );
  });

  test('401 -> ChatSessionFailure', () async {
    final stream = _repo(_client(['{}'], status: 401)).send(history: _history, context: _ctx);
    await expectLater(stream, emitsError(isA<ChatSessionFailure>()));
  });

  test('429 -> ChatLimitFailure có số lượt, không thử lại', () async {
    final client = _client([jsonEncode({'error': 'rate_limited', 'limit': 30})], status: 429);
    final stream = _repo(client).send(history: _history, context: _ctx);
    await expectLater(
      stream,
      emitsError(
        isA<ChatLimitFailure>()
            .having((f) => f.message, 'message', contains('30 lượt'))
            .having((f) => f.canRetry, 'canRetry', isFalse),
      ),
    );
  });

  test('5xx -> ChatUnavailableFailure', () async {
    final stream = _repo(_client(['oops'], status: 502)).send(history: _history, context: _ctx);
    await expectLater(stream, emitsError(isA<ChatUnavailableFailure>()));
  });

  test('mất kết nối khi gọi -> NetworkFailure', () async {
    final client = MockClient((_) async => throw http.ClientException('Connection refused'));
    final stream = _repo(client).send(history: _history, context: _ctx);
    await expectLater(stream, emitsError(isA<NetworkFailure>()));
  });

  test('máy chủ báo lỗi giữa stream -> giữ đoạn đã nhận rồi báo lỗi', () async {
    final client = _client([_sse({'delta': 'Phòng khám'}), _sse({'error': 'upstream_error'})]);
    final stream = _repo(client).send(history: _history, context: _ctx);
    await expectLater(stream, emitsInOrder(['Phòng khám', emitsError(isA<ChatUnavailableFailure>())]));
  });

  test('kết nối đứt giữa chừng (không có [DONE]) -> NetworkFailure', () async {
    final client = _client(
      [_sse({'delta': 'Phòng khám'})],
      errorAfter: http.ClientException('Connection reset'),
    );
    final stream = _repo(client).send(history: _history, context: _ctx);
    await expectLater(stream, emitsInOrder(['Phòng khám', emitsError(isA<NetworkFailure>())]));
  });

  test('dữ liệu hỏng -> ChatUnavailableFailure', () async {
    final stream = _repo(_client(['data: {không phải json\n\n'])).send(history: _history, context: _ctx);
    await expectLater(stream, emitsError(isA<ChatUnavailableFailure>()));
  });

  test('describeChatError đổi NetworkFailure thành câu dễ hiểu, có thử lại', () {
    final info = describeChatError(const NetworkFailure());
    expect(info.message, contains('Không kết nối được trợ lý'));
    expect(info.canRetry, isTrue);
  });

  test('không truyền CHAT_SERVER_URL -> chế độ demo; có URL -> máy chủ', () {
    expect(createDefaultChatRepository(), isA<DemoChatRepository>());
    expect(createDefaultChatRepository(serverUrl: '  '), isA<DemoChatRepository>());
    final live = createDefaultChatRepository(serverUrl: 'http://192.168.1.5:8000');
    expect(live, isA<HttpChatRepository>());
    expect(live.isDemo, isFalse);
  });
}
