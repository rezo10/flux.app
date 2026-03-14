import 'dart:async';
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../supabase_client.dart';
import '../../theme.dart';
import '../../services/haptic_service.dart';
import '../../widgets/chat_input_bar.dart';
import '../../widgets/flux_default_avatar.dart';
import '../../widgets/spinning_flux_logo.dart';
import '../profile/profile_page.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Public entry point
// ─────────────────────────────────────────────────────────────────────────────

void showCommentsSheet(
  BuildContext context, {
  required String postId,
  Map<String, dynamic>? post,
}) {
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'comments_sheet',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 380),
    pageBuilder: (ctx, anim1, anim2) => const SizedBox.shrink(),
    transitionBuilder: (ctx, anim1, anim2, _) {
      final curved = CurvedAnimation(parent: anim1, curve: Curves.easeOutCubic);
      final slide = Tween<Offset>(
        begin: const Offset(0, 1),
        end: Offset.zero,
      ).animate(curved);
      final mq = MediaQuery.of(ctx);
      return Stack(
        children: [
          // ── Blur + dim barrier ───────────────────────────────────────────
          Positioned.fill(
            child: FadeTransition(
              opacity: Tween<double>(begin: 0, end: 1).animate(curved),
              child: BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: 10 * anim1.value,
                  sigmaY: 10 * anim1.value,
                ),
                child: GestureDetector(
                  onTap: () => Navigator.of(ctx).pop(),
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.35 * anim1.value),
                  ),
                ),
              ),
            ),
          ),
          // ── Floating sheet ───────────────────────────────────────────────
          AnimatedPositioned(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            left: 10,
            right: 10,
            top: mq.padding.top + 56,
            bottom: mq.viewInsets.bottom > 0 
                ? mq.viewInsets.bottom + 12 
                : mq.padding.bottom + 56,
            child: SlideTransition(
              position: slide,
              child: Material(
                type: MaterialType.transparency,
                child: MediaQuery.removePadding(
                  context: ctx,
                  removeTop: true,
                  removeBottom: true,
                  child: _CommentsSheet(
                    postId: postId,
                    post: post,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Helper: yanıt referansı
// ─────────────────────────────────────────────────────────────────────────────

class _CommentRef {
  final String id;
  final String content;
  final String? replyToProfileId;
  final String? replyToDisplayName;

  _CommentRef({
    required this.id,
    required this.content,
    this.replyToProfileId,
    this.replyToDisplayName,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// Main sheet widget
// ─────────────────────────────────────────────────────────────────────────────

class _CommentsSheet extends StatefulWidget {
  final String postId;
  final Map<String, dynamic>? post;

  const _CommentsSheet({
    required this.postId,
    this.post,
  });

  @override
  State<_CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<_CommentsSheet> {
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  final StreamController<List<Map<String, dynamic>>> _streamCtrl =
      StreamController.broadcast();
  RealtimeChannel? _realtimeChannel;

  bool _sendingImage = false;
  Uint8List? _selectedImageBytes;
  String? _selectedMimeType;
  _CommentRef? _replyRef;

  List<Map<String, dynamic>> _latestComments = [];
  List<Map<String, dynamic>> _optimisticComments = []; // Anlık görünecek yorumlar
  Map<String, dynamic>? _myProfile; // Mevcut kullanıcı profil cache

  Map<String, dynamic>? _loadedPost;

  // ── post content ──────────────────────────────────────────────────────────
  String get _postContent {
    final src = widget.post ?? _loadedPost;
    if (src == null) return '';
    return src['content']?.toString() ?? '';
  }

  String get _cleanPostContent {
    var raw = _postContent.replaceAll(r'\n', '\n');
    final lines = raw.split('\n');
    final seen = <String>{};
    final buf = StringBuffer();
    for (final line in lines) {
      final c = line.replaceAll('#', '').trim();
      if (c.isEmpty) continue;
      if (seen.add(c)) {
        if (buf.isNotEmpty) buf.write(' ');
        buf.write(c);
      }
    }
    return buf.toString();
  }

  // ── lifecycle ─────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    if (widget.post == null) _fetchPost();
    _loadMyProfile(); // Kendi profilimizi cache'le
    _startStream();
  }

  Future<void> _fetchPost() async {
    try {
      final res = await supabase
          .from('posts')
          .select('content')
          .eq('id', widget.postId)
          .maybeSingle();
      if (res != null && mounted) {
        setState(() => _loadedPost = Map<String, dynamic>.from(res));
      }
    } catch (_) {}
  }

  Future<void> _loadMyProfile() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    try {
      final res = await supabase
          .from('profiles')
          .select('id, nickname, username, full_name, avatar_url')
          .eq('id', user.id)
          .maybeSingle();
      if (res != null && mounted) {
        setState(() => _myProfile = Map<String, dynamic>.from(res as Map));
      }
    } catch (_) {}
  }

  void _startStream() {
    _refetch();
    _realtimeChannel =
        supabase.channel('comments:${widget.postId}').onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'comments',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'post_id',
                value: widget.postId,
              ),
              callback: (_) => _refetch(),
            );
    _realtimeChannel!.subscribe();
  }

  Future<void> _refetch() async {
    try {
      final res = await supabase
          .from('comments')
          .select(
              '*, profiles!profile_id(id, nickname, username, full_name, avatar_url)')
          .eq('post_id', widget.postId)
          .order('created_at', ascending: false);
      final fetched = List<Map<String, dynamic>>.from(res as List);
      if (!_streamCtrl.isClosed) {
        // Optimistik yorumları temizle: artık gerçek veri var
        if (mounted) {
          setState(() {
            _optimisticComments.removeWhere((opt) =>
              fetched.take(10).any((f) =>
                f['profile_id'] == opt['profile_id'] &&
                f['content'] == opt['content'] &&
                (f['message_type'] ?? 'text') == (opt['message_type'] ?? 'text')));
          });
        }
        _streamCtrl.add(fetched);
      }
    } catch (e) {
      if (!_streamCtrl.isClosed) _streamCtrl.addError(e);
    }
  }

  @override
  void dispose() {
    _realtimeChannel?.unsubscribe();
    if (_realtimeChannel != null) supabase.removeChannel(_realtimeChannel!);
    _streamCtrl.close();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ── send ──────────────────────────────────────────────────────────────────
  Future<void> _send() async {
    final text = _textController.text.trim();
    final hasImg = _selectedImageBytes != null;
    if (text.isEmpty && !hasImg) return;

    final user = supabase.auth.currentUser;
    if (user == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Yorum yapmak için giriş yapmalısın.')),
      );
      return;
    }

    if (hasImg) {
      await _uploadAndSendImage(user.id);
    }
    if (text.isNotEmpty) {
      _textController.clear();
      // Optimistik yorum: anında ekle
      final fakeId = 'local_${DateTime.now().millisecondsSinceEpoch}';
      final fakeComment = {
        'id': fakeId,
        'post_id': widget.postId,
        'profile_id': user.id,
        'content': text,
        'message_type': 'text',
        'created_at': DateTime.now().toUtc().toIso8601String(),
        if (_replyRef != null)
          'reply_to_comment_id': int.tryParse(_replyRef!.id),
        // Profil bilgisini ekle — avatar anında görünsün
        'profiles': _myProfile ?? {
          'id': user.id,
          'nickname': null,
          'username': null,
          'full_name': null,
          'avatar_url': null,
        },
      };
      if (mounted) setState(() => _optimisticComments.insert(0, fakeComment));
      final savedReplyRef = _replyRef;
      if (mounted) setState(() => _replyRef = null);
      _scrollToBottom();
      try {
        await supabase.from('comments').insert({
          'post_id': widget.postId,
          'profile_id': user.id,
          'content': text,
          if (savedReplyRef != null)
            'reply_to_comment_id': int.tryParse(savedReplyRef.id),
        });
        HapticService.instance.selectionClick();
      } catch (e) {
        // Optimistik yorumu geri al
        if (mounted) setState(() => _optimisticComments.removeWhere((c) => c['id'] == fakeId));
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gönderilemedi: $e')),
        );
      }
    }
  }

  Future<void> _uploadAndSendImage(String userId) async {
    final bytes = _selectedImageBytes;
    if (bytes == null) return;
    setState(() => _sendingImage = true);
    try {
      final fileName = '${DateTime.now().millisecondsSinceEpoch}.jpg';
      final path = 'chat_images/comments/${widget.postId}/$fileName';
      await supabase.storage.from('chat_uploads').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              contentType: _selectedMimeType ?? 'image/jpeg',
              upsert: true,
            ),
          );
      final url = supabase.storage.from('chat_uploads').getPublicUrl(path);
      await supabase.from('comments').insert({
        'post_id': widget.postId,
        'profile_id': userId,
        'content': url,
        'message_type': 'image',
        if (_replyRef != null)
          'reply_to_comment_id': int.tryParse(_replyRef!.id),
      });
      if (mounted) {
        setState(() {
          _selectedImageBytes = null;
          _selectedMimeType = null;
          _replyRef = null;
        });
      }
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Görsel yüklenemedi: $e')),
      );
    } finally {
      if (mounted) setState(() => _sendingImage = false);
    }
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      Future.delayed(const Duration(milliseconds: 100), () {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  // ── image pick ────────────────────────────────────────────────────────────
  void _showAttachSheet() {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: const Text('Görsel ekle',
            style:
                TextStyle(fontSize: 13, color: CupertinoColors.inactiveGray)),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              _pickImage(ImageSource.camera);
            },
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(CupertinoIcons.camera, color: CupertinoColors.systemBlue),
                SizedBox(width: 10),
                Text('Kamera',
                    style: TextStyle(
                        fontSize: 18, color: CupertinoColors.systemBlue)),
              ],
            ),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              _pickImage(ImageSource.gallery);
            },
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(CupertinoIcons.photo, color: CupertinoColors.systemBlue),
                SizedBox(width: 10),
                Text('Galeri',
                    style: TextStyle(
                        fontSize: 18, color: CupertinoColors.systemBlue)),
              ],
            ),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Vazgeç',
              style:
                  TextStyle(fontSize: 18, color: CupertinoColors.systemBlue)),
        ),
      ),
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final xFile = await picker.pickImage(
        source: source, imageQuality: 85, maxWidth: 1600);
    if (xFile == null || !mounted) return;
    try {
      final bytes = await xFile.readAsBytes();
      if (bytes.isEmpty || !mounted) return;
      HapticService.instance.selectionClick();
      setState(() {
        _selectedImageBytes = bytes;
        _selectedMimeType = xFile.mimeType ?? 'image/jpeg';
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Görsel okunamadı: $e')),
      );
    }
  }

  // ── build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 24,
              spreadRadius: 0),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: _PremiumBackground(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(child: _buildChatArea()),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_selectedImageBytes != null)
                  _ImageDraftPreview(
                    imageBytes: _selectedImageBytes!,
                    onRemove: () => setState(() {
                      _selectedImageBytes = null;
                      _selectedMimeType = null;
                    }),
                  ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: _replyRef == null
                      ? const SizedBox.shrink(key: ValueKey('no-reply'))
                      : _ReplyPreviewCard(
                          key: const ValueKey('reply'),
                          replyToName:
                              _replyRef!.replyToDisplayName ?? 'Kullanıcı',
                          replyToAccentColor: FluxColors.accentForUserId(
                              _replyRef!.replyToProfileId ?? ''),
                          content: _replyRef!.content,
                          onClose: () => setState(() => _replyRef = null),
                        ),
                ),
                ChatInputBar(
                  controller: _textController,
                  onSend: _send,
                  onAttachTap: _showAttachSheet,
                  hintText: 'Sohbete katıl...',
                  sending: _sendingImage,
                  hasImageDraft: _selectedImageBytes != null,
                  showAttachButton: true,
                  premiumStyle: true,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final content = _cleanPostContent;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        _buildHeaderContent(content),
        // ── Kapat butonu (sağ üst) ──────────────────────────────────────────
        Positioned(
          top: 8,
          right: 8,
          child: GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.12),
                  width: 0.8,
                ),
              ),
              child: Icon(
                Icons.close_rounded,
                size: 16,
                color: Colors.white.withValues(alpha: 0.55),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeaderContent(String content) {
    return Container(
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 0),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            FluxColors.surface,
            FluxColors.surface.withValues(alpha: 0.92),
          ],
        ),
        border: Border(
          bottom: BorderSide(
            color: FluxColors.chatAccent.withValues(alpha: 0.12),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Drag handle
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // "TARTIŞMA" badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  FluxColors.chatAccent.withValues(alpha: 0.18),
                  FluxColors.neonCyan.withValues(alpha: 0.10),
                ],
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: FluxColors.chatAccent.withValues(alpha: 0.30),
                width: 0.8,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.forum_rounded,
                  size: 12,
                  color: FluxColors.chatAccent.withValues(alpha: 0.9),
                ),
                const SizedBox(width: 6),
                Text(
                  'TARTIŞMA',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: FluxColors.chatAccent.withValues(alpha: 0.95),
                    letterSpacing: 1.8,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Decorative thin line + post content + thin line
          if (content.isNotEmpty)
            ..._buildDividerRow(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  content,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: FluxColors.textPrimary.withValues(alpha: 0.85),
                    height: 1.45,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  List<Widget> _buildDividerRow({required Widget child}) {
    final line = Expanded(
      child: Container(
        height: 0.5,
        color: Colors.white.withValues(alpha: 0.08),
      ),
    );
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            line,
            Expanded(flex: 6, child: child),
            line,
          ],
        ),
      ),
    ];
  }

  Widget _buildChatArea() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _streamCtrl.stream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: SpinningFluxLogo());
        }
        if (snapshot.hasError) {
          return Center(
            child: Text('Hata: ${snapshot.error}',
                style: const TextStyle(color: Colors.white)),
          );
        }
        final streamComments = snapshot.data ?? [];
        
        // Optimistik yorumları birleştir — gerçek veriye geçilmemiş olanlar listenin başında
        final allComments = <Map<String, dynamic>>[];
        allComments.addAll(streamComments);
        for (final opt in _optimisticComments.reversed) {
          final exists = streamComments.take(15).any((c) =>
            c['profile_id'] == opt['profile_id'] &&
            c['content'] == opt['content']);
          if (!exists) {
            allComments.insert(0, opt);
          }
        }
        final comments = allComments;
        _latestComments = comments;

        if (comments.isEmpty) {
          return Center(
            child: Text(
              'Henüz yorum yok.\nİlk yorumu sen yaz!',
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: FluxColors.textSecondary.withValues(alpha: 0.9),
                  fontSize: 15),
            ),
          );
        }

        final currentUserId = supabase.auth.currentUser?.id;

        return ListView.builder(
          controller: _scrollController,
          reverse: true,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          itemCount: comments.length,
          itemBuilder: (ctx, index) {
            final c = comments[index];
            final isMe = c['profile_id'] == currentUserId;
            final content = (c['content'] as String? ?? '').trim();
            final messageType = (c['message_type'] as String?) ?? 'text';
            final isImage = messageType == 'image';
            final userId = c['profile_id'] as String? ?? '';
            // comments.id is bigint → convert to String for local use
            final commentId = c['id']?.toString();

            // Profil
            final profileRaw = c['profiles'];
            final profile = profileRaw is Map<String, dynamic>
                ? profileRaw
                : (profileRaw is Map
                    ? Map<String, dynamic>.from(profileRaw)
                    : null);
            final nickname = (profile?['nickname'] as String?)?.trim();
            final username = (profile?['username'] as String?)?.trim();
            final fullName = (profile?['full_name'] as String?)?.trim();
            final rawName = (nickname != null && nickname.isNotEmpty)
                ? nickname
                : (username != null && username.isNotEmpty)
                    ? username
                    : (fullName != null && fullName.isNotEmpty
                        ? fullName
                        : null);
            final displayName = FluxColors.sanitizeDisplayName(rawName) ??
                (isMe ? 'Sen' : 'Kullanıcı');
            final avatarUrl = (profile?['avatar_url'] as String?)?.trim();

            // Gruplandırma: bir sonraki (daha eski) mesaj aynı kullanıcı mı?
            final nextC =
                index + 1 < comments.length ? comments[index + 1] : null;
            final prevC = index > 0 ? comments[index - 1] : null;
            final nextUserId = nextC?['profile_id'] as String?;
            final prevUserId = prevC?['profile_id'] as String?;
            final isFirstInSeq =
                index == comments.length - 1 || userId != nextUserId;
            final isLastInSeq = index == 0 || userId != prevUserId;
            final bottomMargin =
                (index > 0 && userId == prevUserId) ? 2.0 : 20.0;

            // Tarih ayırıcı
            final currKey = _dateKey(c['created_at'] as String?);
            final nextKey =
                nextC != null ? _dateKey(nextC['created_at'] as String?) : '';
            final showDate = index == comments.length - 1 || currKey != nextKey;
            final dateLabel = _formatDateSep(c['created_at'] as String?);

            // Yanıt bloğu
            // reply_to_comment_id is bigint → toString for comparison
            final replyToId = c['reply_to_comment_id']?.toString();
            String? replyPreview;
            String? replyToSenderName;
            String? replyToProfileId;
            if (replyToId != null && replyToId.isNotEmpty) {
              for (final m in _latestComments) {
                if (m['id']?.toString() == replyToId) {
                  final origType = (m['message_type'] as String?) ?? 'text';
                  replyPreview = origType == 'image'
                      ? 'Fotoğraf'
                      : (m['content'] as String?)?.trim();
                  replyPreview ??= '';
                  replyToProfileId = m['profile_id'] as String?;
                  final op = m['profiles'];
                  final opMap = op is Map<String, dynamic>
                      ? op
                      : (op is Map ? Map<String, dynamic>.from(op) : null);
                  final on = (opMap?['nickname'] as String?)?.trim();
                  final ou = (opMap?['username'] as String?)?.trim();
                  final of = (opMap?['full_name'] as String?)?.trim();
                  final or2 = (on != null && on.isNotEmpty)
                      ? on
                      : (ou != null && ou.isNotEmpty)
                          ? ou
                          : (of != null && of.isNotEmpty ? of : null);
                  replyToSenderName =
                      FluxColors.sanitizeDisplayName(or2) ?? 'Kullanıcı';
                  break;
                }
              }
            }

            // Animasyon: son 5 sn
            bool anim = false;
            final raw = c['created_at']?.toString();
            if (raw != null) {
              final dt = DateTime.tryParse(raw)?.toUtc();
              if (dt != null) {
                final diff = DateTime.now().toUtc().difference(dt);
                if (diff.inSeconds < 5 && diff.inSeconds > -60) {
                  anim = true;
                }
              }
            }

            final isOptimisticLocal = commentId != null && commentId.startsWith('local_');
            if (isMe && !isOptimisticLocal) {
              anim = false;
            }

            return _SlideFade(
              key: commentId != null ? ValueKey(commentId) : null,
              animate: anim,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showDate && dateLabel.isNotEmpty)
                    _DateChip(label: dateLabel),
                  _SwipeToReply(
                    isMe: isMe,
                    onReply: commentId != null
                        ? () => setState(() {
                              _replyRef = _CommentRef(
                                id: commentId,
                                content: content,
                                replyToProfileId: userId,
                                replyToDisplayName: displayName,
                              );
                            })
                        : () {},
                    child: _CommentBubble(
                      isMe: isMe,
                      text: content,
                      isImage: isImage,
                      senderLabel: displayName,
                      avatarUrl:
                          avatarUrl?.isNotEmpty == true ? avatarUrl : null,
                      userId: isMe ? null : userId,
                      isFirstInSeq: isFirstInSeq,
                      isLastInSeq: isLastInSeq,
                      createdAt: c['created_at'] as String?,
                      bottomMargin: bottomMargin,
                      replyPreviewText: replyPreview,
                      replyToSenderName: replyToSenderName,
                      replyToProfileId: replyToProfileId,
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Premium background (community_chat ile aynı)
// ─────────────────────────────────────────────────────────────────────────────

class _PremiumBackground extends StatelessWidget {
  final Widget child;
  const _PremiumBackground({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: FluxColors.chatBackground,
        image: DecorationImage(
          image: AssetImage('assets/images/lacivert_arkaplan.jpeg'),
          fit: BoxFit.cover,
          opacity: 0.15,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    const Color(0xFF2C5A78).withValues(alpha: 0.16),
                    const Color(0xFF17354B).withValues(alpha: 0.10),
                    const Color(0xFF11283A).withValues(alpha: 0.10),
                    const Color(0xFF0C1E31).withValues(alpha: 0.14),
                  ],
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.05, -0.10),
                  radius: 1.10,
                  colors: [
                    FluxColors.neonCyan.withValues(alpha: 0.04),
                    FluxColors.chatAccent.withValues(alpha: 0.028),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.48, 1.0],
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Comment bubble (community_chat._ChatBubble ile birebir aynı)
// ─────────────────────────────────────────────────────────────────────────────

class _CommentBubble extends StatelessWidget {
  final bool isMe;
  final String text;
  final bool isImage;
  final String senderLabel;
  final String? avatarUrl;
  final String? userId;
  final bool isFirstInSeq;
  final bool isLastInSeq;
  final String? createdAt;
  final double? bottomMargin;
  final String? replyPreviewText;
  final String? replyToSenderName;
  final String? replyToProfileId;

  const _CommentBubble({
    required this.isMe,
    required this.text,
    this.isImage = false,
    this.senderLabel = '',
    this.avatarUrl,
    this.userId,
    this.isFirstInSeq = true,
    this.isLastInSeq = true,
    this.createdAt,
    this.bottomMargin,
    this.replyPreviewText,
    this.replyToSenderName,
    this.replyToProfileId,
  });

  @override
  Widget build(BuildContext context) {
    final timeStr = _formatTime(createdAt);
    const radius = 24.0;

    final accentColor = userId != null && userId!.isNotEmpty
        ? FluxColors.accentForUserId(userId!)
        : FluxColors.accentForUsername(senderLabel);

    Widget contentWidget;
    if (isImage && text.trim().isNotEmpty) {
      contentWidget = _ImageSticker(url: text, timeStr: timeStr);
    } else {
      final bubbleContent = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (replyPreviewText != null && replyPreviewText!.trim().isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: isMe
                    ? Colors.black.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
                border: Border(
                  left: BorderSide(
                    color: (replyToProfileId != null &&
                            replyToProfileId!.isNotEmpty)
                        ? FluxColors.accentForUserId(replyToProfileId!)
                        : Colors.white54,
                    width: 4,
                  ),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (replyToSenderName != null &&
                      replyToSenderName!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(
                        replyToSenderName!,
                        style: TextStyle(
                          color: (replyToProfileId != null &&
                                  replyToProfileId!.isNotEmpty)
                              ? FluxColors.accentForUserId(replyToProfileId!)
                              : Colors.white70,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  Text(
                    replyPreviewText!.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.end,
            runSpacing: 4,
            children: [
              Text(
                text,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  height: 1.35,
                ),
              ),
              if (timeStr.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(
                    timeStr,
                    style: TextStyle(
                      fontSize: 9,
                      color: isMe
                          ? Colors.white.withValues(alpha: 0.7)
                          : Colors.white54,
                    ),
                  ),
                ),
            ],
          ),
        ],
      );

      contentWidget = Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isMe ? FluxColors.chatMyBubble : FluxColors.chatOtherBubble,
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: bubbleContent,
      );
    }

    // İsim etiketi
    final label = isFirstInSeq && senderLabel.isNotEmpty
        ? Padding(
            padding: const EdgeInsets.only(bottom: 2, left: 4, right: 4),
            child: Text(
              senderLabel,
              style: TextStyle(
                color: accentColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          )
        : const SizedBox.shrink();

    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [label, contentWidget],
    );

    // Avatar: sadece son mesajda görünür
    final avatarWidget = isLastInSeq
        ? (avatarUrl != null && avatarUrl!.isNotEmpty
            ? CircleAvatar(
                radius: 14,
                backgroundColor: FluxColors.surfaceElevated,
                backgroundImage: CachedNetworkImageProvider(avatarUrl!),
              )
            : FluxDefaultAvatar(radius: 14, accentColor: accentColor))
        : const SizedBox(width: 28, height: 28);

    final avatar = GestureDetector(
      onTap: () {
        if (userId != null && (userId!.startsWith('mock') || userId!.startsWith('local'))) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Bu kullanıcının profili gizlidir.')),
          );
          return;
        }
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ProfilePage(targetUserId: userId),
          ),
        );
      },
      child: avatarWidget,
    );

    final margin = bottomMargin ?? (isLastInSeq ? 20.0 : 2.0);

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.only(bottom: margin),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.88),
        child: isMe
            ? Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Flexible(child: column),
                  const SizedBox(width: 4),
                  avatar,
                ],
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  avatar,
                  const SizedBox(width: 4),
                  Flexible(child: column),
                ],
              ),
      ),
    );
  }

  String _formatTime(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    try {
      final dt = DateTime.parse(iso).toLocal();
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return '';
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Image sticker (community_chat._CommunityImageSticker ile aynı)
// ─────────────────────────────────────────────────────────────────────────────

class _ImageSticker extends StatelessWidget {
  final String url;
  final String timeStr;
  const _ImageSticker({required this.url, required this.timeStr});

  static const double _radius = 18;

  @override
  Widget build(BuildContext context) {
    final maxW = MediaQuery.sizeOf(context).width * 0.7;
    return GestureDetector(
      onTap: () => showDialog<void>(
        context: context,
        barrierColor: Colors.black87,
        builder: (ctx) => GestureDetector(
          onTap: () => Navigator.of(ctx).pop(),
          child: Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.all(16),
            child: InteractiveViewer(
              minScale: 0.5,
              maxScale: 4,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(_radius),
                child: CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.contain,
                  placeholder: (_, __) => const SizedBox(
                    height: 200,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  errorWidget: (_, __, ___) => const SizedBox(
                    height: 120,
                    child: Center(
                        child: Icon(Icons.broken_image_outlined,
                            color: Colors.white54, size: 48)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_radius),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxW, maxHeight: 280),
          child: Stack(
            alignment: Alignment.bottomRight,
            children: [
              CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                width: maxW,
                height: 280,
                placeholder: (_, __) => Container(
                  height: 180,
                  color: Colors.transparent,
                  alignment: Alignment.center,
                  child:
                      CircularProgressIndicator(color: FluxColors.chatAccent),
                ),
                errorWidget: (_, __, ___) => Container(
                  height: 120,
                  color: Colors.white.withValues(alpha: 0.08),
                  alignment: Alignment.center,
                  child: const Icon(Icons.broken_image_outlined,
                      color: Colors.white54, size: 40),
                ),
              ),
              if (timeStr.isNotEmpty)
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(timeStr,
                        style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white,
                            fontWeight: FontWeight.w500)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Slide + Fade animasyonu
// ─────────────────────────────────────────────────────────────────────────────

class _SlideFade extends StatefulWidget {
  final Widget child;
  final bool animate;

  const _SlideFade({super.key, required this.child, this.animate = true});

  @override
  State<_SlideFade> createState() => _SlideFadeState();
}

class _SlideFadeState extends State<_SlideFade>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;
  late final Animation<Offset> _offset;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _opacity = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutQuart));
    _offset = Tween<Offset>(begin: const Offset(0, 0.5), end: Offset.zero)
        .animate(CurvedAnimation(
            parent: _ctrl,
            curve: const Interval(0, 0.8, curve: Curves.easeOutCubic)));
    widget.animate ? _ctrl.forward() : (_ctrl.value = 1.0);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _opacity,
        child: SlideTransition(position: _offset, child: widget.child),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Swipe to reply
// ─────────────────────────────────────────────────────────────────────────────

class _SwipeToReply extends StatefulWidget {
  final bool isMe;
  final VoidCallback onReply;
  final Widget child;

  const _SwipeToReply({
    required this.isMe,
    required this.onReply,
    required this.child,
  });

  @override
  State<_SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<_SwipeToReply>
    with SingleTickerProviderStateMixin {
  static const double _max = 80;
  static const double _threshold = 44;
  double _dx = 0;
  double _snapFrom = 0;
  late final AnimationController _snapCtrl;

  @override
  void initState() {
    super.initState();
    _snapCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 220));
    _snapCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _snapCtrl.dispose();
    super.dispose();
  }

  void _onUpdate(DragUpdateDetails d) {
    setState(() {
      if (widget.isMe) {
        _dx = (_dx + d.delta.dx).clamp(-_max, 0.0);
      } else {
        _dx = (_dx + d.delta.dx).clamp(0.0, _max);
      }
    });
  }

  void _onEnd(DragEndDetails _) {
    final triggered = widget.isMe ? _dx <= -_threshold : _dx >= _threshold;
    if (triggered) {
      HapticFeedback.lightImpact();
      widget.onReply();
    }
    _snapFrom = _dx;
    setState(() => _dx = 0);
    _snapCtrl.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final isSnapping = _snapCtrl.isAnimating;
    final offset = isSnapping ? _snapFrom * (1 - _snapCtrl.value) : _dx;
    final showHint =
        (widget.isMe && offset < -8) || (!widget.isMe && offset > 8);

    return GestureDetector(
      onHorizontalDragStart: (_) {
        _snapCtrl.stop();
        _snapCtrl.reset();
      },
      onHorizontalDragUpdate: _onUpdate,
      onHorizontalDragEnd: _onEnd,
      child: ClipRect(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (showHint)
              Positioned(
                left: widget.isMe ? null : 12,
                right: widget.isMe ? 12 : null,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Icon(
                    Icons.reply_rounded,
                    size: 22,
                    color: FluxColors.chatAccent.withValues(
                        alpha: (offset.abs() / _threshold).clamp(0.2, 1.0)),
                  ),
                ),
              ),
            Transform.translate(
              offset: Offset(offset, 0),
              child: widget.child,
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Date separator chip
// ─────────────────────────────────────────────────────────────────────────────

class _DateChip extends StatelessWidget {
  final String label;
  const _DateChip({required this.label});

  @override
  Widget build(BuildContext context) {
    if (label.isEmpty) return const SizedBox.shrink();
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 16),
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(label,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w500)),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Reply preview card
// ─────────────────────────────────────────────────────────────────────────────

class _ReplyPreviewCard extends StatelessWidget {
  final String replyToName;
  final Color replyToAccentColor;
  final String content;
  final VoidCallback onClose;

  const _ReplyPreviewCard({
    super.key,
    required this.replyToName,
    required this.replyToAccentColor,
    required this.content,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: FluxColors.surface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 36,
            decoration: BoxDecoration(
              color: replyToAccentColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Yanıt: $replyToName',
                  style: TextStyle(
                      color: replyToAccentColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 2),
                Text(
                  content,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      TextStyle(color: FluxColors.textSecondary, fontSize: 13),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded,
                size: 18, color: FluxColors.textSecondary),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Image draft preview
// ─────────────────────────────────────────────────────────────────────────────

class _ImageDraftPreview extends StatelessWidget {
  final Uint8List imageBytes;
  final VoidCallback onRemove;

  const _ImageDraftPreview({required this.imageBytes, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 8,
              offset: const Offset(0, 2)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            Image.memory(imageBytes,
                height: 120, width: double.infinity, fit: BoxFit.cover),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onRemove,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  margin: const EdgeInsets.all(6),
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                      color: Colors.black54, shape: BoxShape.circle),
                  child: const Icon(Icons.close, color: Colors.white, size: 18),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Utility functions
// ─────────────────────────────────────────────────────────────────────────────

String _formatDateSep(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  try {
    final dt = DateTime.parse(iso).toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(msgDay).inDays;
    if (diff == 0) return 'Bugün';
    if (diff == 1) return 'Dün';
    const months = [
      'Ocak',
      'Şubat',
      'Mart',
      'Nisan',
      'Mayıs',
      'Haziran',
      'Temmuz',
      'Ağustos',
      'Eylül',
      'Ekim',
      'Kasım',
      'Aralık'
    ];
    return '${dt.day} ${months[dt.month - 1]}';
  } catch (_) {
    return '';
  }
}

String _dateKey(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  try {
    final dt = DateTime.parse(iso).toLocal();
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  } catch (_) {
    return '';
  }
}
