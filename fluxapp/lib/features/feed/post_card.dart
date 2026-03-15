import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:timeago/timeago.dart';

import '../../services/haptic_service.dart';
import '../../services/user_service.dart';
import '../../supabase_client.dart';
import '../../theme.dart';
import '../../widgets/flux_default_avatar.dart';
import '../../widgets/spinning_flux_logo.dart';
import '../profile/profile_page.dart';
import 'full_screen_image_viewer.dart';
import '../../services/content_filter_service.dart';
import '../../widgets/ugc_report_dialog.dart';

/// Premium post card: NewsPage-style container, Poppins typography, avatar border, action bar.
class PostCard extends StatefulWidget {
  final Map<String, dynamic>? post;
  final String? currentUserId;
  final int likeCount;
  final int commentCount;
  final bool isLiked;
  final VoidCallback? onLikeTap;
  final VoidCallback? onSaveChanged;
  final VoidCallback? onCommentTap;
  final ValueChanged<String>? onPostDeleted;
  final String? nickname;

  const PostCard({
    super.key,
    this.post,
    this.currentUserId,
    this.likeCount = 0,
    this.commentCount = 0,
    this.isLiked = false,
    this.onLikeTap,
    this.onSaveChanged,
    this.onCommentTap,
    this.onPostDeleted,
    this.nickname,
  });

  static const double _cardRadius = 18;
  static const double _imageRadius = 16;
  static const double _avatarRadius = 22;
  /// Referans: solid dark bluish-grey.
  static const Color _cardBackground = Color(0xFF222B36);
  static const Color _cardBorder = Color(0xFF3D4F5C);
  /// Gönderi kutusunu çevreleyen canlı mavi/teal ışık (glow).
  static const Color _cardGlow = Color(0xFF32E1FF);

  /// Supabase Transform API ile thumbnail URL üretir.
  /// Supabase storage URL'lerine ?width=&quality= parametresi ekler.
  /// Diğer URL'ler (CDN, harici) olduğu gibi döndürülür.
  static String _thumbnailUrl(String url, {int width = 800, int quality = 70}) {
    try {
      final uri = Uri.parse(url);
      // Supabase storage objesi mi kontrol et (/storage/v1/object/public/)
      if (uri.path.contains('/storage/v1/object/public/')) {
        final params = Map<String, String>.from(uri.queryParameters)
          ..['width'] = width.toString()
          ..['quality'] = quality.toString();
        return uri.replace(queryParameters: params).toString();
      }
    } catch (_) {}
    return url;
  }

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  bool _isSaved = false;

  @override
  void initState() {
    super.initState();
    _loadInitialSaved();
  }

  void _loadInitialSaved() {
    final postId = widget.post?['id'] as String?;
    final userId = supabase.auth.currentUser?.id;
    if (postId == null || userId == null) return;

    Future.microtask(() async {
      try {
        final existing = await supabase
            .from('saved_posts')
            .select('post_id')
            .eq('user_id', userId)
            .eq('post_id', postId)
            .maybeSingle();
        if (!mounted) return;
        setState(() => _isSaved = existing != null);
      } catch (_) {
        // Kaydedilmiş durumu kritik değil; sessizce yut.
      }
    });
  }

  String _cleanContent(String raw) {
    if (raw.isEmpty) return raw;
    var text = raw.replaceAll(r'\n', '\n');
    
    // Eski sistemde başlık, içeriğin başına "# Başlık" olarak ekleniyordu.
    // Eğer metin '#' ile başlıyorsa bu satırı analiz et.
    if (text.trimLeft().startsWith('#')) {
      final newlineIndex = text.indexOf('\n');
      if (newlineIndex != -1) {
        // Çok satırlı içerik.
        final rest = text.substring(newlineIndex).trim();
        // Eğer geriye kalan kısım doluysa, ilk satır (başlık) gereksizdir, at.
        // Bu sayede "Başlık\n\nİçerik" şeklindeki tekrarları önlemiş oluruz.
        if (rest.isNotEmpty) {
          return rest;
        }
        // Geriye kalan kısım boşsa, sadece başlık vardır. Başlıktaki # işaretini temizle ve döndür.
        return text.substring(0, newlineIndex).replaceFirst('#', '').trim();
      } else {
        // Tek satır ve # ile başlıyor. Sadece # işaretini temizle.
        return text.replaceFirst('#', '').trim();
      }
    }
    return text.trim();
  }

  @override
  Widget build(BuildContext context) {
    final rawContent = widget.post?['content'] as String? ?? '';
    final content = _cleanContent(rawContent);
    final postId = widget.post?['id'] as String?;
    final imageUrl = widget.post?['image_url'] as String?;
    final profile = widget.post?['profiles'] is Map
        ? widget.post!['profiles'] as Map<String, dynamic>?
        : null;
    final rawFromProfile = profile != null
        ? ((profile['nickname'] ?? profile['username'] ?? profile['full_name']) as String?)
        : null;
    final fromProfile = FluxColors.sanitizeDisplayName(rawFromProfile);
    final authorName = widget.nickname ?? fromProfile ?? widget.post?['author_username'] as String? ?? 'Kullanıcı';
    final avatarUrl = profile?['avatar_url'] as String?;
    final authorUserId = widget.post?['user_id'] as String? ?? '';
    final showActions = postId != null;
    final createdAt = widget.post?['created_at'] as String?;
    final accentColor = FluxColors.accentForUserId(authorUserId);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: PostCard._cardBackground,
        borderRadius: BorderRadius.circular(PostCard._cardRadius),
        border: Border.all(
          color: PostCard._cardBorder,
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: PostCard._cardGlow.withOpacity(0.06),
            blurRadius: 18,
            spreadRadius: 0,
            offset: const Offset(0, 0),
          ),
          BoxShadow(
            color: PostCard._cardGlow.withOpacity(0.06),
            blurRadius: 24,
            spreadRadius: -2,
            offset: const Offset(-2, -2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: Avatar (Hero + tap -> Profile), Name + Time, More
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                GestureDetector(
                  onTap: () {
                    HapticService.instance.selectionClick();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ProfilePage(
                          targetUserId: authorUserId.isEmpty ? null : authorUserId,
                        ),
                      ),
                    );
                  },
                  child: Hero(
                    tag: 'post-avatar-$postId-${identityHashCode(this)}',
                    child: _buildAvatar(avatarUrl, accentColor),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      HapticService.instance.selectionClick();
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ProfilePage(
                            targetUserId: authorUserId.isEmpty ? null : authorUserId,
                          ),
                        ),
                      );
                    },
                    behavior: HitTestBehavior.opaque,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          authorName,
                          style: const TextStyle(
                            fontFamily: null,
                            fontWeight: FontWeight.w500,
                            fontSize: 15,
                            color: Colors.white,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (_formatTime(createdAt).isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            _formatTime(createdAt),
                            style: const TextStyle(
                              fontFamily: null,
                              fontWeight: FontWeight.w400,
                              fontSize: 12,
                              color: FluxColors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () {
                    HapticService.instance.lightImpact();
                    _showPostActionsSheet(context, postId, content);
                  },
                  icon: Icon(
                    Icons.more_horiz_rounded,
                    size: 22,
                    color: FluxColors.textSecondary.withOpacity(0.8),
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                ),
              ],
            ),
            // Content text
            if (content.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                ContentFilterService.isObjectionable(content)
                    ? ContentFilterService.scrubContent(content)
                    : content,
                style: const TextStyle(
                  fontFamily: null,
                  fontSize: 15,
                  height: 1.5,
                  color: FluxColors.textPrimary,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
            // Image
            if (imageUrl != null && imageUrl.isNotEmpty) ...[
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () {
                  if (imageUrl.isEmpty) return;
                  HapticService.instance.lightImpact();
                  final tag = 'post-image-${postId ?? identityHashCode(this)}';
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => FullScreenImageViewer(
                        imageUrl: imageUrl,
                        heroTag: tag,
                      ),
                    ),
                  );
                },
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(PostCard._imageRadius),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.1),
                      width: 1,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(PostCard._imageRadius),
                    child: Hero(
                      tag: 'post-image-$postId-${identityHashCode(this)}',
                      child: CachedNetworkImage(
                        imageUrl: PostCard._thumbnailUrl(imageUrl),
                        height: 220,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => Container(
                          height: 220,
                          color: FluxColors.surfaceElevated,
                          child: const Center(
                            child: SpinningFluxLogo(size: 32),
                          ),
                        ),
                        errorWidget: (_, __, ___) => _placeholderBox(),
                      ),
                    ),
                  ),
                ),
              ),
            ] else if (content.isEmpty) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(PostCard._imageRadius),
                child: Container(
                  height: 180,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(PostCard._imageRadius),
                    border: Border.all(color: Colors.white.withOpacity(0.1)),
                    gradient: const LinearGradient(
                      colors: [
                        FluxColors.neonCyan,
                        FluxColors.neonGreen,
                      ],
                    ),
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.play_circle_fill,
                      color: Colors.white,
                      size: 48,
                    ),
                  ),
                ),
              ),
            ],
            // Action bar
            if (showActions) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  _ActionButton(
                    icon: _isSaved
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    iconColor: _isSaved
                        ? FluxColors.primaryAction
                        : FluxColors.textSecondary,
                    labelColor: _isSaved
                        ? FluxColors.primaryAction
                        : FluxColors.textSecondary,
                    label: _isSaved ? 'Takipte' : 'Takip',
                    highlighted: _isSaved,
                    tooltip: _isSaved
                        ? 'Tartışmayı takipten çıkar'
                        : 'Tartışmayı takip et',
                    onTap: () {
                      HapticService.instance.lightImpact();
                      _toggleSave(postId);
                    },
                  ),
                  const SizedBox(width: 12),
                  _ActionButton(
                    icon: CupertinoIcons.text_bubble,
                    iconColor: FluxColors.textSecondary,
                    label: widget.commentCount > 0 ? '${widget.commentCount}' : null,
                    highlighted: widget.commentCount > 0,
                    onTap: widget.onCommentTap,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  static bool _trLocaleInitialized = false;

  static String _formatTime(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    if (!_trLocaleInitialized) {
      _trLocaleInitialized = true;
      setLocaleMessages('tr', TrMessages());
      setDefaultLocale('tr');
    }
    try {
      final dt = DateTime.parse(iso).toLocal();
      return format(dt, locale: 'tr');
    } catch (_) {
      return '';
    }
  }

  Widget _buildAvatar(String? url, Color accentColor) {
    final child = url != null && url.isNotEmpty
        ? CircleAvatar(
            radius: PostCard._avatarRadius,
            backgroundImage: CachedNetworkImageProvider(url),
            onBackgroundImageError: (_, __) {},
          )
        : FluxDefaultAvatar(radius: PostCard._avatarRadius, accentColor: accentColor);
    return Container(
      width: PostCard._avatarRadius * 2,
      height: PostCard._avatarRadius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withOpacity(0.15),
          width: 1.5,
        ),
      ),
      child: child,
    );
  }

  Widget _placeholderBox() {
    return Container(
      height: 160,
      decoration: BoxDecoration(
        color: FluxColors.surfaceElevated,
      ),
      child: Center(
        child: Icon(
          Icons.image_not_supported_rounded,
          color: FluxColors.textSecondary.withOpacity(0.5),
          size: 40,
        ),
      ),
    );
  }

  void _showPostActionsSheet(BuildContext context, String? postId, String content) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: FluxColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final currentUserId = widget.currentUserId;
        final authorUserId = widget.post?['user_id'] as String? ?? '';
        final isOwner = currentUserId != null && currentUserId.isNotEmpty && currentUserId == authorUserId;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.share, color: Colors.white),
                title: const Text(
                  'Paylaş',
                  style: TextStyle(color: Colors.white, fontSize: 16),
                ),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  HapticService.instance.lightImpact();
                  await _sharePost(postId, content);
                },
              ),
              if (!isOwner) ...[
                ListTile(
                  leading: const Icon(
                    Icons.flag_outlined,
                    color: Colors.redAccent,
                  ),
                  title: const Text(
                    'Şikayet et',
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    HapticService.instance.mediumImpact();
                    await _reportPost(context, postId, authorUserId);
                  },
                ),
                ListTile(
                  leading: Icon(
                    Icons.block,
                    color: Colors.grey.shade300,
                  ),
                  title: const Text(
                    'Engelle',
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    HapticService.instance.heavyImpact(); // Engelleme ciddi aksiyon
                    await _blockAuthor(context, authorUserId);
                  },
                ),
              ],
              if (isOwner) ...[
                const Divider(
                  height: 8,
                  color: Colors.white12,
                ),
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.redAccent,
                  ),
                  title: const Text(
                    'Sil',
                    style: TextStyle(color: Colors.redAccent, fontSize: 16),
                  ),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    HapticService.instance.warning(); // Silme uyarısı
                    await _confirmAndDeletePost(context, postId, authorUserId);
                  },
                ),
              ],
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  Future<void> _confirmAndDeletePost(
    BuildContext context,
    String? postId,
    String authorUserId,
  ) async {
    if (postId == null || postId.isEmpty) return;
    final currentUserId = supabase.auth.currentUser?.id ?? widget.currentUserId;
    if (currentUserId == null || currentUserId.isEmpty || currentUserId != authorUserId) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sadece kendi gönderini silebilirsin.')),
      );
      return;
    }

    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          backgroundColor: FluxColors.surface,
          title: const Text(
            'Gönderi silinsin mi?',
            style: TextStyle(color: FluxColors.textPrimary),
          ),
          content: const Text(
            'Bu işlem geri alınamaz.',
            style: TextStyle(color: FluxColors.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: const Text('Vazgeç'),
            ),
            TextButton(
              onPressed: () {
                HapticService.instance.heavyImpact(); // Silme onayı
                Navigator.of(dialogCtx).pop(true);
              },
              child: const Text(
                'Sil',
                style: TextStyle(color: Colors.redAccent),
              ),
            ),
          ],
        );
      },
    );
    if (shouldDelete != true) return;

    try {
      await supabase
          .from('posts')
          .delete()
          .eq('id', postId)
          .eq('user_id', currentUserId);
      if (!mounted) return;
      HapticService.instance.success(); // Başarıyla silindi
      widget.onPostDeleted?.call(postId);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gönderi silindi.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gönderi silinemedi: $e')),
      );
    }
  }

  Future<void> _toggleSave(String? postId) async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (!mounted) return;
      showFluxSnackBar(
        context,
        const SnackBar(
          duration: Duration(milliseconds: 2200),
          content: Text('Tartışmayı takip etmek için giriş yapmalısın.'),
        ),
      );
      return;
    }
    if (postId == null || postId.isEmpty) return;

    final newValue = !_isSaved;
    setState(() => _isSaved = newValue);

    try {
      if (newValue) {
        await supabase.from('saved_posts').insert({
          'user_id': user.id,
          'post_id': postId,
        });
        if (!mounted) return;
        widget.onSaveChanged?.call();
        showFluxSnackBar(
          context,
          const SnackBar(
            duration: Duration(milliseconds: 1800),
            content: Text('Takibe alındı.'),
          ),
        );
      } else {
        await supabase
            .from('saved_posts')
            .delete()
            .eq('user_id', user.id)
            .eq('post_id', postId);
        if (!mounted) return;
        widget.onSaveChanged?.call();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaved = !newValue);
      showFluxSnackBar(
        context,
        SnackBar(
          duration: const Duration(milliseconds: 2200),
          content: Text('Takip güncellenemedi: $e'),
        ),
      );
    }
  }

  Future<void> _sharePost(String? postId, String content) async {
    final preview = content.trim().isNotEmpty ? content.trim() : 'Bu gönderiye bir bak!';
    final shortened = preview.length > 140 ? '${preview.substring(0, 137)}...' : preview;

    // Deep link: uygulama yüklüyse doğrudan içeriği açar.
    // Yüklü değilse tarayıcı üzerinden App Store / Google Play'e yönlendiririz.
    // Universal link olarak flux-app.app alan adını kullanıyoruz;
    // Native deep link scheme olarak da 'fluxapp://post/<id>' ekliyoruz.
    final deepLink = postId != null && postId.isNotEmpty
        ? 'https://flux-app.app/post/$postId'
        : 'https://flux-app.app/';

    final text = 'FLUX\'ta şu paylaşıma bak!\n\n$shortened\n\n$deepLink';

    try {
      await Share.share(text, subject: 'FLUX Gönderisi');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Paylaşma başarısız: $e')),
      );
    }
  }

  Future<void> _reportPost(
    BuildContext context,
    String? postId,
    String? authorUserId,
  ) async {
    if (authorUserId == null || authorUserId.isEmpty) return;

    showDialog(
      context: context,
      builder: (ctx) => UgcReportDialog(
        postId: postId,
        reportedUserId: authorUserId,
        contentPreview: widget.post?['content'],
      ),
    );
  }


  Future<void> _blockAuthor(BuildContext context, String authorUserId) async {
    if (authorUserId.isEmpty) return;

    final currentUser = supabase.auth.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Engellemek için giriş yapmalısın.')),
      );
      return;
    }

    if (currentUser.id == authorUserId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kendinizi engelleyemezsiniz.')),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: FluxColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text(
            'Engelle?',
            style: TextStyle(color: Colors.white),
          ),
          content: const Text(
            'Bu kişinin gönderilerini artık görmeyeceksin.',
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text(
                'Vazgeç',
                style: TextStyle(color: Colors.white70),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text(
                'Engelle',
                style: TextStyle(color: Colors.redAccent),
              ),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true) return;

    try {
      // Engelle ve Geliştiriciyi Bildir (App Store UGC gereksinimi: "Blocking should also notify the developer")
      await UserService.instance.blockUser(currentUser.id, authorUserId);
      
      // Otomatik şikayet kaydı oluştur (Geliştiriciyi bilgilendir)
      try {
        await supabase.from('user_reports').insert({
          'reporter_id': currentUser.id,
          'reported_user_id': authorUserId,
          'reported_post_id': widget.post?['id'],
          'description': 'Kullanıcı engellendi (Otomatik Rapor)',
        });
      } catch (re) {
        debugPrint('Auto-report silent error: $re');
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kullanıcı engellendi ve bildirildi.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Kullanıcı engellenemedi: $e')),
      );
    }
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color? labelColor;
  final String? label;
  final bool highlighted;
  final VoidCallback? onTap;
  final String? tooltip;

  const _ActionButton({
    required this.icon,
    required this.iconColor,
    this.labelColor,
    this.label,
    this.highlighted = false,
    this.onTap,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = labelColor ?? FluxColors.textSecondary;
    final button = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        splashColor: iconColor.withOpacity(0.12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: highlighted
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      iconColor.withOpacity(0.16),
                      iconColor.withOpacity(0.08),
                    ],
                  )
                : null,
            border: Border.all(
              color: highlighted
                  ? iconColor.withOpacity(0.62)
                  : iconColor.withOpacity(0.35),
              width: highlighted ? 1.15 : 1,
            ),
            color: highlighted
                ? Colors.white.withOpacity(0.03)
                : Colors.white.withOpacity(0.02),
            boxShadow: highlighted
                ? [
                    BoxShadow(
                      color: iconColor.withOpacity(0.18),
                      blurRadius: 10,
                      spreadRadius: 0.5,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                transitionBuilder: (child, animation) => ScaleTransition(
                  scale: Tween<double>(begin: 0.92, end: 1.0).animate(animation),
                  child: FadeTransition(opacity: animation, child: child),
                ),
                child: Icon(
                  icon,
                  key: ValueKey<String>('icon-$icon-$highlighted'),
                  size: 18,
                  color: iconColor,
                ),
              ),
              if (label != null && label!.isNotEmpty) ...[
                const SizedBox(width: 6),
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  style: TextStyle(
                    fontFamily: null,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: textColor,
                  ),
                  child: Text(label!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (tooltip == null || tooltip!.trim().isEmpty) return button;
    return Tooltip(
      message: tooltip!,
      waitDuration: const Duration(milliseconds: 250),
      preferBelow: false,
      child: button,
    );
  }
}
