import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../features/communities/community_chat_page.dart';
import '../features/messages/direct_chat_page.dart';
import '../services/in_app_notification_service.dart';
import '../supabase_client.dart';
import '../theme.dart';

class InAppNotificationOverlay extends StatelessWidget {
  const InAppNotificationOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<InAppNotification?>(
      valueListenable: InAppNotificationService.instance.currentNotification,
      builder: (context, notification, _) {
        if (notification == null) return const SizedBox.shrink();

        return Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            child: _PremiumNotificationBanner(notification: notification),
          ),
        );
      },
    );
  }
}

class _PremiumNotificationBanner extends StatefulWidget {
  final InAppNotification notification;

  const _PremiumNotificationBanner({required this.notification});

  @override
  State<_PremiumNotificationBanner> createState() =>
      _PremiumNotificationBannerState();
}

class _PremiumNotificationBannerState
    extends State<_PremiumNotificationBanner>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -1),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    ));

    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeIn,
    ));

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _dismiss() {
    _controller.reverse().then((_) {
      InAppNotificationService.instance.dismissNotification();
    });
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _slideAnimation,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: GestureDetector(
            onTap: () {
              _dismiss();
              _handleNotificationTap(context);
            },
            onVerticalDragEnd: (details) {
              if (details.primaryVelocity! < -300) {
                _dismiss();
              }
            },
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    FluxColors.surface.withOpacity(0.95),
                    FluxColors.surfaceElevated.withOpacity(0.95),
                  ],
                ),
                border: Border.all(
                  color: FluxColors.chatAccent.withOpacity(0.3),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: FluxColors.chatAccent.withOpacity(0.2),
                    blurRadius: 20,
                    spreadRadius: 2,
                  ),
                  BoxShadow(
                    color: Colors.black.withOpacity(0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      _buildIcon(),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.notification.title,
                              style: const TextStyle(
                                color: FluxColors.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.2,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.notification.message,
                              style: TextStyle(
                                color: FluxColors.textSecondary.withOpacity(0.9),
                                fontSize: 13,
                                fontWeight: FontWeight.w400,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: FluxColors.chatAccent.withOpacity(0.15),
                        ),
                        child: Icon(
                          Icons.chevron_right_rounded,
                          color: FluxColors.chatAccent,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIcon() {
    final imageUrl = widget.notification.imageUrl;
    
    if (imageUrl != null && imageUrl.isNotEmpty) {
      return Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: FluxColors.chatAccent.withOpacity(0.4),
            width: 2,
          ),
        ),
        child: ClipOval(
          child: CachedNetworkImage(
            imageUrl: imageUrl,
            fit: BoxFit.cover,
            placeholder: (_, __) => _defaultIcon(),
            errorWidget: (_, __, ___) => _defaultIcon(),
          ),
        ),
      );
    }

    return _defaultIcon();
  }

  Widget _defaultIcon() {
    IconData icon;
    Color color;

    switch (widget.notification.type) {
      case InAppNotificationType.dm:
        icon = Icons.chat_bubble_rounded;
        color = FluxColors.chatAccent;
        break;
      case InAppNotificationType.communityReply:
        icon = Icons.reply_rounded;
        color = FluxColors.primaryAction;
        break;
      case InAppNotificationType.supportTicket:
        icon = Icons.support_agent_rounded;
        color = Colors.amber;
        break;
    }

    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            color.withOpacity(0.2),
            color.withOpacity(0.1),
          ],
        ),
        border: Border.all(
          color: color.withOpacity(0.4),
          width: 2,
        ),
      ),
      child: Icon(icon, color: color, size: 22),
    );
  }

  void _handleNotificationTap(BuildContext context) {
    final notification = widget.notification;

    switch (notification.type) {
      case InAppNotificationType.dm:
        // DM: Navigate to DirectChatPage
        final roomId = notification.data['room_id'] as String?;
        final senderId = notification.data['sender_id'] as String?;
        if (roomId != null && senderId != null) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => DirectChatPage(
                roomId: roomId,
                otherUserId: senderId,
                    initialOtherDisplayName:
                        notification.data['sender_name'] as String?,
              ),
            ),
          );
        }
        break;

      case InAppNotificationType.communityReply:
        // Community: Navigate to CommunityChatPage
        final communityId = notification.data['community_id'] as String?;
        if (communityId != null) {
          // Topluluk bilgisini al ve chat'e git
          _navigateToCommunity(context, communityId);
        }
        break;

      case InAppNotificationType.supportTicket:
        // Support: Navigate to CommunityChatPage > Destek tab
        final communityId = notification.data['community_id'] as String?;
        if (communityId != null) {
          _navigateToCommunity(context, communityId, openSupportTab: true);
        }
        break;
    }
  }

  Future<void> _navigateToCommunity(
    BuildContext context,
    String communityId, {
    bool openSupportTab = false,
  }) async {
    try {
      final communityRes = await supabase
          .from('communities')
          .select()
          .eq('id', communityId)
          .maybeSingle();

      if (communityRes != null) {
        final community = Map<String, dynamic>.from(communityRes as Map);
        if (!context.mounted) return;

        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => CommunityChatPage(
              community: community,
              initialTab: openSupportTab ? 2 : 0, // 0=Genel, 2=Destek
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Topluluk açılamadı: $e')),
        );
      }
    }
  }
}
