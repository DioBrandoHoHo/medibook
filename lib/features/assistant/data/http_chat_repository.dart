import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../../../core/errors/app_failure.dart';
import '../domain/chat_context.dart';
import '../domain/chat_failures.dart';
import '../domain/entities/chat_message.dart';
import '../domain/repositories/chat_repository.dart';

/// Lấy Firebase ID token của người đang đăng nhập (null = chưa đăng nhập).
typedef IdTokenProvider = Future<String?> Function();

Future<String?> firebaseIdToken() async => FirebaseAuth.instance.currentUser?.getIdToken();

/// Gọi máy chủ riêng (`server/`): `POST /chat`, nhận câu trả lời dạng SSE.
/// App chỉ biết URL máy chủ – KHÔNG chứa khoá API.
class HttpChatRepository implements ChatRepository {
  HttpChatRepository({
    required String baseUrl,
    required this.client,
    this.idToken = firebaseIdToken,
  }) : baseUri = Uri.parse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/');

  final Uri baseUri;
  final http.Client client;
  final IdTokenProvider idToken;

  @override
  bool get isDemo => false;

  @override
  Stream<String> send({
    required List<ChatMessage> history,
    required ChatContext context,
  }) async* {
    final String? token;
    try {
      token = await idToken();
    } on FirebaseAuthException catch (e) {
      // Token hết hạn cần làm mới nhưng điện thoại mất mạng -> báo mất mạng, không phải hết phiên.
      throw e.code == 'network-request-failed' ? const NetworkFailure() : const ChatSessionFailure();
    } catch (_) {
      throw const ChatSessionFailure();
    }
    if (token == null || token.isEmpty) throw const ChatSessionFailure();

    final request = http.Request('POST', baseUri.resolve('chat'))
      ..headers.addAll({
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json; charset=utf-8',
        'Accept': 'text/event-stream',
      })
      ..body = jsonEncode({
        'messages': [
          for (final m in history) {'role': m.role.name, 'content': m.text},
        ],
        'context': context.toJson(),
      });

    final http.StreamedResponse response;
    try {
      response = await client.send(request);
    } catch (_) {
      throw const NetworkFailure();
    }

    if (response.statusCode != 200) {
      throw await _failureOf(response);
    }

    var received = false;
    final lines = response.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .handleError((Object e) => throw e is ChatFailure ? e : const NetworkFailure());
    await for (final line in lines) {
      if (!line.startsWith('data:')) continue;
      final data = line.substring(5).trim();
      if (data.isEmpty) continue;
      if (data == '[DONE]') {
        if (!received) throw const ChatUnavailableFailure();
        return;
      }
      final Object? event;
      try {
        event = jsonDecode(data);
      } catch (_) {
        throw const ChatUnavailableFailure();
      }
      if (event is! Map) throw const ChatUnavailableFailure();
      if (event.containsKey('error')) throw const ChatUnavailableFailure();
      final delta = event['delta'];
      if (delta is String && delta.isNotEmpty) {
        received = true;
        yield delta;
      }
    }
    // Kết nối đóng mà chưa có [DONE] -> mất kết nối giữa chừng.
    throw received ? const NetworkFailure() : const ChatUnavailableFailure();
  }

  static Future<Object> _failureOf(http.StreamedResponse response) async {
    switch (response.statusCode) {
      case 401 || 403:
        return const ChatSessionFailure();
      case 429:
        int? limit;
        try {
          final body = jsonDecode(await response.stream.bytesToString());
          if (body is Map && body['limit'] is int) limit = body['limit'] as int;
        } catch (_) {}
        return ChatLimitFailure(limit);
      default:
        return const ChatUnavailableFailure();
    }
  }
}
