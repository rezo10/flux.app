import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../supabase_client.dart';
import '../../theme.dart';
import '../../widgets/chat_input_bar.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/flux_background.dart';
import '../../widgets/flux_default_avatar.dart';
import '../../widgets/spinning_flux_logo.dart';

/// Very dark matte background for comments (easy on the eyes).
const Color _commentsBackground = Color(0xFF121212);

/// My (current user) bubble — dark muted teal/slate.
const Color _myBubbleColor = Color(0xFF1E3A3A);

/// Others' bubble — dark grey.
final Color _otherBubbleColor = Colors.grey[850]!;

/// Shows comments for a post in an elegant chat-style UI.
/// Fetches from `comments` with join to `profiles` for avatar/username.
class CommentsPage extends StatefulWidget {
  final String postId;

  const CommentsPage({super.key, required this.postId});

  @override
  State<CommentsPage> createState() => _CommentsPageState();
}

class _CommentsPageState extends State<CommentsPage> {
  final _controller = TextEditingController();
  List<Map<String, dynamic>> _comments = [];
  bool _loading = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _loadComments();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadComments() async {
    setState(() => _loading = true);
    try {
      final res = await supabase
          .from('comments')
          .select('*, profiles!profile_id(username, full_name, avatar_url)')
          .eq('post_id', widget.postId)
          .order('created_at', ascending: true);
      if (mounted) {
        setState(() {
          _comments = (res as List<dynamic>).cast<Map<String, dynamic>>();
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendComment() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;

    final user = supabase.auth.currentUser;
    if (user == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Yorum yapmak için giriş yapmalısın.')),
        );
      }
      return;
    }

    setState(() => _sending = true);
    _controller.clear();

    try {
      await supabase.from('comments').insert({
        'post_id': widget.postId,
        'profile_id': user.id,
        'content': text,
      });
      if (mounted) await _loadComments();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Yorum gönderilemedi: ${e.toString()}')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = supabase.auth.currentUser?.id;
    final viewInsets = MediaQuery.of(context).viewInsets.bottom;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: _commentsBackground,
      appBar: AppBar(
        backgroundColor: _commentsBackground,
        elevation: 0,
        title: const Text('Yorumlar'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: FluxBackground(
              child: _loading
                  ? const Center(child: SpinningFluxLogo())
                  : _comments.isEmpty
                      ? const EmptyStateWidget(
                          icon: Icons.chat_bubble_outline,
                          message: 'Henüz Yorum Yok',
                          subMessage:
                              'İlk yorumu sen yaz ve sohbeti başlat!',
                        )
                      : ListView.builder(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 12),
                        itemCount: _comments.length,
                        itemBuilder: (context, index) {
                          final c = _comments[index];
                          final content =
                              (c['content'] as String?)?.trim() ?? '';
                          final createdAt = c['created_at'] as String?;
                          final commentUserId = c['profile_id'] as String?;
                          final profileRaw = c['profiles'];
                          final profile = profileRaw is Map<String, dynamic>
                              ? profileRaw
                              : (profileRaw is Map
                                  ? Map<String, dynamic>.from(profileRaw)
                                  : null);
                          final rawNickname = (profile?['nickname'] as String?)?.trim();
                          final rawUsername = (profile?['username'] as String?)?.trim();
                          final rawFullName = (profile?['full_name'] as String?)?.trim();
                          final rawName = (rawNickname != null && rawNickname.isNotEmpty)
                              ? rawNickname
                              : (rawUsername != null && rawUsername.isNotEmpty)
                                  ? rawUsername
                                  : rawFullName;
                          final username = FluxColors.sanitizeDisplayName(rawName) ?? 'Kullanıcı';
                          final avatarUrl =
                              (profile?['avatar_url'] as String?)?.trim();
                          final isMe = currentUserId != null &&
                              commentUserId != null &&
                              commentUserId == currentUserId;

                          return _CommentBubble(
                            content: content,
                            username: username,
                            createdAt: createdAt,
                            avatarUrl: avatarUrl,
                            userId: commentUserId ?? '',
                            isMe: isMe,
                          );
                        },
                      ),
            ),
          ),
          Container(
            padding: EdgeInsets.only(bottom: viewInsets),
            color: _commentsBackground,
            child: ChatInputBar(
              controller: _controller,
              onSend: _sendComment,
              hintText: 'Yorum yaz...',
              sending: _sending,
              showAttachButton: false,
            ),
          ),
        ],
      ),
    );
  }

  static String _formatTimeAgo(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    try {
      final dt = DateTime.parse(iso);
      final now = DateTime.now();
      final diff = now.difference(dt);
      if (diff.inMinutes < 1) return 'şimdi';
      if (diff.inMinutes < 60) return '${diff.inMinutes}dk önce';
      if (diff.inHours < 24) return '${diff.inHours}sa önce';
      if (diff.inDays < 7) return '${diff.inDays}g önce';
      return '${dt.day}.${dt.month}';
    } catch (_) {
      return '';
    }
  }
}

String _formatCommentTimeAgo(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  try {
    final dt = DateTime.parse(iso);
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'şimdi';
    if (diff.inMinutes < 60) return '${diff.inMinutes}dk önce';
    if (diff.inHours < 24) return '${diff.inHours}sa önce';
    if (diff.inDays < 7) return '${diff.inDays}g önce';
    return '${dt.day}.${dt.month}';
  } catch (_) {
    return '';
  }
}

class _CommentBubble extends StatelessWidget {
  final String content;
  final String username;
  final String? createdAt;
  final String? avatarUrl;
  final String userId;
  final bool isMe;

  const _CommentBubble({
    required this.content,
    required this.username,
    this.createdAt,
    this.avatarUrl,
    required this.userId,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    final timeAgo = _formatCommentTimeAgo(createdAt);
    final accentColor = FluxColors.accentForUserId(userId);
    final bubble = Container(
      padding: const EdgeInsets.all(12),
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.78,
      ),
      decoration: BoxDecoration(
        color: isMe ? _myBubbleColor : _otherBubbleColor,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: Radius.circular(isMe ? 16 : 4),
          bottomRight: Radius.circular(isMe ? 4 : 16),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            username,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: accentColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            content,
            style: const TextStyle(
              fontSize: 15,
              color: FluxColors.textPrimary,
              height: 1.35,
            ),
          ),
          if (timeAgo.isNotEmpty) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.bottomRight,
              child: Text(
                timeAgo,
                style: TextStyle(
                  fontSize: 11,
                  color: FluxColors.textSecondary.withOpacity(0.9),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    final avatar = _CommentAvatar(avatarUrl: avatarUrl, accentColor: accentColor);

    if (isMe) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Flexible(child: bubble),
            const SizedBox(width: 8),
            avatar,
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          avatar,
          const SizedBox(width: 8),
          Flexible(child: bubble),
        ],
      ),
    );
  }
}

class _CommentAvatar extends StatelessWidget {
  final String? avatarUrl;
  final Color accentColor;

  const _CommentAvatar({this.avatarUrl, required this.accentColor});

  @override
  Widget build(BuildContext context) {
    final hasValidUrl =
        avatarUrl != null && avatarUrl!.isNotEmpty && avatarUrl!.length > 2;

    if (hasValidUrl) {
      return CircleAvatar(
        radius: 16,
        backgroundColor: FluxColors.surfaceElevated,
        backgroundImage: CachedNetworkImageProvider(avatarUrl!),
        onBackgroundImageError: (_, __) {},
      );
    }
    return FluxDefaultAvatar(radius: 16, accentColor: accentColor);
  }
}
