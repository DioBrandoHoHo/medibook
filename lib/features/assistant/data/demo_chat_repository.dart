import 'dart:async';

import '../../../core/utils/text_utils.dart';
import '../domain/chat_context.dart';
import '../domain/entities/chat_message.dart';
import '../domain/repositories/chat_repository.dart';

/// Chế độ demo: trả lời theo từ khoá, không cần mạng, không cần khoá API.
///
/// Nội dung lấy từ hằng số dưới đây, khớp quy tắc thật của app
/// (`cancelDeadline` 2 giờ, `BookingWindow.days` 180 ngày, `WorkShift` 07:30–11:30 / 13:30–17:30,
/// khung 30 phút).
class DemoChatRepository implements ChatRepository {
  DemoChatRepository({
    this.chunkDelay = const Duration(milliseconds: 35),
    this.wordsPerChunk = 2,
  });

  /// Độ trễ giữa hai đoạn chữ (mô phỏng streaming).
  final Duration chunkDelay;
  final int wordsPerChunk;

  @override
  bool get isDemo => true;

  @override
  Stream<String> send({
    required List<ChatMessage> history,
    required ChatContext context,
  }) async* {
    final question = history.lastWhere(
      (m) => m.isUser,
      orElse: () => ChatMessage(
        id: '',
        role: ChatRole.user,
        text: '',
        status: ChatMessageStatus.done,
        createdAt: DateTime.fromMillisecondsSinceEpoch(0),
      ),
    );
    final words = DemoAnswers.answer(question.text, context).split(' ');
    for (var i = 0; i < words.length; i += wordsPerChunk) {
      if (chunkDelay > Duration.zero) await Future<void>.delayed(chunkDelay);
      final end = (i + wordsPerChunk).clamp(0, words.length);
      final piece = words.sublist(i, end).join(' ');
      yield i == 0 ? piece : ' $piece';
    }
  }
}

/// Câu trả lời mẫu của chế độ demo.
abstract final class DemoAnswers {
  static const emergency =
      'Các dấu hiệu bạn mô tả có thể là tình trạng khẩn cấp. Vui lòng gọi ngay 115 hoặc đến cơ sở '
      'cấp cứu gần nhất, không chờ đặt lịch khám.';

  static const cancel =
      'Quy định hủy lịch: lịch đang chờ xác nhận hủy được bất cứ lúc nào trước giờ khám; lịch đã '
      'xác nhận phải hủy trước giờ khám ít nhất 2 giờ. Cách hủy: vào tab "Lịch hẹn", mở lịch cần '
      'hủy rồi bấm "Hủy lịch".';

  static const booking =
      'Các bước đặt lịch: 1) Vào tab "Đặt lịch"; 2) Chọn chuyên khoa hoặc bác sĩ; 3) Chọn ngày '
      '(đặt trước tối đa 180 ngày) và khung giờ trống 30 phút; 4) Xác nhận. Lịch ở trạng thái '
      '"Chờ xác nhận" cho tới khi phòng khám xác nhận.';

  static const hours =
      'Phòng khám làm việc hai ca: sáng 07:30–11:30 và chiều 13:30–17:30. Mỗi khung khám dài 30 phút.';

  static const fallback =
      'Mình có thể giúp về: cách dùng app, đặt / hủy lịch, giờ làm việc, chuyên khoa và bác sĩ của '
      'phòng khám, hoặc gợi ý chuyên khoa theo triệu chứng. Bạn thử hỏi cụ thể hơn nhé!';

  static const noSpecialty =
      'Hiện mình chưa thấy chuyên khoa phù hợp trong danh sách của phòng khám. Bạn có thể đặt lịch '
      'khám tổng quát hoặc liên hệ phòng khám để được hướng dẫn. Mình không chẩn đoán bệnh – bác sĩ '
      'sẽ thăm khám và tư vấn cụ thể.';

  static String suggest(String specialty) =>
      'Với triệu chứng bạn mô tả, bạn nên đặt lịch khám chuyên khoa $specialty. Mình không chẩn '
      'đoán bệnh – bác sĩ sẽ thăm khám và tư vấn cụ thể. Nếu triệu chứng nặng lên đột ngột, hãy gọi '
      '115 hoặc đến cơ sở cấp cứu gần nhất.';

  static const _emergencyKeys = [
    'dau nguc',
    'kho tho',
    'bat tinh',
    'ngat xiu',
    'chay mau nhieu',
    'co giat',
    'dot quy',
    'ngung tho',
  ];

  /// Triệu chứng (đã bỏ dấu) -> từ khoá của chuyên khoa phù hợp, theo thứ tự ưu tiên.
  static const _symptoms = <(List<String>, List<String>)>[
    ([' hong ', ' tai ', ' mui ', 'xoang', ' ho ', 'u tai', 'so mui'], ['tai mui hong', 'noi']),
    ([' mun ', 'ngua da', 'ngua nguoi', 'phat ban', 'noi man', 'di ung da', 'nam da'], ['da lieu']),
    ([' rang ', 'nuou', 'sau rang'], ['rang ham mat', 'nha khoa']),
    (['nhin mo', 'do mat', 'can thi', 'dau mat', 'mo mat', 'ngua mat'], ['mat', 'nhan khoa']),
    (['tre em', 'con toi', 'em be', 'tre so sinh'], ['nhi']),
    (['dau bung', 'da day', 'tieu chay', 'tao bon', 'buon non'], ['tieu hoa', 'noi']),
    (['huyet ap', 'hoi hop', 'tim dap'], ['tim mach', 'noi']),
    (['dau xuong', 'khop', 'dau lung', 'dau goi', 'bong gan'], ['co xuong khop', 'chan thuong', 'ngoai']),
    (['kinh nguyet', 'mang thai', 'phu khoa'], ['san', 'phu khoa']),
    (['sot', 'cam cum', 'met moi', 'dau dau', 'chong mat'], ['noi']),
  ];

  static String answer(String question, ChatContext context) {
    final q = ' ${TextUtils.normalize(question).replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')} ';
    if (_emergencyKeys.any(q.contains)) return emergency;
    if (q.contains(' huy ')) return cancel;
    if (q.contains('gio lam') ||
        q.contains('may gio') ||
        q.contains('mo cua') ||
        q.contains('ca kham')) {
      return hours;
    }
    if (q.contains('dat lich') || q.contains('dat kham') || q.contains('dang ky kham')) {
      return booking;
    }
    final spec = _suggestSpecialty(q, context);
    if (spec != null) return spec;
    if (q.contains('chuyen khoa') || q.contains('bac si')) return _listClinic(context);
    return fallback;
  }

  static String? _suggestSpecialty(String q, ChatContext context) {
    for (final (symptoms, keys) in _symptoms) {
      if (!symptoms.any(q.contains)) continue;
      for (final key in keys) {
        for (final s in context.specialties) {
          if (TextUtils.normalize(s).startsWith(key)) return suggest(s);
        }
      }
      return noSpecialty;
    }
    return null;
  }

  static String _listClinic(ChatContext context) {
    if (context.specialties.isEmpty) {
      return 'Bạn xem danh sách chuyên khoa và bác sĩ ở tab "Đặt lịch" nhé.';
    }
    return 'Phòng khám hiện có các chuyên khoa: ${context.specialties.join(', ')}. '
        'Bạn xem chi tiết bác sĩ và khung giờ trống ở tab "Đặt lịch".';
  }
}
