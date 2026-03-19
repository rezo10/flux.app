import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:supabase/supabase.dart';

import '../../supabase_client.dart';
import '../../theme.dart';
import '../../widgets/chat_input_bar.dart';
import '../../widgets/flux_background.dart';
import '../../widgets/flux_default_avatar.dart';
import '../../widgets/typing_indicator.dart';
import '../../widgets/spinning_flux_logo.dart';
import '../../services/presence_service.dart';
import '../../services/sound_service.dart';
import '../../services/haptic_service.dart';
import '../../services/message_service.dart';
import '../profile/profile_page.dart';
import '../../services/user_service.dart';
import '../../services/content_filter_service.dart';
import '../../widgets/ugc_report_dialog.dart';

/// 1-on-1 Direct Message chat. AppBar shows other user's name and avatar.
/// Messages stored in shared messages table, filtered by room_id.
class DirectChatPage extends StatefulWidget {
  final String roomId;
  final String otherUserId;
  /// Listede/profilde görünen hazır ad; profil yüklenene kadar kullanılır.
  final String? initialOtherDisplayName;

  const DirectChatPage({
    super.key,
    required this.roomId,
    required this.otherUserId,
    this.initialOtherDisplayName,
  });

  @override
  State<DirectChatPage> createState() => _DirectChatPageState();
}

/// Per-message grouped reaction: emoji, count, whether current user reacted.
class ReactionGroup {
  final String emoji;
  final int count;
  final bool myReact;

  ReactionGroup({required this.emoji, required this.count, required this.myReact});
}

class _DirectChatPageState extends State<DirectChatPage> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  late Stream<List<Map<String, dynamic>>> _messagesStream;
  StreamController<List<Map<String, dynamic>>>? _streamController;
  RealtimeChannel? _realtimeChannel;
  RealtimeChannel? _reactionsChannel;
  RealtimeChannel? _presenceChannel;

  Map<String, dynamic>? _otherUserProfile;
  Map<String, dynamic>? _myProfile; // Mevcut kullanıcı profil cache
  bool _profileLoading = true;
  Message? _replyMessage;
  Map<String, List<ReactionGroup>> _reactionsByMessageId = {};
  List<String> _lastMessageIds = [];
  final List<Map<String, dynamic>> _optimisticMessages = [];
  DateTime? _lastReadAt;
  bool _hasScrolledToUnread = false;
  bool _sendingImage = false;
  Uint8List? _selectedImageBytes;
  String? _selectedMimeType;
  bool _isTyping = false;
  bool _isOnline = false;
  Timer? _typingTimer;
  DateTime? _lastTypingSentAt;
  VoidCallback? _globalPresenceListener;
  bool _isSearching = false;
  String _searchQuery = '';
  List<int> _matchIndices = [];
  int _currentMatchIndex = 0;
  List<Map<String, dynamic>> _latestMessages = [];
  bool _showScrollToBottom = false;
  int _unreadCount = 0;
  late final DateTime _chatOpenedAt;

  @override
  void initState() {
    super.initState();
    _chatOpenedAt = DateTime.now().toUtc();
    _loadLastReadAt();
    _loadOtherUserProfile();
    _loadMyProfile(); // Kendi profilimizi cache'le
    UserService.instance.blockedUserIds.addListener(_onBlockedUsersChanged);
    _streamController = StreamController<List<Map<String, dynamic>>>.broadcast();
    _setupMessagesStream();
    _setupReactionsRealtime();
    _setupPresenceAndTyping();
    _setupGlobalOnlineIndicator();
    _scrollController.addListener(_onScrollForMarkAsRead);
  }

  void _setupGlobalOnlineIndicator() {
    void apply() {
      final isOnline =
          PresenceService.instance.onlineUserIds.value.contains(widget.otherUserId);
      if (mounted) setState(() => _isOnline = isOnline);
    }

    PresenceService.instance.init().catchError((_) {});
    _globalPresenceListener = apply;
    PresenceService.instance.onlineUserIds.addListener(apply);
    apply();
  }

  void _onScrollForMarkAsRead() {
    if (!_scrollController.hasClients) return;
    
    final shouldShow = _scrollController.offset > 200;
    if (shouldShow != _showScrollToBottom) {
      if (mounted) setState(() => _showScrollToBottom = shouldShow);
    }
    
    if (_scrollController.offset <= 20) _markAsRead();
  }

  void _onBlockedUsersChanged() {
    if (!mounted) return;
    final blocked = UserService.instance.blockedUserIds.value;
    if (blocked.contains(widget.otherUserId)) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _loadLastReadAt() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    try {
      final res = await supabase
          .from('room_participants')
          .select('last_read_at')
          .eq('room_id', widget.roomId)
          .eq('profile_id', user.id)
          .maybeSingle();
      if (res == null || !mounted) return;
      final raw = (res as Map<String, dynamic>)['last_read_at'];
      if (raw is String && raw.isNotEmpty) {
        final at = DateTime.tryParse(raw);
        if (mounted) setState(() => _lastReadAt = at);
      }
    } catch (_) {}
  }

  Future<void> _markAsRead() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    try {
      await supabase.from('room_participants').upsert(
        {
          'room_id': widget.roomId,
          'profile_id': user.id,
          'last_read_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'room_id, profile_id',
      );
    } catch (e) {
      // ignore: avoid_print
      debugPrint('Error marking as read: $e');
    }
  }

  Future<void> _loadMyProfile() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    try {
      final res = await supabase
          .from('profiles')
          .select('nickname, username, full_name, avatar_url')
          .eq('id', user.id)
          .maybeSingle();
      if (res != null && mounted) {
        setState(() => _myProfile = Map<String, dynamic>.from(res as Map));
      }
    } catch (_) {}
  }

  Future<void> _loadOtherUserProfile() async {
    try {
      final res = await supabase
          .from('profiles')
          .select('nickname, username, full_name, avatar_url')
          .eq('id', widget.otherUserId)
          .maybeSingle();
      if (mounted) {
        setState(() {
          _otherUserProfile = res != null ? Map<String, dynamic>.from(res as Map) : null;
          _profileLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _profileLoading = false);
    }
  }

  void _setupMessagesStream() {
    Future<void> refetch() async {
      try {
        final res = await supabase
            .from('messages')
            .select('id, content, created_at, profile_id, room_id, reply_to_message_id, message_type, profiles!messages_profile_id_fkey(id, nickname, username, full_name, avatar_url)')
            .eq('room_id', widget.roomId)
            .order('created_at', ascending: false);
        if (_streamController != null && !_streamController!.isClosed) {
          final blocked = UserService.instance.blockedUserIds.value;
          final list = List<Map<String, dynamic>>.from(res as List)
              .where((m) => !blocked.contains(m['profile_id']))
              .toList();
          _streamController!.add(list);
        }
      } catch (e) {
        if (_streamController != null && !_streamController!.isClosed) {
          _streamController!.addError(e);
        }
      }
    }

    refetch();
    _realtimeChannel = supabase.channel('messages:dm:${widget.roomId}').onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'messages',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'room_id',
        value: widget.roomId,
      ),
      callback: (payload) {
        if (payload.eventType == PostgresChangeEvent.insert) {
          final profileId = payload.newRecord['profile_id'] as String?;
          final currentUserId = supabase.auth.currentUser?.id;
          if (profileId != null && profileId != currentUserId) {
            _playMessageSound();
          }
        }
        refetch();
      },
    );
    _realtimeChannel!.subscribe();
    _messagesStream = _streamController!.stream;
  }

  Future<void> _playMessageSound() async {
    if (kIsWeb) return;
    try {
      await SoundService.instance.playMessageSound();
    } catch (_) {}
  }

  void _setupReactionsRealtime() {
    _reactionsChannel = supabase.channel('message_reactions').onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'message_reactions',
      callback: (_) {
        if (_lastMessageIds.isEmpty) return;
        _loadReactionsForMessageIds(_lastMessageIds);
      },
    );
    _reactionsChannel!.subscribe();
  }

  Future<void> _loadReactionsForMessageIds(List<String> messageIds) async {
    if (messageIds.isEmpty) return;
    // Yerel/mock ID'leri filtrele (local_xxx veya mock-xxx) — bunlar DB'de yok
    final realIds = messageIds
        .where((id) => !id.startsWith('local_') && !id.startsWith('mock-'))
        .toList();
    if (realIds.isEmpty) return;
    final user = supabase.auth.currentUser?.id;
    try {
      final res = await supabase
          .from('message_reactions')
          .select('message_id, profile_id, emoji')
          .inFilter('message_id', realIds);
      final list = List<Map<String, dynamic>>.from(res as List);
      // key = "messageId|emoji" -> [profile_ids]
      final byKey = <String, List<String>>{};
      for (final row in list) {
        final mid = row['message_id'] as String?;
        final pid = row['profile_id'] as String? ?? '';
        final emoji = row['emoji'] as String? ?? '';
        if (mid == null || emoji.isEmpty) continue;
        final key = '$mid|$emoji';
        byKey[key] ??= [];
        byKey[key]!.add(pid);
      }
      final map = <String, List<ReactionGroup>>{};
      for (final entry in byKey.entries) {
        final parts = entry.key.split('|');
        if (parts.length < 2) continue;
        final mid = parts[0];
        final emoji = parts.sublist(1).join('|');
        map[mid] ??= [];
        map[mid]!.add(ReactionGroup(
          emoji: emoji,
          count: entry.value.length,
          myReact: user != null && entry.value.contains(user),
        ));
      }
      for (final mid in map.keys) {
        map[mid]!.sort((a, b) => a.emoji.compareTo(b.emoji));
      }
      // Mevcut optimistic state'i baz al, sadece benim bırakmadığım emojiler için
      // sunucu sayacıyla birleştir. Böylece kendi reaksiyonum hiç kaybolmaz.
      final merged = <String, List<ReactionGroup>>{};
      final allMessageIds = {
        ..._reactionsByMessageId.keys,
        ...map.keys,
      };
      for (final mid in allMessageIds) {
        final localList = List<ReactionGroup>.from(
          _reactionsByMessageId[mid] ?? const [],
        );
        final serverList = map[mid] ?? const <ReactionGroup>[];
        final result = <ReactionGroup>[];

        // Önce tüm local reaksiyonları taşı.
        for (final local in localList) {
          // Eğer ben bıraktıysam, sunucu ne derse desin aynen koru.
          if (local.myReact) {
            result.add(local);
            continue;
          }

          // Benim bırakmadığım emojiler için sunucu ile birleştir.
          final serverIdx =
              serverList.indexWhere((r) => r.emoji == local.emoji);
          if (serverIdx == -1) {
            result.add(local);
          } else {
            final server = serverList[serverIdx];
            result.add(ReactionGroup(
              emoji: server.emoji,
              count: server.count,
              myReact: server.myReact,
            ));
          }
        }

        // Local'de olmayan ama sunucudan gelen emojileri de ekle.
        for (final server in serverList) {
          final anyEmoji =
              result.any((r) => r.emoji == server.emoji);
          if (!anyEmoji) {
            result.add(server);
          }
        }

        if (result.isNotEmpty) {
          result.sort((a, b) => a.emoji.compareTo(b.emoji));
          merged[mid] = result;
        }
      }

      if (mounted) setState(() => _reactionsByMessageId = merged);
    } catch (_) {
      // Sessizce yut
    }
  }

  void _applyOptimisticReaction(String messageId, String emoji) {
    final user = supabase.auth.currentUser?.id;
    if (user == null) return;
    final list = List<ReactionGroup>.from(_reactionsByMessageId[messageId] ?? []);
    final idx = list.indexWhere((r) => r.emoji == emoji);
    if (idx >= 0) {
      final r = list[idx];
      if (r.myReact) {
        if (r.count <= 1) {
          list.removeAt(idx);
        } else {
          list[idx] = ReactionGroup(emoji: r.emoji, count: r.count - 1, myReact: false);
        }
      } else {
        list[idx] = ReactionGroup(emoji: r.emoji, count: r.count + 1, myReact: true);
      }
    } else {
      list.add(ReactionGroup(emoji: emoji, count: 1, myReact: true));
      list.sort((a, b) => a.emoji.compareTo(b.emoji));
    }
    final newMap = Map<String, List<ReactionGroup>>.from(_reactionsByMessageId);
    newMap[messageId] = list;
    if (mounted) setState(() => _reactionsByMessageId = newMap);
  }

  Future<void> _toggleReaction(String messageId, String emoji) async {
    final user = supabase.auth.currentUser?.id;
    if (user == null) return;
    HapticService.instance.lightImpact();
    // Local/mock mesajlarda tepki vermek istemiyoruz; bu mesajlar henüz DB'de yok.
    if (messageId.startsWith('local_') || messageId.startsWith('mock-')) return;

    // Optimistic: UI'ı hemen güncelle (gelip-gitme hissini azaltmak için sunucu
    // cevabında tekrar oynamıyoruz).
    _applyOptimisticReaction(messageId, emoji);

    try {
      final existing = await supabase
          .from('message_reactions')
          .select('id')
          .eq('message_id', messageId)
          .eq('profile_id', user)
          .eq('emoji', emoji)
          .maybeSingle();
      if (existing != null) {
        await supabase.from('message_reactions').delete().eq('message_id', messageId).eq('profile_id', user).eq('emoji', emoji);
      } else {
        await supabase.from('message_reactions').insert({
          'message_id': messageId,
          'profile_id': user,
          'emoji': emoji,
        });
      }
    } catch (e) {
      // Hata durumunda optimistic güncellemeyi geri almıyoruz; sadece uyarı ver.
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tepki güncellenemedi: $e')),
      );

    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScrollForMarkAsRead);
    UserService.instance.blockedUserIds.removeListener(_onBlockedUsersChanged);
    final listener = _globalPresenceListener;
    if (listener != null) {
      PresenceService.instance.onlineUserIds.removeListener(listener);
    }
    _markAsRead();
    _reactionsChannel?.unsubscribe();
    if (_reactionsChannel != null) supabase.removeChannel(_reactionsChannel!);
    _realtimeChannel?.unsubscribe();
    if (_realtimeChannel != null) supabase.removeChannel(_realtimeChannel!);
    _presenceChannel?.unsubscribe();
    if (_presenceChannel != null) supabase.removeChannel(_presenceChannel!);
    _typingTimer?.cancel();
    _streamController?.close();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _runSearch(String query) {
    final q = query.trim().toLowerCase();
    setState(() {
      _searchQuery = q;
      _matchIndices = [];
      _currentMatchIndex = 0;
    });
    if (q.isEmpty || _latestMessages.isEmpty) return;

    final matches = <int>[];
    for (var i = 0; i < _latestMessages.length; i++) {
      final m = _latestMessages[i];
      final type = (m['message_type'] as String?) ?? 'text';
      if (type != 'text') continue;
      final content = (m['content'] as String? ?? '').toLowerCase();
      if (content.contains(q)) matches.add(i);
    }
    if (matches.isEmpty) return;

    setState(() {
      _matchIndices = matches;
      _currentMatchIndex = 0;
    });
    _scrollToIndex(matches[0]);
  }

  void _scrollToIndex(int index) {
    if (!_scrollController.hasClients) return;
    const estimatedItemHeight = 80.0;
    final targetOffset = (index * estimatedItemHeight)
        .clamp(0.0, _scrollController.position.maxScrollExtent);
    _scrollController.animateTo(
      targetOffset,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOutCubic,
    );
  }

  void _nextMatch() {
    if (_matchIndices.isEmpty) return;
    setState(() {
      _currentMatchIndex =
          (_currentMatchIndex + 1) % _matchIndices.length;
    });
    _scrollToIndex(_matchIndices[_currentMatchIndex]);
  }

  void _prevMatch() {
    if (_matchIndices.isEmpty) return;
    setState(() {
      _currentMatchIndex =
          (_currentMatchIndex - 1 + _matchIndices.length) % _matchIndices.length;
    });
    _scrollToIndex(_matchIndices[_currentMatchIndex]);
  }

  void _setupPresenceAndTyping() {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    final roomKey = 'dm:${widget.roomId}';
    _presenceChannel = supabase
        .channel('presence:$roomKey', opts: const RealtimeChannelConfig(self: true))
      ..onPresenceSync((_, [__]) {
        // Room-level presence is kept for typing broadcast reliability.
        // Online indicator is driven by global presence.
      })
      ..onBroadcast(
        event: 'typing',
        callback: (payload, [ref]) {
          final from = payload['from'] as String?;
          if (from == null || from == supabase.auth.currentUser?.id) return;
          if (!mounted) return;
          setState(() => _isTyping = true);
          _typingTimer?.cancel();
          _typingTimer = Timer(const Duration(seconds: 3), () {
            if (!mounted) return;
            setState(() => _isTyping = false);
          });
        },
      );

    _presenceChannel!.subscribe((status, [ref]) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        _presenceChannel!.track({'profile_id': user.id});
      }
    });
  }

  void _showAttachSheet() {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: Text(
          'Görsel ekle',
          style: TextStyle(
            fontSize: 13,
            color: CupertinoColors.inactiveGray,
          ),
        ),
        actions: <Widget>[
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              _pickImageForDraft(ImageSource.camera);
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(CupertinoIcons.camera, size: 24.0, color: CupertinoColors.systemBlue),
                const SizedBox(width: 10),
                Text(
                  'Kamera',
                  style: TextStyle(
                    fontSize: 20.0,
                    fontWeight: FontWeight.w400,
                    color: CupertinoColors.systemBlue,
                  ),
                ),
              ],
            ),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              _pickImageForDraft(ImageSource.gallery);
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(CupertinoIcons.photo, size: 24.0, color: CupertinoColors.systemBlue),
                const SizedBox(width: 10),
                Text(
                  'Galeri',
                  style: TextStyle(
                    fontSize: 20.0,
                    fontWeight: FontWeight.w400,
                    color: CupertinoColors.systemBlue,
                  ),
                ),
              ],
            ),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              setState(() => _isSearching = true);
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(CupertinoIcons.search, size: 24.0, color: CupertinoColors.systemBlue),
                const SizedBox(width: 10),
                Text(
                  'Sohbette Ara',
                  style: TextStyle(
                    fontSize: 20.0,
                    fontWeight: FontWeight.w400,
                    color: CupertinoColors.systemBlue,
                  ),
                ),
              ],
            ),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(ctx),
          child: Text(
            'Vazgeç',
            style: TextStyle(
              fontSize: 20.0,
              fontWeight: FontWeight.w500,
              color: CupertinoColors.systemBlue,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickImageForDraft(ImageSource source) async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Görsel göndermek için giriş yapmalısın.')),
      );
      return;
    }
    final picker = ImagePicker();
    final xFile = await picker.pickImage(source: source, imageQuality: 85, maxWidth: 1600);
    if (xFile == null || !mounted) return;
    try {
      final bytes = await xFile.readAsBytes();
      if (bytes.isEmpty || !mounted) return;
      HapticService.instance.selectionClick(); // Görsel seçildi
      setState(() {
        _selectedImageBytes = bytes;
        _selectedMimeType = xFile.mimeType ?? 'image/jpeg';
      });
    } catch (e) {
      debugPrint('HATA: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Görsel okunamadı: $e')),
        );
      }
    }
  }

  Future<void> _uploadAndSendImageDraft() async {
    final bytes = _selectedImageBytes;
    if (bytes == null || bytes.isEmpty) return;
    final user = supabase.auth.currentUser;
    if (user == null) return;
    setState(() => _sendingImage = true);
    try {
      final fileName = '${DateTime.now().millisecondsSinceEpoch}.jpg';
      final filePath = 'chat_images/${widget.roomId}/$fileName';
      await supabase.storage.from('chat_uploads').uploadBinary(
        filePath,
        bytes,
        fileOptions: FileOptions(
          contentType: _selectedMimeType ?? 'image/jpeg',
          upsert: true,
        ),
      );
      final url = supabase.storage.from('chat_uploads').getPublicUrl(filePath);
      await MessageService().sendDM(
        roomId: widget.roomId,
        profileId: user.id,
        content: url,
        messageType: 'image',
        replyToMessageId: _replyMessage?.id,
      );
      setState(() {
        _selectedImageBytes = null;
        _selectedMimeType = null;
        _replyMessage = null;
      });
      _markAsRead();
      if (_scrollController.hasClients) {
        Future.delayed(const Duration(milliseconds: 100), () {
          if (_scrollController.hasClients) {
            _scrollController.animateTo(0.0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
          }
        });
      }
    } catch (e) {
      debugPrint('HATA: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Görsel yüklenemedi: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sendingImage = false);
    }
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    final hasImage = _selectedImageBytes != null && _selectedImageBytes!.isNotEmpty;
    if (text.isEmpty && !hasImage) return;

    final user = supabase.auth.currentUser;
    if (user == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Mesaj göndermek için giriş yapmalısın.')),
      );
      return;
    }

    try {
      if (hasImage) {
        await _uploadAndSendImageDraft();
      }
      if (text.isNotEmpty) {
        final replyId = _replyMessage?.id;
        final optimisticId = 'local_${DateTime.now().millisecondsSinceEpoch}';
        final fakeMsg = {
          'id': optimisticId,
          'content': text,
          'profile_id': user.id,
          'created_at': DateTime.now().toUtc().toIso8601String(),
          'message_type': 'text',
          if (replyId != null) 'reply_to_message_id': replyId,
          // Profil bilgisini ekle — avatar anında görünsün
          'profiles': _myProfile ?? {
            'nickname': null,
            'username': null,
            'full_name': null,
            'avatar_url': null,
          },
        };
        
        setState(() {
          _optimisticMessages.insert(0, fakeMsg);
          _replyMessage = null;
        });
        _controller.clear();
        HapticService.instance.selectionClick(); // Mesaj gönderildi
        _markAsRead();
        
        if (_scrollController.hasClients) {
          Future.delayed(const Duration(milliseconds: 50), () {
            if (_scrollController.hasClients) {
              _scrollController.animateTo(
                0.0,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
              );
            }
          });
        }

        await MessageService().sendDM(
          roomId: widget.roomId,
          profileId: user.id,
          content: text,
          messageType: 'text',
          replyToMessageId: replyId,
        );
      }
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString();
      String message = 'Mesaj gönderilemedi: $e';
      if (raw.contains('SocketException') ||
          raw.contains('Network') ||
          raw.contains('Failed host lookup') ||
          raw.contains('Connection refused')) {
        message = 'İnternet bağlantısı yok. Lütfen kontrol edin.';
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  void _onInputChanged(String value) {
    final user = supabase.auth.currentUser;
    if (user == null || _presenceChannel == null) return;
    final now = DateTime.now();
    if (_lastTypingSentAt != null &&
        now.difference(_lastTypingSentAt!).inMilliseconds < 800) {
      return;
    }
    _lastTypingSentAt = now;
    _presenceChannel!.sendBroadcastMessage(
      event: 'typing',
      payload: {'from': user.id},
    );
  }

  // Emoji sıralaması: en solda her zaman 👍, kalp tamamen kaldırıldı.
  static const List<String> _reactionEmojis = [
    '\u{1F44D}', // 👍
    '\u{1F602}', // 😂
    '\u{1F44E}', // 👎
    '\u{1F525}', // 🔥
    '\u{1F389}', // 🎉
  ];

  /// Yanıtlanan mesaja tıklanınca o mesajın olduğu yere kaydır.
  void _scrollToMessageId(String messageId, List<Map<String, dynamic>> messages) {
    final index = messages.indexWhere((m) => (m['id'] as String?) == messageId);
    if (index < 0 || !_scrollController.hasClients) return;
    const estimatedItemHeight = 72.0;
    final targetOffset = (index * estimatedItemHeight).clamp(0.0, _scrollController.position.maxScrollExtent);
    _scrollController.animateTo(
      targetOffset,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOutCubic,
    );
  }

  Future<void> _reportMessage(
      String messageId, String content, String reportedUserId) async {
    showDialog(
      context: context,
      builder: (ctx) => UgcReportDialog(
        messageId: messageId,
        reportedUserId: reportedUserId,
        contentPreview: content,
      ),
    );
  }

  Future<void> _blockUser(String userId, String messageId, String content) async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    try {
      await UserService.instance.blockUser(user.id, userId);
      // Ayrıca şikayet et (App Store gereksinimi: "Blocking should also notify the developer")
      await supabase.from('reports').insert({
        'reporter_id': user.id,
        'reported_user_id': userId,
        'message_id': messageId,
        'content_preview': content.length > 100 ? content.substring(0, 100) : content,
        'description': 'Kullanıcı engellendi (Otomatik Rapor)',
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kullanıcı engellendi ve bildirildi.')),
        );
        Navigator.pop(context); // Sohbetten çıkar
      }
    } catch (e) {
      debugPrint('Block error: $e');
    }
  }

  void _showBlockConfirmation(String userId, String messageId, String content) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: FluxColors.surface,
        title: const Text('Kullanıcıyı Engelle?'),
        content: const Text(
            'Bu kullanıcıyı engellemek istediğinize emin misiniz? Bu işlemden sonra birbirinize mesaj gönderemezsiniz.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _blockUser(userId, messageId, content);
            },
            child:
                const Text('Engelle', style: TextStyle(color: FluxColors.error)),
          ),
        ],
      ),
    );
  }

  Future<void> _showReactionsSheet(Message message) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: FluxColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final currentUser = supabase.auth.currentUser;
        final isNotMe = message.senderId != null &&
            currentUser != null &&
            message.senderId != currentUser.id;

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: _reactionEmojis
                    .map(
                      (e) => GestureDetector(
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _toggleReaction(message.id, e);
                        },
                        child: Text(
                          e,
                          style: const TextStyle(
                            fontSize: 28,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              if (isNotMe) ...[
                const SizedBox(height: 20),
                const Divider(color: Colors.white10),
                ListTile(
                  leading: const Icon(Icons.flag_outlined,
                      color: FluxColors.textSecondary),
                  title: const Text('Şikayet Et',
                      style: TextStyle(color: FluxColors.textPrimary)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _reportMessage(message.id, message.content, message.senderId!);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.block_outlined, color: FluxColors.error),
                  title: const Text('Kullanıcıyı Engelle',
                      style: TextStyle(color: FluxColors.error)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showBlockConfirmation(message.senderId!, message.id, message.content);
                  },
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  String get _otherUserName {
    if (_otherUserProfile == null) {
      final initial =
          FluxColors.sanitizeDisplayName(widget.initialOtherDisplayName?.trim());
      if (initial != null && initial.isNotEmpty) return initial;
      return 'Kullanıcı';
    }
    final nickname = (_otherUserProfile!['nickname'] as String?)?.trim();
    final username = (_otherUserProfile!['username'] as String?)?.trim();
    final fullName = (_otherUserProfile!['full_name'] as String?)?.trim();
    final raw = (nickname != null && nickname.isNotEmpty)
        ? nickname
        : (username != null && username.isNotEmpty)
            ? username
            : (fullName != null && fullName.isNotEmpty ? fullName : null);
    return FluxColors.sanitizeDisplayName(raw) ?? 'Kullanıcı';
  }

  String? get _otherUserAvatarUrl {
    final url = (_otherUserProfile?['avatar_url'] as String?)?.trim();
    return (url != null && url.isNotEmpty) ? url : null;
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = supabase.auth.currentUser?.id;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        flexibleSpace: ClipRect(
          child: ShaderMask(
            shaderCallback: (rect) {
              return const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black, Colors.transparent],
                stops: [0.3, 1.0],
              ).createShader(rect);
            },
            blendMode: BlendMode.dstIn,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18.0, sigmaY: 18.0),
              child: Container(
                color: Colors.black.withOpacity(0.12),
              ),
            ),
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        leading: FluxPillBackButton(
          isClose: _isSearching,
          onPressed: () {
            if (_isSearching) {
              HapticService.instance.lightImpact();
              setState(() {
                _isSearching = false;
                _searchQuery = '';
                _matchIndices = [];
                _currentMatchIndex = 0;
                _searchController.clear();
              });
            } else {
              Navigator.of(context).pop();
            }
          },
        ),
        title: _isSearching
            ? SizedBox(
                height: 36,
                child: TextField(
                  controller: _searchController,
                  autofocus: true,
                  style: const TextStyle(
                    color: FluxColors.textPrimary,
                    fontSize: 16,
                  ),
                  cursorColor: FluxColors.primaryAction,
                  decoration: InputDecoration(
                    hintText: 'Sohbette ara...',
                    hintStyle: TextStyle(
                      color: FluxColors.textSecondary.withOpacity(0.9),
                      fontSize: 14,
                    ),
                    filled: true,
                    fillColor: FluxColors.surface.withOpacity(0.95),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    isCollapsed: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  onChanged: _runSearch,
                ),
              )
            : Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.04),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.12),
                          width: 0.5,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_isOnline)
                                Padding(
                                  padding: const EdgeInsets.only(right: 7),
                                  child: Container(
                                    width: 7.5,
                                    height: 7.5,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF22C55E),
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFF22C55E)
                                              .withOpacity(0.4),
                                          blurRadius: 6,
                                          spreadRadius: 1,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              Text(
                                _otherUserName,
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white.withOpacity(0.95),
                                  letterSpacing: 0.2,
                                  shadows: [
                                    Shadow(
                                      color: Colors.black.withOpacity(0.5),
                                      blurRadius: 4,
                                      offset: const Offset(0, 1),
                                    ),
                                  ],
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                          if (_isTyping)
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: Text(
                                'yazıyor...',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.white.withOpacity(0.7),
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
        actions: [
          if (_isSearching)
            Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: Colors.grey.withOpacity(0.3),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white24,
                              width: 0.5,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(
                                  Icons.keyboard_arrow_up,
                                  size: 18,
                                ),
                                color: Colors.white,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                onPressed: _prevMatch,
                              ),
                              Text(
                                _matchIndices.isEmpty
                                    ? '0 / 0'
                                    : '${_currentMatchIndex + 1} / ${_matchIndices.length}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.keyboard_arrow_down,
                                  size: 18,
                                ),
                                color: Colors.white,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                onPressed: _nextMatch,
                              ),
                            ],
                          ),
                        ),
                      )
          else ...[
            if (!_profileLoading)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: GestureDetector(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ProfilePage(
                          targetUserId: widget.otherUserId,
                        ),
                      ),
                    );
                  },
                  child: Center(
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withOpacity(0.15),
                          width: 1,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: _otherUserAvatarUrl != null
                            ? CachedNetworkImage(
                                imageUrl: _otherUserAvatarUrl!,
                                fit: BoxFit.cover,
                                placeholder: (_, __) => Container(
                                  color: Colors.white.withOpacity(0.05),
                                ),
                                errorWidget: (_, __, ___) => Container(
                                  color: Colors.white.withOpacity(0.05),
                                  child: Icon(
                                    Icons.person_rounded,
                                    size: 20,
                                    color: Colors.white.withOpacity(0.5),
                                  ),
                                ),
                              )
                            : FluxDefaultAvatar(
                                radius: 18,
                                accentColor: FluxColors.accentForUserId(
                                  widget.otherUserId,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: FluxBackground(
          imageOpacity: 0.18,
          child: Stack(
            children: [
              Positioned.fill(
                child: StreamBuilder<List<Map<String, dynamic>>>(
                  stream: _messagesStream,
                  builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: SpinningFluxLogo(size: 48));
                      }
                      if (snapshot.hasError) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              'Mesajlar yüklenemedi.\n${snapshot.error}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: FluxColors.error),
                            ),
                          ),
                        );
                      }

                      final streamMessages = snapshot.data ?? [];
                      final completeMessages = <Map<String, dynamic>>[];
                      completeMessages.addAll(streamMessages);
                      
                      for (final optMsg in _optimisticMessages.reversed) {
                        final exists = streamMessages.take(30).any((m) =>
                            m['profile_id'] == optMsg['profile_id'] &&
                            m['content'] == optMsg['content'] &&
                            m['message_type'] == optMsg['message_type'] &&
                            (m['reply_to_message_id'] == optMsg['reply_to_message_id']));
                        if (!exists) {
                          completeMessages.insert(0, optMsg);
                        }
                      }
                      final messages = completeMessages;
                      _latestMessages = messages;

                      if (messages.isEmpty && _optimisticMessages.isEmpty) {
                        return Center(
                          child: Text(
                            'Henüz mesaj yok. İlk mesajı sen yaz!',
                            style: TextStyle(
                              color: FluxColors.textSecondary.withOpacity(0.9),
                              fontSize: 15,
                            ),
                          ),
                        );
                      }

                      final ids =
                          messages.map((m) => m['id'] as String?).whereType<String>().toList();
                      if (ids.isNotEmpty && (Set.of(ids) != Set.of(_lastMessageIds))) {
                        _lastMessageIds = ids;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) _loadReactionsForMessageIds(_lastMessageIds);
                        });
                      }

                      bool isUnread(int i) {
                        if (_searchQuery.isNotEmpty) return false;
                        if (_lastReadAt == null || i < 0 || i >= messages.length) return false;
                        final msg = messages[i];
                        if ((msg['profile_id'] as String?) == currentUserId) return false;
                        final createdAt = msg['created_at'] as String?;
                        if (createdAt == null || createdAt.isEmpty) return false;
                        final dt = DateTime.tryParse(createdAt)?.toUtc();
                        if (dt == null) return false;
                        // "Yeni mesaj" etiketi sadece sohbete girmeden ÖNCE biriken
                        // mesajlar için gösterilir; sohbet açıkken gelenler bu sayacı artırmaz.
                        if (dt.isAfter(_chatOpenedAt)) return false;
                        return dt.isAfter(_lastReadAt!);
                      }

                      int currentUnreadCount = 0;
                      int? firstUnreadIndex;
                      for (int i = 0; i < messages.length; i++) {
                        if (isUnread(i)) {
                          currentUnreadCount++;
                          firstUnreadIndex = i; // En yüksek index, yani en eski unread message
                        }
                      }
                      
                      if (firstUnreadIndex != null &&
                          currentUnreadCount > 0 &&
                          !_hasScrolledToUnread) {
                        final indexToScroll = firstUnreadIndex;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!mounted || !_scrollController.hasClients) return;
                          const estimatedItemHeight = 72.0;
                          final targetOffset =
                              (indexToScroll * estimatedItemHeight).clamp(
                            0.0,
                            _scrollController.position.maxScrollExtent,
                          );
                          _scrollController.animateTo(
                            targetOffset,
                            duration: const Duration(milliseconds: 400),
                            curve: Curves.easeOutCubic,
                          );
                          if (mounted) {
                            setState(() {
                              _hasScrolledToUnread = true;
                              _unreadCount = currentUnreadCount;
                            });
                          }
                        });
                      } else if (mounted && _unreadCount != currentUnreadCount) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) setState(() => _unreadCount = currentUnreadCount);
                        });
                      }

                      final listView = ListView.builder(
                        controller: _scrollController,
                        reverse: true,
                        physics: const BouncingScrollPhysics(),
                        padding: EdgeInsets.only(
                          left: 4.0, right: 4.0,
                          top: MediaQuery.of(context).padding.top + kToolbarHeight + 8.0,
                          bottom: MediaQuery.of(context).padding.bottom + 65.0,
                        ),
                        itemCount: messages.length + (_isTyping ? 1 : 0),
                        itemBuilder: (context, rawIndex) {
                          if (_isTyping && rawIndex == 0) {
                            final typingAvatarUrl = _otherUserAvatarUrl;
                            return Padding(
                              padding: const EdgeInsets.only(left: 12, right: 16, bottom: 8, top: 4),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  typingAvatarUrl != null && typingAvatarUrl.isNotEmpty
                                      ? CircleAvatar(
                                          radius: 16,
                                          backgroundColor: FluxColors.surfaceElevated,
                                          backgroundImage: CachedNetworkImageProvider(typingAvatarUrl),
                                        )
                                      : FluxDefaultAvatar(
                                          radius: 16,
                                          accentColor: FluxColors.accentForUserId(widget.otherUserId),
                                        ),
                                  const SizedBox(width: 4),
                                  const TypingIndicator(),
                                ],
                              ),
                            );
                          }
                          final index = _isTyping ? rawIndex - 1 : rawIndex;
                          final msg = messages[index];
                          final showUnreadDivider =
                              firstUnreadIndex != null &&
                              currentUnreadCount > 0 &&
                              index == firstUnreadIndex;
                          final isMe = msg['profile_id'] == currentUserId;
                          final content = msg['content'] as String? ?? '';
                          final messageType =
                              msg['message_type'] as String? ?? 'text';
                          final isImage = messageType == 'image';
                          final profileId = msg['profile_id'] as String? ?? '';
                          final nextMsg =
                              index + 1 < messages.length ? messages[index + 1] : null;
                          final nextUserId = nextMsg?['profile_id'] as String?;
                          final isFirstInSequence =
                              index == messages.length - 1 ||
                                  profileId != nextUserId;
                          final prevMsg =
                              index > 0 ? messages[index - 1] : null;
                          final sameUserBelow = prevMsg != null &&
                              profileId ==
                                  (prevMsg['profile_id'] as String?);
                          final bubbleBottomMargin =
                              sameUserBelow ? 2.0 : 20.0;
                          final isLastInSequence =
                              index == 0 ||
                                  profileId !=
                                      (prevMsg?['profile_id'] as String?);
                          final nextDateKey = nextMsg != null
                              ? _dmDateKey(nextMsg['created_at'] as String?)
                              : '';
                          final currDateKey =
                              _dmDateKey(msg['created_at'] as String?);
                          final showDateSeparator =
                              index == messages.length - 1 ||
                                  currDateKey != nextDateKey;
                          final dateLabel =
                              _dmFormatDateSeparator(msg['created_at'] as String?);
                          final profileRaw = msg['profiles'];
                          final profile = profileRaw is Map<String, dynamic>
                              ? profileRaw
                              : (profileRaw is Map
                                  ? Map<String, dynamic>.from(
                                      profileRaw as Map,
                                    )
                                  : null);
                          final nickname =
                              (profile?['nickname'] as String?)?.trim();
                          final username =
                              (profile?['username'] as String?)?.trim();
                          final fullName =
                              (profile?['full_name'] as String?)?.trim();
                          final rawDisplayName =
                              (nickname != null && nickname.isNotEmpty)
                                  ? nickname
                                  : (username != null && username.isNotEmpty)
                                      ? username
                                      : (fullName != null && fullName.isNotEmpty
                                          ? fullName
                                          : null);
                          final displayName =
                              FluxColors.sanitizeDisplayName(rawDisplayName);
                          // İsim etiketi sadece bugünün mesajlarında görünsün.
                          bool isTodayMessage = false;
                          final createdAtStr =
                              msg['created_at'] as String?;
                          if (createdAtStr != null &&
                              createdAtStr.isNotEmpty) {
                            final dt = DateTime.tryParse(createdAtStr)
                                ?.toLocal();
                            if (dt != null) {
                              final now = DateTime.now();
                              isTodayMessage = dt.year == now.year &&
                                  dt.month == now.month &&
                                  dt.day == now.day;
                            }
                          }
                          final senderLabel = isMe
                              ? 'Siz'
                              : (displayName ?? 'Kullanıcı');
                          final avatarUrl =
                              (profile?['avatar_url'] as String?)?.trim();
                          final replyToId =
                              msg['reply_to_message_id'] as String?;
                          String? replyPreview;
                          String? replyToSenderName;
                          String? replyToProfileIdForQuote;
                          if (replyToId != null && replyToId.isNotEmpty) {
                            try {
                              Map<String, dynamic>? original;
                              for (final m in messages) {
                                if (m['id'] == replyToId) {
                                  original = m;
                                  break;
                                }
                              }
                              if (original != null) {
                                final origType =
                                    original['message_type'] as String? ??
                                        'text';
                                replyPreview =
                                    origType == 'image'
                                        ? 'Fotoğraf'
                                        : (original['content']
                                                as String?)
                                            ?.trim();
                                replyPreview ??= '';
                                final origProfileId =
                                    original['profile_id'] as String? ?? '';
                                replyToProfileIdForQuote = origProfileId;
                                final origIsMe =
                                    origProfileId == currentUserId;
                                final origProfile = original['profiles'];
                                final origMap = origProfile
                                        is Map<String, dynamic>
                                    ? origProfile
                                    : (origProfile is Map
                                        ? Map<String, dynamic>.from(
                                            origProfile as Map,
                                          )
                                        : null);
                                final origNick =
                                    (origMap?['nickname'] as String?)?.trim();
                                final origUser =
                                    (origMap?['username'] as String?)?.trim();
                                final origFull =
                                    (origMap?['full_name'] as String?)?.trim();
                                final origRaw =
                                    (origNick != null && origNick.isNotEmpty)
                                        ? origNick
                                        : (origUser != null &&
                                                origUser.isNotEmpty)
                                            ? origUser
                                            : (origFull != null &&
                                                    origFull.isNotEmpty
                                                ? origFull
                                                : null);
                                replyToSenderName =
                                    origIsMe
                                        ? 'Siz'
                                        : (FluxColors.sanitizeDisplayName(
                                              origRaw,
                                            ) ??
                                            'Kullanıcı');
                              }
                            } catch (_) {
                              // ignore
                            }
                          }
                          final messageId = msg['id'] as String?;
                          final isCurrentMatch =
                              _matchIndices.isNotEmpty &&
                                  index == _matchIndices[_currentMatchIndex];

                          // Animasyon: Son 5 saniyedeki mesajlar
                          bool shouldAnimate = false;
                          if (createdAtStr != null) {
                             final dt = DateTime.tryParse(createdAtStr)?.toLocal();
                             if (dt != null) {
                               final diff = DateTime.now().difference(dt);
                               if (diff.inSeconds < 5 && diff.inSeconds > -60) shouldAnimate = true;
                             }
                          }

                          final isOptimisticLocal = messageId != null && messageId.startsWith('local_');
                          if (isMe && !isOptimisticLocal) {
                            shouldAnimate = false;
                          }

                          return _DmSlideFadeTransition(
                            key: messageId != null ? ValueKey(messageId) : null,
                            animate: shouldAnimate,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              // Mesaj balonları metin boyuna göre ölçülmeli;
                              // stretch tüm satırı zorla genişletiyordu.
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                if (showUnreadDivider)
                                  _UnreadDivider(unreadCount: currentUnreadCount),
                                if (showDateSeparator && dateLabel.isNotEmpty)
                                  _DmDateSeparatorChip(label: dateLabel),
                                _SwipeToReplyWrapper(
                                  isMe: isMe,
                                  onReply: messageId != null
                                      ? () => setState(() {
                                            _replyMessage = Message(
                                              id: messageId,
                                              content: content,
                                              replyToProfileId: profileId,
                                            );
                                          })
                                      : () {},
                                  onLongPress: messageId != null
                                      ? () => _showReactionsSheet(
                                            Message(
                                              id: messageId,
                                              content: content,
                                               senderId: profileId,
                                            ),
                                          )
                                      : () {},
                                  child: _DmChatBubble(
                                    isMe: isMe,
                                    text: content,
                                    isImage: isImage,
                                    senderLabel: senderLabel,
                                    avatarUrl: avatarUrl?.isNotEmpty == true
                                        ? avatarUrl
                                        : null,
                                    profileId: isMe ? null : profileId,
                                    isFirstInSequence: isFirstInSequence,
                                    isLastInSequence: isLastInSequence,
                                    createdAt: msg['created_at'] as String?,
                                    bottomMargin: bubbleBottomMargin,
                                    replyPreviewText: replyPreview,
                                    replyToSenderName: replyToSenderName,
                                    replyToProfileIdForQuote:
                                        replyToProfileIdForQuote,
                                    onReplyPreviewTap: null,
                                    messageId: messageId,
                                    reactions: messageId != null
                                        ? (_reactionsByMessageId[messageId] ??
                                            [])
                                        : [],
                                    onReactionTap: messageId != null
                                        ? (emoji) =>
                                            _toggleReaction(messageId, emoji)
                                        : null,
                                    searchQuery: _searchQuery,
                                    isPrimaryMatch: isCurrentMatch,
                                    isPending: isOptimisticLocal,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                      return listView;
                    },
                  ),
                ),
                if (_showScrollToBottom)
                  Positioned(
                    right: 16,
                    bottom: 74 + MediaQuery.of(context).padding.bottom + (_selectedImageBytes != null || _replyMessage != null ? 70 : 0),
                    child: GestureDetector(
                      onTap: () {
                        _scrollController.animateTo(
                          0.0,
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOut,
                        );
                      },
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: FluxColors.surfaceElevated,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.3),
                                  blurRadius: 8,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white, size: 28),
                          ),
                          if (_unreadCount > 0)
                            Positioned(
                              top: -4,
                              right: -4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: FluxColors.primaryAction,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  _unreadCount > 99 ? '99+' : _unreadCount.toString(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_selectedImageBytes != null)
                      _DmImageDraftPreview(
                        imageBytes: _selectedImageBytes!,
                        onRemove: () => setState(() {
                          _selectedImageBytes = null;
                          _selectedMimeType = null;
                        }),
                      ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: _replyMessage == null
                          ? const SizedBox.shrink(key: ValueKey('no-reply'))
                          : _DmReplyPreviewCard(
                              key: const ValueKey('reply-preview'),
                              replyToName:
                                  _replyMessage!.replyToProfileId == currentUserId
                                      ? 'Siz'
                                      : _otherUserName,
                              replyToAccentColor:
                                  FluxColors.accentForUserId(
                                      _replyMessage!.replyToProfileId ?? ''),
                              content: _replyMessage!.content,
                              onClose: () =>
                                  setState(() => _replyMessage = null),
                            ),
                    ),
                    ChatInputBar(
                      controller: _controller,
                      onSend: _sendMessage,
                      onAttachTap: _showAttachSheet,
                      sending: _sendingImage,
                      hasImageDraft: _selectedImageBytes != null,
                      onChanged: _onInputChanged,
                      // Topluluk sohbetlerindeki bar ölçüleriyle aynı görünüm
                      premiumStyle: false,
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

class Message {
  final String id;
  final String content;
  final String? senderId;
  /// Yanıtlanan mesajın sahibinin profile_id — yanıt önizleme çizgisinde onun rengi kullanılır.
  final String? replyToProfileId;

  Message({
    required this.id,
    required this.content,
    this.senderId,
    this.replyToProfileId,
  });
}

/// Draft image preview above the input: thumbnail + remove button.
class _DmImageDraftPreview extends StatelessWidget {
  final Uint8List imageBytes;
  final VoidCallback onRemove;

  const _DmImageDraftPreview({
    super.key,
    required this.imageBytes,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.25),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            Image.memory(
              imageBytes,
              height: 120,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onRemove,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  margin: const EdgeInsets.all(6),
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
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

/// Telegram-style reply preview card above the text field: 4px accent line, "Replying to [Name]", body, close.
class _DmReplyPreviewCard extends StatelessWidget {
  final String replyToName;
  final Color replyToAccentColor;
  final String content;
  final VoidCallback onClose;

  const _DmReplyPreviewCard({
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
        color: FluxColors.surface.withOpacity(0.95),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        children: [
          Container(
            width: 4,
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
                  'Replying to $replyToName',
                  style: TextStyle(
                    color: replyToAccentColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  content,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: FluxColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 18, color: FluxColors.textSecondary),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

/// Kaydırma ile yanıt: başkasının mesajı sağa, kendi mesajın sola kaydırılınca yanıt tetiklenir.
class _SwipeToReplyWrapper extends StatefulWidget {
  final bool isMe;
  final VoidCallback onReply;
  final VoidCallback onLongPress;
  final Widget child;

  const _SwipeToReplyWrapper({
    required this.isMe,
    required this.onReply,
    required this.onLongPress,
    required this.child,
  });

  @override
  State<_SwipeToReplyWrapper> createState() => _SwipeToReplyWrapperState();
}

class _SwipeToReplyWrapperState extends State<_SwipeToReplyWrapper>
    with SingleTickerProviderStateMixin {
  static const double _maxDrag = 80;
  static const double _replyThreshold = 44;
  double _dragDx = 0;
  double _snapFrom = 0;
  late AnimationController _snapController;

  void _onSnapTick() => setState(() {});

  @override
  void initState() {
    super.initState();
    _snapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _snapController.addListener(_onSnapTick);
  }

  @override
  void dispose() {
    _snapController.removeListener(_onSnapTick);
    _snapController.dispose();
    super.dispose();
  }

  void _onDragStart(DragStartDetails _) {
    _snapController.stop();
    _snapController.reset();
  }

  void _onDragUpdate(DragUpdateDetails d) {
    final dx = d.delta.dx;
    setState(() {
      if (widget.isMe) {
        _dragDx = (_dragDx + dx).clamp(-_maxDrag, 0.0);
      } else {
        _dragDx = (_dragDx + dx).clamp(0.0, _maxDrag);
      }
    });
  }

  void _onDragEnd(DragEndDetails _) {
    final triggered = widget.isMe
        ? _dragDx <= -_replyThreshold
        : _dragDx >= _replyThreshold;
    if (triggered) widget.onReply();
    _snapFrom = _dragDx;
    setState(() => _dragDx = 0);
    _snapController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final isSnapping = _snapController.isAnimating || _snapController.status == AnimationStatus.forward;
    final offset = isSnapping ? _snapFrom * (1 - _snapController.value) : _dragDx;
    final showHint = (widget.isMe && offset < -8) || (!widget.isMe && offset > 8);
    return GestureDetector(
      onLongPress: widget.onLongPress,
      onHorizontalDragStart: _onDragStart,
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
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
                    color: FluxColors.chatAccent.withOpacity(
                      (offset.abs() / _replyThreshold).clamp(0.2, 1.0),
                    ),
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

// --- Unread divider: "X yeni mesaj" / "Yeni mesajlar" ---

class _UnreadDivider extends StatelessWidget {
  final int unreadCount;

  const _UnreadDivider({required this.unreadCount});

  @override
  Widget build(BuildContext context) {
    final label = unreadCount > 99 ? 'Yeni mesajlar' : '$unreadCount yeni mesaj';
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: FluxColors.chatAccent.withOpacity(0.25),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: FluxColors.chatAccent.withOpacity(0.5), width: 1),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: FluxColors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

// --- Topluluk sohbeti ile aynı: tarih/saat formatı ve balon/avatar yapısı ---

String _dmFormatDateSeparator(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  try {
    final dt = DateTime.parse(iso).toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDate = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(msgDate).inDays;
    if (diff == 0) return 'Bugün';
    if (diff == 1) return 'Dün';
    const months = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];
    return '${dt.day} ${months[dt.month - 1]}';
  } catch (_) {
    return '';
  }
}

String _dmFormatTimeHhMm(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  try {
    final dt = DateTime.parse(iso).toLocal();
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  } catch (_) {
    return '';
  }
}

String _dmDateKey(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  try {
    final dt = DateTime.parse(iso).toLocal();
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  } catch (_) {
    return '';
  }
}

class _DmDateSeparatorChip extends StatelessWidget {
  final String label;

  const _DmDateSeparatorChip({required this.label});

  @override
  Widget build(BuildContext context) {
    if (label.isEmpty) return const SizedBox.shrink();
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 16),
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.4),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _DmSlideFadeTransition extends StatefulWidget {
  final Widget child;
  final bool animate;

  const _DmSlideFadeTransition({
    super.key,
    required this.child,
    this.animate = true,
  });

  @override
  State<_DmSlideFadeTransition> createState() => _DmSlideFadeTransitionState();
}

class _DmSlideFadeTransitionState extends State<_DmSlideFadeTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _offset;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400), // Biraz daha yumuşak
    );
    _opacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutQuart),
    );
    _offset = Tween<Offset>(begin: const Offset(0, 0.5), end: Offset.zero).animate(
      CurvedAnimation(parent: _controller, curve: const Interval(0.0, 0.8, curve: Curves.easeOutCubic)),
    );

    if (widget.animate) {
      _controller.forward();
    } else {
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _offset,
        child: widget.child,
      ),
    );
  }
}

/// Image message as sticker: no bubble, rounded corners, timestamp overlaid bottom-right.
class _DmImageSticker extends StatelessWidget {
  final String url;
  final String timeStr;

  const _DmImageSticker({required this.url, required this.timeStr});

  static const double _radius = 18;

  @override
  Widget build(BuildContext context) {
    final maxW = MediaQuery.sizeOf(context).width * 0.7;
    return GestureDetector(
      onTap: () {
        showDialog<void>(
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
                    placeholder: (_, __) => SizedBox(
                      height: 200,
                      child: Center(
                        child: CircularProgressIndicator(color: FluxColors.chatAccent),
                      ),
                    ),
                    errorWidget: (_, __, ___) => const SizedBox(
                      height: 120,
                      child: Center(child: Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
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
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: FluxColors.chatAccent,
                    ),
                  ),
                ),
                errorWidget: (_, __, ___) => Container(
                  height: 120,
                  color: Colors.white.withOpacity(0.08),
                  alignment: Alignment.center,
                  child: const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 40),
                ),
              ),
              if (timeStr.isNotEmpty)
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      timeStr,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.white,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HighlightedText extends StatelessWidget {
  final String text;
  final String query;
  final bool isPrimary;

  const _HighlightedText({
    required this.text,
    required this.query,
    required this.isPrimary,
  });

  @override
  Widget build(BuildContext context) {
    if (query.isEmpty) {
      return Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 15,
          height: 1.35,
        ),
      );
    }
    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final spans = <TextSpan>[];
    int start = 0;
    while (true) {
      final index = lowerText.indexOf(lowerQuery, start);
      if (index < 0) {
        spans.add(TextSpan(
          text: text.substring(start),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            height: 1.35,
          ),
        ));
        break;
      }
      if (index > start) {
        spans.add(TextSpan(
          text: text.substring(start, index),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            height: 1.35,
          ),
        ));
      }
      spans.add(
        TextSpan(
          text: text.substring(index, index + lowerQuery.length),
          style: TextStyle(
            color: Colors.white,
            fontSize: 15,
            height: 1.35,
            backgroundColor: isPrimary
                ? Colors.amberAccent.withOpacity(0.7)
                : Colors.amber.withOpacity(0.35),
          ),
        ),
      );
      start = index + lowerQuery.length;
    }
    return RichText(
      text: TextSpan(children: spans),
    );
  }
}

/// DM balonu — topluluk sohbeti _ChatBubble ile aynı: saat balon içinde, etiket üstte, profil resmi yanda.
class _DmChatBubble extends StatelessWidget {
  final bool isMe;
  final String text;
  final bool isImage;
  final String senderLabel;
  final String? avatarUrl;
  final String? profileId;
  final bool isFirstInSequence;
  final bool isLastInSequence;
  final String? createdAt;
  final double? bottomMargin;
  final String? replyPreviewText;
  /// Display name of the user being replied to (shown in quoted block).
  final String? replyToSenderName;
  /// Profile id of the user being replied to (for accent color of the quoted block).
  final String? replyToProfileIdForQuote;
  final VoidCallback? onReplyPreviewTap;
  final String? messageId;
  final List<ReactionGroup> reactions;
  final void Function(String emoji)? onReactionTap;
  final String searchQuery;
  final bool isPrimaryMatch;
  final bool isPending;

  const _DmChatBubble({
    required this.isMe,
    required this.text,
    this.isImage = false,
    this.senderLabel = '',
    this.avatarUrl,
    this.profileId,
    this.isFirstInSequence = true,
    this.isLastInSequence = true,
    this.createdAt,
    this.bottomMargin,
    this.replyPreviewText,
    this.replyToSenderName,
    this.replyToProfileIdForQuote,
    this.onReplyPreviewTap,
    this.messageId,
    this.reactions = const [],
    this.onReactionTap,
    this.searchQuery = '',
    this.isPrimaryMatch = false,
    this.isPending = false,
  });

  @override
  Widget build(BuildContext context) {
    final timeStr = _dmFormatTimeHhMm(createdAt);
    const radius = 24.0;
    final Widget contentWidget;
    if (isImage && text.trim().isNotEmpty) {
      contentWidget = _DmImageSticker(url: text, timeStr: timeStr);
    } else {
      final bubbleContent = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (replyPreviewText != null && replyPreviewText!.trim().isNotEmpty)
            GestureDetector(
              onTap: onReplyPreviewTap,
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: isMe ? Colors.black.withOpacity(0.05) : Colors.black.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border(
                    left: BorderSide(
                      color: (replyToProfileIdForQuote != null && replyToProfileIdForQuote!.isNotEmpty)
                          ? FluxColors.accentForUserId(replyToProfileIdForQuote!)
                          : Colors.white54,
                      width: 4,
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (replyToSenderName != null && replyToSenderName!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(
                          replyToSenderName!,
                          style: TextStyle(
                            color: (replyToProfileIdForQuote != null && replyToProfileIdForQuote!.isNotEmpty)
                                ? FluxColors.accentForUserId(replyToProfileIdForQuote!)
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
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (timeStr.isNotEmpty)
            Stack(
              children: [
                Padding(
                  // Metin ile saat üst üste binmesin; köşede saat alanı rezerve.
                  padding: EdgeInsets.only(
                    right: isMe ? 40 : 28,
                    bottom: 12,
                  ),
                  child: _HighlightedText(
                    text: text,
                    query: searchQuery,
                    isPrimary: isPrimaryMatch,
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        timeStr,
                        style: TextStyle(
                          fontSize: 10,
                          color: isMe
                              ? Colors.white.withOpacity(0.65)
                              : Colors.white54,
                        ),
                      ),
                      if (isMe) ...[
                        const SizedBox(width: 3),
                        Icon(
                          isPending
                              ? Icons.schedule_rounded
                              : Icons.check_rounded,
                          size: 11,
                          color:
                              Colors.white.withOpacity(isPending ? 0.45 : 0.65),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            )
          else
            _HighlightedText(
              text: text,
              query: searchQuery,
              isPrimary: isPrimaryMatch,
            ),
        ],
      );
      contentWidget = Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: isMe ? FluxColors.chatMyBubble : FluxColors.chatOtherBubble,
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.2),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: bubbleContent,
      );
    }
    final accentColor = profileId != null && profileId!.isNotEmpty
        ? FluxColors.accentForUserId(profileId!)
        : FluxColors.accentForUsername(senderLabel);
    final label = isFirstInSequence && senderLabel.isNotEmpty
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
    final reactionChips = reactions.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 4, left: 4, right: 4),
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              alignment: isMe ? WrapAlignment.end : WrapAlignment.start,
              children: reactions
                  .map(
                    (r) => GestureDetector(
                      onTap: onReactionTap != null ? () => onReactionTap!(r.emoji) : null,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: r.myReact
                              ? FluxColors.chatAccent.withOpacity(0.35)
                              : Colors.white.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: r.myReact
                              ? Border.all(color: FluxColors.chatAccent.withOpacity(0.6), width: 1)
                              : null,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text(
                              r.emoji,
                              style: const TextStyle(
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${r.count}',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.white.withOpacity(0.95),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          );
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [label, contentWidget, reactionChips],
    );
    final avatarWidget = isLastInSequence
        ? (avatarUrl != null && avatarUrl!.isNotEmpty
            ? CircleAvatar(
                radius: 14,
                backgroundColor: FluxColors.surfaceElevated,
                backgroundImage: CachedNetworkImageProvider(avatarUrl!),
              )
            : FluxDefaultAvatar(radius: 14, accentColor: accentColor))
        : const SizedBox(width: 28, height: 28);
    final avatar = profileId != null && profileId!.isNotEmpty
        ? GestureDetector(
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ProfilePage(targetUserId: profileId),
                ),
              );
            },
            child: avatarWidget,
          )
        : avatarWidget;
    final margin = bottomMargin ?? (isLastInSequence ? 20.0 : 2.0);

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
}
