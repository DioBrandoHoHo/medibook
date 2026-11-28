import 'package:flutter/material.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/theme/app_colors.dart';

/// Câu hỏi gợi ý khi chưa có cuộc trò chuyện.
class SuggestionChips extends StatelessWidget {
  const SuggestionChips({super.key, required this.onSelected, this.enabled = true});

  static const suggestions = [
    AppStrings.chatSuggestCancel,
    AppStrings.chatSuggestSymptom,
    AppStrings.chatSuggestHours,
    AppStrings.chatSuggestBook,
  ];

  final ValueChanged<String> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (i, s) in suggestions.indexed)
          ActionChip(
            key: ValueKey('chat_suggestion_$i'),
            label: Text(s),
            labelStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.primaryDark,
            ),
            backgroundColor: AppColors.primaryLight,
            side: BorderSide.none,
            shape: const StadiumBorder(),
            onPressed: enabled ? () => onSelected(s) : null,
          ),
      ],
    );
  }
}
