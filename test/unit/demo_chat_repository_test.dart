import 'package:flutter_test/flutter_test.dart';
import 'package:medibook/features/assistant/data/demo_chat_repository.dart';
import 'package:medibook/features/assistant/domain/chat_context.dart';
import 'package:medibook/features/assistant/domain/entities/chat_message.dart';

// Kiểm thử chế độ demo của Trợ lý MediBook.

const _ctx = ChatContext(specialties: ['Da liễu', 'Mắt', 'Nhi', 'Nội tổng quát', 'Tai mũi họng']);

List<ChatMessage> _ask(String text) => [
      ChatMessage(
        id: '1',
        role: ChatRole.user,
        text: text,
        status: ChatMessageStatus.done,
        createdAt: DateTime(2026),
      ),
    ];

Future<String> _reply(String text, [ChatContext ctx = _ctx]) async {
  final repo = DemoChatRepository(chunkDelay: Duration.zero);
  final parts = await repo.send(history: _ask(text), context: ctx).toList();
  return parts.join();
}

void main() {
  test('là chế độ demo', () => expect(DemoChatRepository().isDemo, isTrue));

  test('"huy lich" (không dấu) -> quy tắc hủy 2 giờ', () async {
    expect(await _reply('huy lich the nao'), DemoAnswers.cancel);
    expect(await _reply('Hủy lịch thế nào?'), DemoAnswers.cancel);
    expect(DemoAnswers.cancel, contains('2 giờ'));
  });

  test('đặt lịch -> các bước đặt', () async {
    expect(await _reply('Đặt lịch khám như thế nào?'), DemoAnswers.booking);
    expect(DemoAnswers.booking, contains('180 ngày'));
  });

  test('giờ làm việc -> 2 ca', () async {
    final r = await _reply('Phòng khám làm việc mấy giờ?');
    expect(r, DemoAnswers.hours);
    expect(r, contains('07:30–11:30'));
    expect(r, contains('13:30–17:30'));
  });

  test('triệu chứng -> gợi ý chuyên khoa có trong dữ liệu, không chẩn đoán', () async {
    expect(await _reply('Tôi bị đau họng nên khám khoa nào?'), DemoAnswers.suggest('Tai mũi họng'));
    expect(await _reply('Da mặt nổi mụn, ngứa da'), DemoAnswers.suggest('Da liễu'));
    expect(await _reply('Dạo này nhìn mờ'), DemoAnswers.suggest('Mắt'));
    expect(await _reply('Tôi bị sốt và đau đầu'), DemoAnswers.suggest('Nội tổng quát'));
  });

  test('chuyên khoa không có trong dữ liệu -> không bịa tên khoa', () async {
    expect(
      await _reply('Tôi bị đau họng', const ChatContext(specialties: ['Da liễu'])),
      DemoAnswers.noSpecialty,
    );
  });

  test('dấu hiệu khẩn cấp -> khuyên gọi 115', () async {
    final r = await _reply('Tôi bị đau ngực và khó thở');
    expect(r, DemoAnswers.emergency);
    expect(r, contains('115'));
  });

  test('"không" không bị hiểu nhầm là "họng"', () async {
    expect(await _reply('Tôi không biết hỏi gì'), DemoAnswers.fallback);
  });

  test('câu khác -> câu trả lời mặc định', () async {
    expect(await _reply('Thời tiết hôm nay thế nào?'), DemoAnswers.fallback);
  });

  test('trả về nhiều đoạn (mô phỏng streaming)', () async {
    final parts = await DemoChatRepository(chunkDelay: Duration.zero)
        .send(history: _ask('hủy lịch'), context: _ctx)
        .toList();
    expect(parts.length, greaterThan(3));
    expect(parts.join(), DemoAnswers.cancel);
  });
}
