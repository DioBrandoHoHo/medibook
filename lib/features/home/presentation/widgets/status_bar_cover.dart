import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Che vùng thanh trạng thái khi Trang chủ đã cuộn xuống.
class StatusBarCover extends StatefulWidget {
  const StatusBarCover({super.key, required this.child});

  final Widget child;

  @override
  State<StatusBarCover> createState() => _StatusBarCoverState();
}

class _StatusBarCoverState extends State<StatusBarCover> {
  bool _scrolled = false;

  bool _onScroll(ScrollNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
      final scrolled = n.metrics.pixels > 0;
      if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Stack(
        children: [
          widget.child,
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: top,
            child: IgnorePointer(
              child: AnimatedOpacity(
                key: const ValueKey('status_bar_cover'),
                opacity: _scrolled ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: const ColoredBox(color: AppColors.primary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
