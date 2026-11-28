import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medibook/app/app.dart';
import 'package:medibook/core/constants/app_strings.dart';
import 'package:medibook/core/errors/app_failure.dart';
import 'package:medibook/features/assistant/data/chat_history_store.dart';
import 'package:medibook/features/assistant/data/demo_chat_repository.dart';
import 'package:medibook/features/assistant/domain/chat_failures.dart';
import 'package:medibook/features/assistant/domain/repositories/chat_repository.dart';
import 'package:medibook/features/booking/domain/entities/doctor.dart';

import '../mocks/fake_alerts.dart';
import '../mocks/fake_chat.dart';
import '../mocks/fake_clinic_repositories.dart';
import '../mocks/fake_repositories.dart';
import 'test_helpers.dart';

// Kiểm thử màn "Trợ lý MediBook" (KE_HOACH_CHATBOT_AI_2.md mục 7 – Widget).

const _doctors = [
  Doctor(id: 'd1', name: 'BS. Nguyễn Văn An', specialty: 'Nội tổng quát', room: 'Phòng 101'),
  Doctor(id: 'd2', name: 'BS. Trần Thị Bình', specialty: 'Tai mũi họng', room: 'Phòng 102'),
];

Future<MemoryChatHistoryStore> _pumpHome(WidgetTester tester, ChatRepository chat) async {
  final store = MemoryChatHistoryStore();
  final auth = FakeAuthRepository()
    ..seed(
      phone: '0912345678',
      password: 'Demo#Khach9',
      fullName: 'Nguyễn Văn Bình',
      signedIn: true,
      profilePromptDismissed: true,
    );
  usePhoneScreen(tester);
  await tester.pumpWidget(
    MediBookApp(
      authRepository: auth,
      profileRepository: FakeProfileRepository(auth),
      appointmentRepository: FakeAppointmentRepository(),
      notificationRepository: FakeNotificationRepository(),
      doctorRepository: FakeDoctorRepository(initial: _doctors),
      clock: () => DateTime(2026, 11, 14, 10),
      localNotifications: FakeLocalNotifications(),
      alertStore: MemoryAlertStore(),
      chatRepository: chat,
      chatHistoryStore: store,
    ),
  );
  await tester.pumpAndSettle();
  return store;
}

Future<void> _openChat(WidgetTester tester) async {
  final card = find.byKey(const ValueKey('open_assistant'));
  await tester.ensureVisible(card);
  await tester.pumpAndSettle();
  await tester.tap(card);
  await tester.pumpAndSettle();
}

TextField _input(WidgetTester tester) =>
    tester.widget<TextField>(find.byKey(const ValueKey('chat_input')));

void main() {
  testWidgets('nút ở Trang chủ mở màn chat: lời chào, chip gợi ý, băng "Chế độ demo"',
      (tester) async {
    await _pumpHome(tester, DemoChatRepository(chunkDelay: Duration.zero));
    expect(find.text(AppStrings.chatTitle), findsOneWidget);
    await _openChat(tester);

    expect(find.byKey(const ValueKey('chat_greeting')), findsOneWidget);
    expect(find.text(AppStrings.chatGreeting), findsOneWidget);
    expect(find.text(AppStrings.chatSuggestCancel), findsOneWidget);
    expect(find.text(AppStrings.chatSuggestSymptom), findsOneWidget);
    expect(find.text(AppStrings.chatSuggestHours), findsOneWidget);
    expect(find.byKey(const ValueKey('chat_demo_banner')), findsOneWidget);
    expect(find.text(AppStrings.chatDemoBanner), findsOneWidget);
    expect(find.text(AppStrings.chatDisclaimer), findsOneWidget);
  });

  testWidgets('chế độ demo: bấm chip -> trả lời theo quy tắc thật, lưu lịch sử', (tester) async {
    final store = await _pumpHome(tester, DemoChatRepository(chunkDelay: Duration.zero));
    await _openChat(tester);
    await tester.tap(find.text(AppStrings.chatSuggestSymptom));
    await tester.pumpAndSettle();

    expect(find.text(DemoAnswers.suggest('Tai mũi họng')), findsOneWidget);
    // Chip gợi ý ẩn khi đã có cuộc trò chuyện.
    expect(find.text(AppStrings.chatSuggestCancel), findsNothing);
    expect(store.data.values.single, hasLength(2));
  });

  testWidgets('bấm chip -> tin user, chữ hiện dần, ô nhập bị khoá khi đang trả lời',
      (tester) async {
    final repo = FakeChatRepository();
    await _pumpHome(tester, repo);
    await _openChat(tester);
    // Không phải demo -> không có băng demo.
    expect(find.byKey(const ValueKey('chat_demo_banner')), findsNothing);

    await tester.tap(find.text(AppStrings.chatSuggestCancel));
    await tester.pump();
    expect(find.text(AppStrings.chatSuggestCancel), findsOneWidget); // tin của khách
    expect(find.byKey(const ValueKey('chat_typing')), findsOneWidget);
    expect(_input(tester).enabled, isFalse);

    repo.last.add('Lịch đã xác nhận ');
    await tester.pump();
    expect(find.text('Lịch đã xác nhận '), findsOneWidget);
    repo.last.add('hủy trước 2 giờ.');
    await tester.pump();
    expect(find.text('Lịch đã xác nhận hủy trước 2 giờ.'), findsOneWidget);
    expect(_input(tester).enabled, isFalse);

    unawaited(repo.last.close());
    await tester.pumpAndSettle();
    expect(_input(tester).enabled, isTrue);
  });

  testWidgets('nhập câu hỏi rồi bấm gửi; câu rỗng bị chặn', (tester) async {
    final repo = FakeChatRepository();
    await _pumpHome(tester, repo);
    await _openChat(tester);

    await tester.tap(find.byKey(const ValueKey('chat_send')));
    await tester.pump();
    expect(find.text(AppStrings.chatErrEmpty), findsOneWidget);
    expect(repo.calls, isEmpty);

    await tester.enterText(find.byKey(const ValueKey('chat_input')), 'Bác sĩ nào khám da?');
    await tester.tap(find.byKey(const ValueKey('chat_send')));
    await tester.pump();
    expect(repo.calls, hasLength(1));
    expect(find.text('Bác sĩ nào khám da?'), findsOneWidget);
    // Chỉ gửi chuyên khoa + tên bác sĩ.
    expect(repo.calls.single.context.specialties, ['Nội tổng quát', 'Tai mũi họng']);
    unawaited(repo.last.close());
    await tester.pumpAndSettle();
  });

  testWidgets('repository ném lỗi -> thấy câu lỗi và nút Thử lại', (tester) async {
    final repo = FakeChatRepository();
    await _pumpHome(tester, repo);
    await _openChat(tester);
    await tester.tap(find.text(AppStrings.chatSuggestHours));
    await tester.pump();
    repo.last.add('Phòng khám');
    await tester.pump();
    repo.last.addError(const NetworkFailure());
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.chatErrNetwork), findsOneWidget);
    expect(find.text(AppStrings.chatInterrupted), findsOneWidget);
    expect(find.byKey(const ValueKey('chat_retry')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('chat_retry')));
    await tester.pump();
    expect(repo.calls, hasLength(2));
    expect(find.text(AppStrings.chatErrNetwork), findsNothing);
    repo.last.add('Làm việc 07:30–11:30');
    unawaited(repo.last.close());
    await tester.pumpAndSettle();
    expect(find.text('Làm việc 07:30–11:30'), findsOneWidget);
  });

  testWidgets('hết lượt (429) -> không có nút Thử lại', (tester) async {
    final repo = FakeChatRepository();
    await _pumpHome(tester, repo);
    await _openChat(tester);
    await tester.tap(find.text(AppStrings.chatSuggestHours));
    await tester.pump();
    repo.last.addError(ChatLimitFailure(30));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.chatErrLimit(30)), findsOneWidget);
    expect(find.byKey(const ValueKey('chat_retry')), findsNothing);
  });

  testWidgets('nút Xóa cuộc trò chuyện xoá tin và lịch sử trên máy', (tester) async {
    final store = await _pumpHome(tester, DemoChatRepository(chunkDelay: Duration.zero));
    await _openChat(tester);
    await tester.tap(find.text(AppStrings.chatSuggestCancel));
    await tester.pumpAndSettle();
    expect(store.data.values.single, isNotEmpty);

    await tester.tap(find.byKey(const ValueKey('chat_clear')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('chat_clear_ok')));
    await tester.pumpAndSettle();
    expect(store.data, isEmpty);
    expect(find.text(DemoAnswers.cancel), findsNothing);
    expect(find.text(AppStrings.chatSuggestCancel), findsOneWidget);
  });

  testWidgets('mở lại màn chat -> thấy lịch sử cũ', (tester) async {
    await _pumpHome(tester, DemoChatRepository(chunkDelay: Duration.zero));
    await _openChat(tester);
    await tester.tap(find.text(AppStrings.chatSuggestHours));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    await _openChat(tester);
    expect(find.text(DemoAnswers.hours), findsOneWidget);
  });
}
