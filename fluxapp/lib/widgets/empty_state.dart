import 'package:flutter/material.dart';

/// Reusable empty state for lists (News, Feed, Comments).
/// Center + Column with icon, title and optional subtitle.
class EmptyStateWidget extends StatelessWidget {
  /// Main title text (bold, 18).
  final String message;

  /// Optional description (regular, 14, center aligned).
  final String? subMessage;

  /// Icon to show (default: inbox).
  final IconData icon;

  const EmptyStateWidget({
    super.key,
    required this.message,
    this.subMessage,
    this.icon = Icons.inbox,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 80,
            color: Colors.white24,
          ),
          const SizedBox(height: 16),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: 18,
              color: Colors.white,
            ),
          ),
          if (subMessage != null && subMessage!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              subMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: Colors.white54,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
