import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../booking/presentation/controllers/doctors_controller.dart';
import '../../data/chat_history_store.dart';
import '../../domain/chat_context.dart';
import '../../domain/repositories/chat_repository.dart';
import '../controllers/chat_controller.dart';
import '../widgets/chat_input.dart';
import '../widgets/message_bubble.dart';
import '../widgets/suggestion_chips.dart';

/// Khung chat "Trợ lý MediBook" của Khách hàng.
class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key});

  /// Mở màn chat bằng `Navigator` (không thêm route vào go_router).
  /// `ChatController` được tạo lười tại đây và tự dispose khi đóng màn.
  static Future<void> open(BuildContext context) {
    final repository = context.read<ChatRepository>();
    final store = context.read<ChatHistoryStore>();
    final doctors = context.read<DoctorsController>();
    final uid = context.read<AuthController>().currentUser?.id ?? '';
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChangeNotifierProvider<ChatController>(
          create: (_) => ChatController(
            repository: repository,
            store: store,
            context: () => ChatContext.fromDoctors(doctors.items),
          )..load(uid),
          child: const ChatScreen(),
        ),
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context, ChatController chat) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(AppStrings.chatClear),
        content: const Text(AppStrings.chatClearConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(AppStrings.chatCancel),
          ),
          FilledButton(
            key: const ValueKey('chat_clear_ok'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(AppStrings.chatClearOk),
          ),
        ],
      ),
    );
    if (ok == true) await chat.clear();
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatController>();
    // Danh sách đảo ngược: tin mới nhất ở cuối màn, tự cuộn theo chữ đang hiện.
    final reversed = chat.messages.reversed.toList();
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: const Text(AppStrings.chatTitle),
        backgroundColor: AppColors.surface,
        actions: [
          IconButton(
            key: const ValueKey('chat_clear'),
            tooltip: AppStrings.chatClear,
            onPressed: chat.messages.isEmpty ? null : () => _confirmClear(context, chat),
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          if (chat.isDemo) const _DemoBanner(),
          Expanded(
            child: ListView(
              key: const ValueKey('chat_list'),
              reverse: true,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              children: [
                if (chat.errorMessage != null)
                  _ErrorRow(
                    message: chat.errorMessage!,
                    onRetry: chat.canRetry ? chat.retry : null,
                  ),
                for (final m in reversed) MessageBubble(key: ValueKey('msg_${m.id}'), message: m),
                if (chat.isLoaded && chat.messages.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 4),
                    child: SuggestionChips(
                      enabled: !chat.isSending,
                      onSelected: chat.send,
                    ),
                  ),
                const _Greeting(),
              ],
            ),
          ),
          ChatInput(
            enabled: chat.isLoaded && !chat.isSending,
            onSend: chat.send,
            validate: chat.validate,
          ),
        ],
      ),
    );
  }
}

class _DemoBanner extends StatelessWidget {
  const _DemoBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('chat_demo_banner'),
      width: double.infinity,
      color: AppColors.warningLight,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: const Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: AppColors.warningDark),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              AppStrings.chatDemoBanner,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.warningDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lời chào cố định ở đầu cuộc trò chuyện.
class _Greeting extends StatelessWidget {
  const _Greeting();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          margin: const EdgeInsets.only(right: 8, top: 4),
          decoration: const BoxDecoration(color: AppColors.primaryLight, shape: BoxShape.circle),
          child: const Icon(Icons.smart_toy_outlined, size: 19, color: AppColors.primary),
        ),
        Expanded(
          child: Container(
            key: const ValueKey('chat_greeting'),
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Text(
              AppStrings.chatGreeting,
              style: TextStyle(fontSize: 14.5, height: 1.35, color: AppColors.textPrimary),
            ),
          ),
        ),
      ],
    );
  }
}

class _ErrorRow extends StatelessWidget {
  const _ErrorRow({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('chat_error'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: AppColors.errorLight,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, size: 18, color: AppColors.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 13, color: AppColors.error),
            ),
          ),
          if (onRetry != null)
            TextButton(
              key: const ValueKey('chat_retry'),
              onPressed: onRetry,
              child: const Text(AppStrings.chatRetry),
            ),
        ],
      ),
    );
  }
}
