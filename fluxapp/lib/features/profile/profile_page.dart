import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app_router.dart';
import '../../main.dart' show buildApp;
import '../../supabase_client.dart';
import '../../theme.dart';
import '../../widgets/flux_background.dart';
import '../../widgets/flux_default_avatar.dart';
import '../../widgets/spinning_flux_logo.dart';
import '../auth/login_screen.dart';
import '../feed/comments_sheet.dart';
import '../feed/post_card.dart';
import '../../services/user_service.dart';
import '../messages/direct_chat_page.dart';
import 'blocked_users_page.dart';
import 'edit_profile_sheet.dart';
import 'feedback_dialog.dart';

/// Safe parse model row: force ALL fields to String via .toString() so int/num from DB never crash.
Map<String, dynamic> _safeModelRow(dynamic e) {
  final m =
      e is Map ? Map<String, dynamic>.from(e as Map) : <String, dynamic>{};
  return {
    'id': m['id']?.toString() ?? '',
    'name': m['name']?.toString() ?? '',
    'image_url': m['image_url']?.toString(),
    'brand_id': m['brand_id']?.toString() ?? '',
    'year': m['year']?.toString() ?? '',
    'range': m['range']?.toString() ?? '',
    'horsepower': m['horsepower']?.toString() ?? '',
  };
}

/// Safe int from JSON/DB (handles double, NaN, null). Prevents "double is not a subtype of int".
int _safeInt(dynamic value, {int defaultValue = 0}) {
  if (value == null) return defaultValue;
  if (value is int) return value;
  if (value is double) {
    if (value.isNaN || !value.isFinite) return defaultValue;
    return value.round();
  }
  if (value is num) return value.toInt();
  return defaultValue;
}

/// Fetches current user's profile from Supabase profiles table.
Future<Map<String, dynamic>?> _fetchUserProfile(String userId) async {
  try {
    final res =
        await supabase.from('profiles').select().eq('id', userId).maybeSingle();
    return res != null ? Map<String, dynamic>.from(res as Map) : null;
  } catch (_) {
    return null;
  }
}

/// Fetches current user's posts with like/comment counts (for PostCard).
/// Optimized: only fetches likes/comments for this user's own posts (not the entire DB).
Future<List<Map<String, dynamic>>> _fetchUserPostsWithCounts(
    String userId, {int limit = 30, int offset = 0}) async {
  final postsRes = await supabase
      .from('posts')
      .select()
      .eq('user_id', userId)
      .order('created_at', ascending: false)
      .range(offset, offset + limit - 1);
  final posts = (postsRes as List<dynamic>).cast<Map<String, dynamic>>();
  if (posts.isEmpty) return posts;

  // Only fetch counts for the fetched post IDs — not the entire likes/comments table.
  final postIds = posts.map((p) => p['id']?.toString() ?? '').where((id) => id.isNotEmpty).toList();

  final likesRes = await supabase
      .from('likes')
      .select('post_id')
      .inFilter('post_id', postIds);
  final likesList = (likesRes as List<dynamic>).cast<Map<String, dynamic>>();
  final likeCountByPost = <String, int>{};
  for (final row in likesList) {
    final pid = row['post_id'] as String?;
    if (pid != null) likeCountByPost[pid] = (likeCountByPost[pid] ?? 0) + 1;
  }

  final commentsRes = await supabase
      .from('comments')
      .select('post_id')
      .inFilter('post_id', postIds);
  final commentsList =
      (commentsRes as List<dynamic>).cast<Map<String, dynamic>>();
  final commentCountByPost = <String, int>{};
  for (final row in commentsList) {
    final pid = row['post_id'] as String?;
    if (pid != null)
      commentCountByPost[pid] = (commentCountByPost[pid] ?? 0) + 1;
  }

  final myRes = await supabase
      .from('likes')
      .select('post_id')
      .eq('user_id', userId)
      .inFilter('post_id', postIds);
  final myList = (myRes as List<dynamic>).cast<Map<String, dynamic>>();
  final myLikedIds =
      myList.map((r) => r['post_id'] as String?).whereType<String>().toSet();

  for (final p in posts) {
    final id = p['id'] as String? ?? '';
    p['_like_count'] = _safeInt(likeCountByPost[id]);
    p['_comment_count'] = _safeInt(commentCountByPost[id]);
    p['_is_liked'] = myLikedIds.contains(id);
  }
  return posts;
}

class _ProfileData {
  final Map<String, dynamic>? profile;
  final List<Map<String, dynamic>> posts;

  _ProfileData({this.profile, required this.posts});
}



Future<_ProfileData> _fetchProfileAndPosts(String userId) async {
  final profile = await _fetchUserProfile(userId);
  final posts = await _fetchUserPostsWithCounts(userId);
  return _ProfileData(profile: profile, posts: posts);
}

class ProfilePage extends StatefulWidget {
  final int refreshTrigger;

  /// Beğeni değişince çağrılır; akış/profil senkron kalır.
  final VoidCallback? onLikeChanged;

  /// Başka bir kullanıcının profilini göstermek için; null ise giriş yapan kullanıcı.
  final String? targetUserId;

  /// GarageCard üzerindeki Info butonuna basınca FeedPage'e gidip filtrelemek için.
  final Function(Map<String, dynamic>)? onGoToGarageFeed;

  const ProfilePage({
    super.key,
    this.refreshTrigger = 0,
    this.onLikeChanged,
    this.targetUserId,
    this.onGoToGarageFeed,
  });

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  static const String _onboardingSeenKey = 'flux_onboarding_v1_seen';
  static const String _onboardingForceKey = 'flux_onboarding_v1_force_show';
  Map<String, dynamic>? _profile;
  List<Map<String, dynamic>> _posts = [];
  bool _loading = true;
  String? _error;
  Future<List<Map<String, dynamic>>>? _savedPostsFuture;

  Future<void> _load() async {
    final currentUser = supabase.auth.currentUser;
    final effectiveUserId = widget.targetUserId ?? currentUser?.id;
    if (effectiveUserId == null || effectiveUserId.isEmpty) return;
    final isInitialLoad =
        _profile == null && _posts.isEmpty;
    if (isInitialLoad) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      // Arka planda sessizce yenile; mevcut profil ekranı hemen gösterilsin.
      setState(() {
        _error = null;
      });
    }
    try {
      final data = await _fetchProfileAndPosts(effectiveUserId);
      if (mounted) {
        setState(() {
          _profile = data.profile;
          _posts = data.posts;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ProfilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTrigger != widget.refreshTrigger ||
        oldWidget.targetUserId != widget.targetUserId) {
      _load();
      _savedPostsFuture = null;
    }
  }

  Future<void> _toggleLike(Map<String, dynamic> post, String userId) async {
    final postId = post['id'] as String?;
    if (postId == null) return;

    final isLiked = post['_is_liked'] as bool? ?? false;
    final count = _safeInt(post['_like_count']);

    setState(() {
      post['_is_liked'] = !isLiked;
      post['_like_count'] = isLiked ? count - 1 : count + 1;
    });

    try {
      if (isLiked) {
        await supabase
            .from('likes')
            .delete()
            .eq('post_id', postId)
            .eq('user_id', userId);
      } else {
        await supabase.from('likes').insert({
          'post_id': postId,
          'profile_id': userId,
        });
      }
      if (mounted) widget.onLikeChanged?.call();
    } catch (_) {
      if (mounted)
        setState(() {
          post['_is_liked'] = isLiked;
          post['_like_count'] = count;
        });
    }
  }

  Future<List<Map<String, dynamic>>> _fetchSavedPosts(String userId) async {
    final res = await supabase
        .from('saved_posts')
        .select(
            'posts(*, profiles!posts_user_id_fkey(nickname,username,full_name,avatar_url))')
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(50); // En son 50 kaydedilmiş tartışma
    final rows = (res as List).cast<Map<String, dynamic>>();
    final posts = <Map<String, dynamic>>[];
    for (final row in rows) {
      final p = row['posts'];
      if (p is Map) {
        posts.add(Map<String, dynamic>.from(p as Map));
      }
    }
    return posts;
  }

  void _handlePostDeleted(String postId) {
    if (!mounted) return;
    setState(() {
      _posts.removeWhere((p) => (p['id'] as String?) == postId);
      _savedPostsFuture = null;
    });
    // Feed tab should refresh after a post deletion from profile.
    widget.onLikeChanged?.call();
  }

  /// Find or create a 1-on-1 DM room with [otherUserId], then navigate to DirectChatPage.
  /// Uses get_dm_room_id RPC first; only creates a new room when RPC returns null.
  Future<void> startDirectMessage(String otherUserId) async {
    final currentUser = supabase.auth.currentUser;
    if (currentUser == null || otherUserId.isEmpty) return;

    try {
      // 1) Before anything else: check if a chat already exists (RPC only, no manual loops)
      final existingRoomId = await supabase.rpc(
        'get_dm_room_id',
        params: {'other_user_id': otherUserId},
      ) as dynamic;
      final roomId = existingRoomId is String
          ? (existingRoomId.isNotEmpty ? existingRoomId : null)
          : (existingRoomId != null &&
                  existingRoomId.toString().trim().isNotEmpty)
              ? existingRoomId.toString().trim()
              : null;

      if (roomId != null && roomId.isNotEmpty) {
        if (!mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                DirectChatPage(roomId: roomId, otherUserId: otherUserId),
          ),
        );
        return;
      }

      // 2) No existing room — show loading, create room + participants, then navigate
      if (!mounted) return;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(
          child: Material(
            color: Colors.transparent,
            child: SizedBox(
              width: 48,
              height: 48,
              child: CircularProgressIndicator(
                color: FluxColors.primaryAction,
                strokeWidth: 2,
              ),
            ),
          ),
        ),
      );

      final roomRes = await supabase
          .from('rooms')
          .insert({'is_group': false})
          .select('id')
          .single();
      final newRoomId = roomRes['id'] as String?;
      if (newRoomId == null || newRoomId.isEmpty) {
        if (mounted) Navigator.of(context).pop();
        return;
      }

      await supabase
          .from('room_participants')
          .insert({'room_id': newRoomId, 'profile_id': currentUser.id});
      await supabase
          .from('room_participants')
          .insert({'room_id': newRoomId, 'profile_id': otherUserId});

      if (!mounted) return;
      Navigator.of(context).pop();
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              DirectChatPage(roomId: newRoomId, otherUserId: otherUserId),
        ),
      );
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop(); // dismiss loading if visible
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sohbet açılamadı: $e')),
        );
      }
    }
  }

  void _handleLogout(BuildContext context) {
    // Kullanıcı butona bastığı an "ilk iş" LoginScreen'e yönlendiriyoruz
    final nav = appNavigatorKey.currentState;
    if (nav != null && nav.mounted) {
      nav.pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    }
    // Arka planda güvenli şekilde Supabase oturumunu kapatıyoruz
    supabase.auth.signOut().catchError((e) {
      debugPrint('Logout error: $e');
    });
  }

  void _showSettingsSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: FluxColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.35),
              blurRadius: 24,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: FluxColors.textSecondary.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Ayarlar',
                  style: TextStyle(
                    color: FluxColors.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Material(
                    color: FluxColors.surfaceElevated.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: () {
                        Navigator.of(ctx).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const BlockedUsersPage(),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color:
                                    FluxColors.textSecondary.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(Icons.block_rounded,
                                  color: FluxColors.textSecondary, size: 20),
                            ),
                            const SizedBox(width: 14),
                            Text(
                              'Engellenen Kullanıcılar',
                              style: TextStyle(
                                color: FluxColors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const Spacer(),
                            Icon(Icons.chevron_right_rounded,
                                color: FluxColors.textSecondary, size: 22),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Destek & İletişim',
                      style: TextStyle(
                        color: FluxColors.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Material(
                    color: FluxColors.surfaceElevated.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: () {
                        Navigator.of(ctx).pop();
                        showDialog<void>(
                          context: context,
                          builder: (dialogCtx) => AlertDialog(
                            backgroundColor: FluxColors.surface,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20)),
                            title: Text(
                              'Bize Ulaşın',
                              style: TextStyle(
                                  color: FluxColors.textPrimary,
                                  fontWeight: FontWeight.w500),
                            ),
                            content: Text(
                              'fluxplatforms@gmail.com',
                              style: TextStyle(
                                  color: FluxColors.textSecondary,
                                  fontSize: 15),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(dialogCtx).pop(),
                                child: Text('Tamam',
                                    style: TextStyle(
                                        color: FluxColors.primaryAction)),
                              ),
                            ],
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color:
                                    FluxColors.textSecondary.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(Icons.mail_outline,
                                  color: FluxColors.textSecondary, size: 20),
                            ),
                            const SizedBox(width: 14),
                            Text(
                              'Bize Ulaşın',
                              style: TextStyle(
                                color: FluxColors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const Spacer(),
                            Icon(Icons.chevron_right_rounded,
                                color: FluxColors.textSecondary, size: 22),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Material(
                    color: FluxColors.surfaceElevated.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: () => _replayOnboardingTutorial(context, ctx),
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color:
                                    FluxColors.primaryAction.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.auto_awesome_rounded,
                                color: FluxColors.primaryAction,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Text(
                              'Tutorial\'ı Tekrar Göster',
                              style: TextStyle(
                                color: FluxColors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const Spacer(),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: FluxColors.textSecondary,
                              size: 22,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Material(
                    color: FluxColors.surfaceElevated.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: () {
                        Navigator.of(ctx).pop();
                        showDialog<void>(
                          context: context,
                          builder: (_) => const FeedbackDialog(),
                        );
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color:
                                    FluxColors.textSecondary.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(Icons.feedback_outlined,
                                  color: FluxColors.textSecondary, size: 20),
                            ),
                            const SizedBox(width: 14),
                            Text(
                              'Geri Bildirim & Öneri',
                              style: TextStyle(
                                color: FluxColors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const Spacer(),
                            Icon(Icons.chevron_right_rounded,
                                color: FluxColors.textSecondary, size: 22),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Material(
                    color: Colors.orange.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: () {
                        Navigator.of(ctx).pop();
                        _handleLogout(context);
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Colors.orange.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(Icons.logout,
                                  color: Colors.orange, size: 20),
                            ),
                            const SizedBox(width: 14),
                            Text(
                              'Çıkış Yap',
                              style: TextStyle(
                                color: Colors.orange,
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const Spacer(),
                            Icon(Icons.chevron_right_rounded,
                                color: Colors.orange.withOpacity(0.8),
                                size: 22),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Material(
                    color: Colors.red.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: () => _showDeleteAccountConfirm(context, ctx),
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Colors.red.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(Icons.delete_forever,
                                  color: Colors.red, size: 20),
                            ),
                            const SizedBox(width: 14),
                            Text(
                              'Hesabımı Sil',
                              style: TextStyle(
                                color: Colors.red,
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const Spacer(),
                            Icon(Icons.chevron_right_rounded,
                                color: Colors.red.withOpacity(0.8), size: 22),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _replayOnboardingTutorial(
    BuildContext context,
    BuildContext sheetContext,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingSeenKey, false);
    await prefs.setBool(_onboardingForceKey, true);
    Navigator.of(sheetContext).pop();
    // Restart app tree immediately so MainScaffold opens on home tab
    // and onboarding is shown right away.
    runApp(buildApp());
  }

  Future<void> _showDeleteAccountConfirm(
      BuildContext context, BuildContext sheetContext) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: FluxColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Hesabını Silmek İstediğine Emin misin?',
          style: TextStyle(
              color: FluxColors.textPrimary, fontWeight: FontWeight.w500),
        ),
        content: Text(
          'Bu işlem geri alınamaz. Tüm verilerin, gönderilerin ve profilin kalıcı olarak silinecektir.',
          style: TextStyle(color: FluxColors.textSecondary, fontSize: 15),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text('Vazgeç',
                style: TextStyle(color: FluxColors.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text('Sil',
                style:
                    TextStyle(color: Colors.red, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    if (!context.mounted || confirmed != true) return;
    Navigator.of(sheetContext).pop();
    try {
      await Supabase.instance.client.rpc('delete_user');
      await Supabase.instance.client.auth.signOut();
      final nav = appNavigatorKey.currentState;
      if (nav != null && nav.mounted) {
        nav.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      } else {
        runApp(buildApp());
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Hesap silinirken hata oluştu: $e')),
        );
      }
    }
  }

  void _showOtherProfileMenu(BuildContext context, String otherUserId) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: FluxColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.35),
              blurRadius: 24,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: FluxColors.textSecondary.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    Material(
                      color: FluxColors.surfaceElevated.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _showReportUserDialog(context, otherUserId);
                        },
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 14),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: Colors.redAccent.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(Icons.flag_rounded,
                                    color: Colors.redAccent, size: 20),
                              ),
                              const SizedBox(width: 14),
                              Text(
                                'Kullanıcıyı Şikayet Et',
                                style: TextStyle(
                                  color: FluxColors.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const Spacer(),
                              Icon(Icons.chevron_right_rounded,
                                  color: FluxColors.textSecondary, size: 22),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Material(
                      color: FluxColors.surfaceElevated.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _blockUserFromProfile(context, otherUserId);
                        },
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 14),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: Colors.red.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(Icons.block_rounded,
                                    color: Colors.redAccent, size: 20),
                              ),
                              const SizedBox(width: 14),
                              Text(
                                'Kullanıcıyı Engelle',
                                style: TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const Spacer(),
                              Icon(Icons.chevron_right_rounded,
                                  color: FluxColors.textSecondary, size: 22),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _blockUserFromProfile(
      BuildContext context, String profileOwnerId) async {
    final currentUser = supabase.auth.currentUser;
    if (currentUser == null || profileOwnerId.isEmpty) return;
    if (currentUser.id == profileOwnerId) return;

    final isBlocked = UserService.instance.blockedUserIds.value.contains(profileOwnerId);

    if (isBlocked) {
      try {
        await UserService.instance.unblockUser(currentUser.id, profileOwnerId);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kullanıcının engeli kaldırıldı.')),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('İşlem başarısız: $e')),
        );
      }
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: FluxColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Emin misiniz?',
          style: TextStyle(
              color: FluxColors.textPrimary, fontWeight: FontWeight.w500),
        ),
        content: const Text(
          'Bu kullanıcıyı engelleyeceksiniz. Karşılıklı olarak engelleneceksiniz ve bu durum geliştiriciye bildirilecektir.',
          style: TextStyle(color: FluxColors.textSecondary, fontSize: 15),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Vazgeç',
                style: TextStyle(color: FluxColors.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Engelle',
                style: TextStyle(
                    color: Colors.redAccent, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true) return;

    try {
      await UserService.instance.blockUser(currentUser.id, profileOwnerId);
      
      // Geliştiriciyi Bildir (App Store UGC gereksinimi)
      try {
        await supabase.from('user_reports').insert({
          'reporter_id': currentUser.id,
          'reported_user_id': profileOwnerId,
          'description': 'Profil üzerinden engellendi (Otomatik Rapor)',
        });
      } catch (_) {}

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kullanıcı engellendi ve bildirildi.')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Engelleme başarısız: $e')),
      );
    }
  }


  Future<void> _showReportUserDialog(
      BuildContext context, String reportedUserId) async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _ReportUserDialog(
        reporterId: user.id,
        reportedUserId: reportedUserId,
        onDismiss: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = supabase.auth.currentUser;
    if (user == null) {
      return Scaffold(
        backgroundColor: FluxColors.background,
        body: Center(
          child: Text(
            'Giriş yapmalısınız',
            style: TextStyle(color: FluxColors.textSecondary),
          ),
        ),
      );
    }

    if (_loading) {
      final effectiveUserId = widget.targetUserId ?? user.id;
      return Scaffold(
        backgroundColor: FluxColors.background,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          title: const Text(
            'Profil',
            style: TextStyle(
              color: FluxColors.textPrimary,
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
          ),
        ),
        body: Stack(
          children: [
            // Skeleton — birebir _ProfileHeader konum ve gölgeler
            SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Cover (gerçek: height 120, gradient)
                  Container(
                    height: 120,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.white.withOpacity(0.06),
                          Colors.white.withOpacity(0.04),
                          Colors.white.withOpacity(0.03),
                        ],
                      ),
                    ),
                  ),
                  // Avatar + name + stats + button (gerçek: translate -44, padding 20)
                  Transform.translate(
                    offset: const Offset(0, -44),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        children: [
                          Container(
                            width: 88,
                            height: 88,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withOpacity(0.1),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.35),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          // İsim çubuğu (gerçek: fontSize 20, ortada)
                          Center(
                            child: Container(
                              width: 150,
                              height: 20,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.05),
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          // Stats row (yalnızca Gönderi)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 32,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.05),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Container(
                                    width: 48,
                                    height: 12,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.04),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          // Buton (gerçek: OutlinedButton borderRadius 24, padding h24 v10)
                          Center(
                            child: Container(
                              width: 180,
                              height: 44,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.05),
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.12),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.2),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 32,
              child: Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    color: const Color(0xFF4ECDC4),
                    strokeWidth: 2,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (_error != null) {
      return Scaffold(
        backgroundColor: FluxColors.background,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          title: const Text(
            'Profil',
            style: TextStyle(
              color: FluxColors.textPrimary,
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: 64,
                  color: FluxColors.error.withOpacity(0.8),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Profil yüklenirken bir sorun oluştu.',
                  style: TextStyle(
                    color: FluxColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(
                    color: FluxColors.textSecondary,
                    fontSize: 14,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Tekrar Dene'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: FluxColors.primaryAction,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final effectiveUserId = widget.targetUserId ?? user.id;
    final isMe = widget.targetUserId == null || widget.targetUserId == user.id;

    final profile = _profile;
    final posts = _posts;
    final displayName = profile?['nickname'] as String? ??
        profile?['full_name'] as String? ??
        profile?['username'] as String? ??
        user.email ??
        'Kullanıcı';
    final avatarUrl = profile?['avatar_url'] as String?;
    final authorName = profile?['nickname'] as String? ??
        profile?['username'] as String? ??
        profile?['full_name'] as String? ??
        displayName;

    const _primaryAccent = Color(0xFF4ECDC4);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: FluxBackground(
        child: DefaultTabController(
          length: isMe ? 2 : 1,
          child: NestedScrollView(
            headerSliverBuilder: (context, innerBoxIsScrolled) => [
              SliverAppBar(
                backgroundColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                surfaceTintColor: Colors.transparent,
                pinned: true,
                title: const SizedBox.shrink(),
                iconTheme: const IconThemeData(color: FluxColors.textPrimary),
                actions: [
                  if (isMe)
                    Padding(
                      padding: const EdgeInsets.only(right: 12, top: 8),
                      child: _PremiumAppBarButton(
                        icon: Icons.settings_rounded,
                        onPressed: () => _showSettingsSheet(context),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(right: 12, top: 8),
                      child: _PremiumAppBarButton(
                        icon: Icons.more_horiz_rounded,
                        onPressed: () =>
                            _showOtherProfileMenu(context, effectiveUserId),
                      ),
                    ),
                ],
              ),
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ProfileHeader(
                      userId: effectiveUserId,
                      displayName: displayName,
                      bio: profile?['bio'] as String?,
                      avatarUrl: avatarUrl,
                      postCount: posts.length,
                      likeCount: 0,
                      isMe: isMe,
                      onEditPressed: isMe
                          ? () async {
                              final ok = await showEditProfileSheet(
                                context,
                                userId: user.id,
                                profile: profile,
                              );
                              if (ok == true && mounted) _load();
                            }
                          : null,
                      onMessagePressed: !isMe
                          ? () => startDirectMessage(effectiveUserId)
                          : null,
                    ),
                  ],
                ),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _SliverTabBarDelegate(
                  TabBar(
                    indicatorColor: _primaryAccent,
                    indicatorWeight: 3,
                    dividerColor: Colors.transparent,
                    dividerHeight: 0,
                    labelColor: FluxColors.textPrimary,
                    unselectedLabelColor: FluxColors.textSecondary,
                    labelStyle: const TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 14,
                    ),
                    unselectedLabelStyle: TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 14,
                      color: FluxColors.textSecondary,
                    ),
                    tabs: isMe
                        ? const [
                            Tab(text: 'Tartışmaların'),
                            Tab(text: 'Takip Ettiklerin'),
                          ]
                        : const [Tab(text: 'Tartışmaları')],
                  ),
                ),
              ),
            ],
            body: TabBarView(
              children: [
                // Tab 1: Gönderiler (her zaman)
                ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                  itemCount: isMe
                      ? (posts.isEmpty ? 3 : posts.length + 2)
                      : (posts.isEmpty ? 2 : posts.length + 1),
                  itemBuilder: (context, index) {
                    if (posts.isEmpty) {
                      if (index == 0) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 48),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.article_outlined,
                                  size: 64,
                                  color:
                                      FluxColors.textSecondary.withOpacity(0.5),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'Henüz tartışma yok',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(
                                        color: FluxColors.textSecondary,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                      if (index == 1 && isMe) {
                        return SizedBox(
                            height: MediaQuery.of(context).padding.bottom + 80);
                      }
                      return SizedBox(
                          height: MediaQuery.of(context).padding.bottom + 80);
                    }
                    if (index >= posts.length) {
                      if (index == posts.length && isMe) {
                        return SizedBox(
                            height: MediaQuery.of(context).padding.bottom + 80);
                      }
                      return SizedBox(
                          height: MediaQuery.of(context).padding.bottom + 80);
                    }
                    final p = posts[index];
                    final postId = p['id'] as String?;
                    final postWithCurrentProfile = Map<String, dynamic>.from(p);
                    if (profile != null) {
                      postWithCurrentProfile['profiles'] =
                          Map<String, dynamic>.from(profile);
                    }
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: PostCard(
                        post: postWithCurrentProfile,
                        currentUserId: user.id,
                        nickname: authorName,
                        likeCount: _safeInt(p['_like_count']),
                        commentCount: _safeInt(p['_comment_count']),
                        isLiked: p['_is_liked'] as bool? ?? false,
                        onLikeTap: () => _toggleLike(p, user.id),
                        onSaveChanged: () {
                          if (!mounted) return;
                          setState(() => _savedPostsFuture = null);
                        },
                        onPostDeleted: _handlePostDeleted,
                        onCommentTap: postId != null
                            ? () => showCommentsSheet(context,
                                postId: postId, post: postWithCurrentProfile)
                            : null,
                      ),
                    );
                  },
                ),
                // Tab 2: Takip Ettiklerin — sadece kendi profilimde gösterilir
                if (isMe)
                  FutureBuilder<List<Map<String, dynamic>>>(
                    future: _savedPostsFuture ??= _fetchSavedPosts(user.id),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return Center(child: SpinningFluxLogo(size: 40));
                      }
                      if (snapshot.hasError) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              'Kaydedilenler yüklenemedi.\n${snapshot.error}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: FluxColors.error),
                            ),
                          ),
                        );
                      }
                      final savedPosts = snapshot.data ?? const [];
                      if (savedPosts.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.bookmark_border_rounded,
                                size: 80,
                                color:
                                    FluxColors.textSecondary.withOpacity(0.4),
                              ),
                              const SizedBox(height: 20),
                              Text(
                                'Henüz kaydedilen tartışma yok.',
                                style: TextStyle(
                                  fontSize: 16,
                                  color:
                                      FluxColors.textSecondary.withOpacity(0.9),
                                  fontWeight: FontWeight.w500,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                        itemCount: savedPosts.length,
                        itemBuilder: (context, index) {
                          final p = savedPosts[index];
                          final postId = p['id'] as String?;
                          final postWithProfile = Map<String, dynamic>.from(p);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: PostCard(
                              post: postWithProfile,
                              currentUserId: user.id,
                              nickname: null,
                              likeCount: _safeInt(p['_like_count']),
                              commentCount: _safeInt(p['_comment_count']),
                              isLiked: p['_is_liked'] as bool? ?? false,
                              onLikeTap: () {
                                // Kaydedilenler sekmesinden beğenme henüz senkron değil; profil akışı ile uyumlu değilse sonra ele alınır.
                                _toggleLike(p, user.id);
                                widget.onLikeChanged?.call();
                              },
                              onSaveChanged: () {
                                if (!mounted) return;
                                setState(() => _savedPostsFuture = null);
                              },
                              onPostDeleted: _handlePostDeleted,
                              onCommentTap: postId != null
                                  ? () => showCommentsSheet(context,
                                      postId: postId, post: postWithProfile)
                                  : null,
                            ),
                          );
                        },
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  final String userId;
  final String displayName;
  final String? bio;
  final String? avatarUrl;
  final int postCount;
  final int likeCount;
  final bool isMe;
  final VoidCallback? onEditPressed;
  final VoidCallback? onMessagePressed;

  const _ProfileHeader({
    required this.userId,
    required this.displayName,
    this.bio,
    this.avatarUrl,
    required this.postCount,
    this.likeCount = 0,
    this.isMe = true,
    this.onEditPressed,
    this.onMessagePressed,
  });

  static const double _avatarRadius = 44;

  @override
  Widget build(BuildContext context) {
    final url = avatarUrl;
    final hasValidUrl = url != null && url.isNotEmpty;

    return Column(
      children: [
        const SizedBox(height: 28),
        Transform.translate(
          offset: const Offset(0, -44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                Hero(
                  tag: 'avatar-$userId',
                  child: hasValidUrl
                      ? CircleAvatar(
                          radius: _avatarRadius,
                          backgroundColor: FluxColors.surfaceElevated,
                          backgroundImage: CachedNetworkImageProvider(url),
                          onBackgroundImageError: (_, __) {},
                        )
                      : FluxDefaultAvatar(
                          radius: _avatarRadius,
                          accentColor: FluxColors.accentForUserId(userId),
                        ),
                ),
                const SizedBox(height: 12),
                Text(
                  displayName,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: FluxColors.textPrimary,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (bio != null && bio!.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    bio!.trim(),
                    style: TextStyle(
                      fontSize: 14,
                      color: FluxColors.textSecondary.withOpacity(0.9),
                      height: 1.3,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 20),
                // Stats row: yalnızca Gönderi
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _StatItem(
                      label: 'Tartışma',
                      value: '$postCount',
                      icon: Icons.grid_view_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                // Edit Profile (isMe) or Send Message (!isMe)
                if (isMe)
                  OutlinedButton(
                    onPressed: onEditPressed,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: FluxColors.textPrimary,
                      side: BorderSide(
                          color: FluxColors.textSecondary.withOpacity(0.5)),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: const Text('Profili Düzenle'),
                  )
                else
                  FilledButton.icon(
                    onPressed: onMessagePressed,
                    icon: const Icon(Icons.send_rounded, size: 20),
                    label: const Text('Mesaj Gönder'),
                    style: FilledButton.styleFrom(
                      backgroundColor: FluxColors.primaryAction,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
              ],
            ),
          ),
        ),
      ],
    );
  }
}



class _SliverTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;

  _SliverTabBarDelegate(this.tabBar);

  @override
  double get minExtent => 48;

  @override
  double get maxExtent => 48;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: Colors.transparent,
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(covariant SliverPersistentHeaderDelegate oldDelegate) =>
      false;
}

class _StatItem extends StatelessWidget {
  final String label;
  final String value;
  final IconData? icon;
  final Color? iconColor;

  const _StatItem({
    required this.label,
    required this.value,
    this.icon,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: FluxColors.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 14,
                color: iconColor ?? FluxColors.textSecondary,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: FluxColors.textSecondary,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// iOS-style yuvarlak AppBar butonu: hafif dolgu, yumuşak dokunuş.
class _PremiumAppBarButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;

  const _PremiumAppBarButton({required this.icon, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.1),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Colors.white.withOpacity(0.08),
              width: 1,
            ),
          ),
          child: Icon(icon, size: 20, color: FluxColors.textPrimary),
        ),
      ),
    );
  }
}

const String _reportEvidenceBucket = 'report_evidence';

class _ReportUserDialog extends StatefulWidget {
  final String reporterId;
  final String reportedUserId;
  final VoidCallback onDismiss;

  const _ReportUserDialog({
    required this.reporterId,
    required this.reportedUserId,
    required this.onDismiss,
  });

  @override
  State<_ReportUserDialog> createState() => _ReportUserDialogState();
}

class _ReportUserDialogState extends State<_ReportUserDialog> {
  final _controller = TextEditingController();
  final _imagePicker = ImagePicker();
  Uint8List? _imageBytes;
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final x = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 85,
    );
    if (x == null || !mounted) return;
    try {
      final bytes = await x.readAsBytes();
      if (mounted) setState(() => _imageBytes = bytes);
    } catch (_) {}
  }

  Future<void> _submit() async {
    final description = _controller.text.trim();
    if (description.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lütfen şikayet sebebini yazın.')),
      );
      return;
    }
    setState(() => _sending = true);
    try {
      String? evidenceImageUrl;
      if (_imageBytes != null && _imageBytes!.isNotEmpty) {
        final path =
            '${widget.reporterId}/${DateTime.now().millisecondsSinceEpoch}.jpg';
        await supabase.storage
            .from(_reportEvidenceBucket)
            .uploadBinary(path, _imageBytes!);
        evidenceImageUrl =
            supabase.storage.from(_reportEvidenceBucket).getPublicUrl(path);
      }
      await supabase.from('user_reports').insert({
        'reporter_id': widget.reporterId,
        'reported_user_id': widget.reportedUserId,
        'description': description,
        if (evidenceImageUrl != null) 'evidence_image_url': evidenceImageUrl,
      });
      if (!mounted) return;
      widget.onDismiss();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bildiriminiz alındı. Teşekkürler.')),
      );
    } catch (e) {
      debugPrint('Report user error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Bir hata oluştu. Lütfen tekrar deneyin.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.of(context).size.height * 0.72;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: Container(
          decoration: BoxDecoration(
            color: FluxColors.surface,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.4),
                blurRadius: 32,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 16),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: FluxColors.textSecondary.withOpacity(0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Kullanıcıyı Şikayet Et',
                style: TextStyle(
                  color: FluxColors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Sebep ve varsa ekran görüntüsü ekleyin',
                style: TextStyle(
                  color: FluxColors.textSecondary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 20),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _controller,
                        maxLines: 4,
                        minLines: 3,
                        style: TextStyle(
                            color: FluxColors.textPrimary,
                            fontSize: 16,
                            height: 1.4),
                        decoration: InputDecoration(
                          hintText: 'Şikayet sebebi / detaylar',
                          hintStyle: TextStyle(
                              color: FluxColors.textSecondary, fontSize: 15),
                          filled: true,
                          fillColor: FluxColors.background.withOpacity(0.9),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 14),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                                color: Colors.white.withOpacity(0.08)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(
                                color:
                                    FluxColors.primaryAction.withOpacity(0.6),
                                width: 1.5),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Material(
                        color: FluxColors.surfaceElevated.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          onTap: _sending ? null : _pickImage,
                          borderRadius: BorderRadius.circular(14),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 14),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: FluxColors.primaryAction
                                        .withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(Icons.add_photo_alternate_rounded,
                                      color: FluxColors.primaryAction,
                                      size: 22),
                                ),
                                const SizedBox(width: 14),
                                Text(
                                  _imageBytes == null
                                      ? 'Ekran görüntüsü ekle'
                                      : 'Fotoğrafı değiştir',
                                  style: TextStyle(
                                      color: FluxColors.textPrimary,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w500),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (_imageBytes != null) ...[
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.memory(
                            _imageBytes!,
                            height: 140,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ],
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Text(
                    'Geliştiriciler bu bildirimi 24 saat içerisinde inceleyecek ve uygunsuz içeriği kaldıracaktır.',
                    style: TextStyle(
                      color: FluxColors.textSecondary.withOpacity(0.7),
                      fontSize: 11,
                      fontStyle: FontStyle.italic,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 16),

              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                child: Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: _sending ? null : widget.onDismiss,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          foregroundColor: FluxColors.textSecondary,
                        ),
                        child: const Text('İptal'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: _sending ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: FluxColors.primaryAction,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                          elevation: 0,
                        ),
                        child: _sending
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('Gönder',
                                style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
