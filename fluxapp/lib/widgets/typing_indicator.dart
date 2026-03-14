import 'package:flutter/material.dart';
import '../theme.dart';
import 'flux_default_avatar.dart';

/// iOS / iMessage-style typing indicator: three bouncing dots in a rounded bubble.
class TypingIndicator extends StatefulWidget {
  const TypingIndicator({super.key});

  @override
  State<TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<Animation<double>> _dotAnimations;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();

    _dotAnimations = List.generate(3, (index) {
      final start = index * 0.18;
      final end = (start + 0.55).clamp(0.0, 1.0);
      return TweenSequence<double>([
        TweenSequenceItem(tween: Tween(begin: 0.0, end: -5.0), weight: 45),
        TweenSequenceItem(tween: Tween(begin: -5.0, end: 0.0), weight: 55),
      ]).animate(
        CurvedAnimation(
          parent: _controller,
          curve: Interval(start, end, curve: Curves.easeInOut),
        ),
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      margin: const EdgeInsets.only(left: 4),
      decoration: BoxDecoration(
        color: FluxColors.chatOtherBubble,
        borderRadius: BorderRadius.circular(20.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: List.generate(3, (index) {
          return AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              return Transform.translate(
                offset: Offset(0, _dotAnimations[index].value),
                child: child,
              );
            },
            child: Container(
              width: 5,
              height: 5,
              margin: EdgeInsets.only(right: index == 2 ? 0 : 5),
              decoration: BoxDecoration(
                color: FluxColors.textSecondary.withOpacity(0.65),
                shape: BoxShape.circle,
              ),
            ),
          );
        }),
      ),
    );
  }
}

class TypingUser {
  final String profileId;
  final String name;
  final String? avatarUrl;

  TypingUser({
    required this.profileId,
    required this.name,
    this.avatarUrl,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TypingUser &&
          runtimeType == other.runtimeType &&
          profileId == other.profileId;

  @override
  int get hashCode => profileId.hashCode;
}

/// Community typing indicator: avatar(s) + elegant dot bubble.
/// Yazı gösterilmez — sadece avatar(lar) + animasyon.
class CommunityTypingIndicator extends StatelessWidget {
  final List<TypingUser> typingUsers;

  const CommunityTypingIndicator({
    super.key,
    required this.typingUsers,
  });

  @override
  Widget build(BuildContext context) {
    if (typingUsers.isEmpty) return const SizedBox.shrink();

    final showAvatars = typingUsers.length <= 2;

    return Padding(
      padding: const EdgeInsets.only(left: 8, bottom: 6, top: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Avatar(lar): 1 kişiyse tek avatar, 2 kişiyse yarısı örtüşerek yan yana
          if (showAvatars) ...[
            SizedBox(
              width: typingUsers.length == 1 ? 28 : 42,
              height: 28,
              child: Stack(
                children: [
                  for (int i = 0; i < typingUsers.length; i++)
                    Positioned(
                      left: i * 14.0,
                      child: _buildAvatar(typingUsers[i]),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
          ] else ...[
            // 3+ kişi: küçük sayı badge
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: FluxColors.surfaceElevated,
                shape: BoxShape.circle,
                border: Border.all(
                  color: FluxColors.textSecondary.withOpacity(0.3),
                  width: 1,
                ),
              ),
              child: Center(
                child: Text(
                  '${typingUsers.length}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: FluxColors.textSecondary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          // Zarif nokta animasyonu
          const TypingIndicator(),
        ],
      ),
    );
  }

  static Widget _buildAvatar(TypingUser user) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: FluxColors.background,
          width: 2,
        ),
      ),
      child: user.avatarUrl != null && user.avatarUrl!.isNotEmpty
          ? CircleAvatar(
              radius: 12,
              backgroundImage: NetworkImage(user.avatarUrl!),
            )
          : FluxDefaultAvatar(
              radius: 12,
              accentColor: FluxColors.accentForUserId(user.profileId),
            ),
    );
  }
}
