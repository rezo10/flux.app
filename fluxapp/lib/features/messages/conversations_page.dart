import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shimmer/shimmer.dart';

import '../../services/presence_service.dart';
import '../../services/dm_unread_service.dart';
import '../../supabase_client.dart';
import '../../theme.dart';
import '../../widgets/flux_background.dart';
import '../../widgets/flux_default_avatar.dart';
import 'direct_chat_page.dart';

/// Sohbetlerim: Mevcut kullanıcının DM odalarını listeler; diğer katılımcının avatarı ve adı ile.
class ConversationsPage extends StatefulWidget {
  const ConversationsPage({super.key});

  @override
  State<ConversationsPage> createState() => _ConversationsPageState();
}

class _ConversationsPageState extends State<ConversationsPage> {
  List<_ConversationItem> _conversations = [];
  bool _isLoading = true;
  String? _error;
  bool _wasCurrentRoute = false;

  /// Veritabanından sohbet listesini çeker. Boş odaları (hiç mesajı olmayan) listeye eklemez.
  /// [silent] true ise loading göstermez (sekme değişince geri gelirken kullanılır, silme bozulmaz).
  Future<void> _fetchConversations({bool silent = false}) async {
    final currentUser = supabase.auth.currentUser;
    if (currentUser == null) {
      DmUnreadService.instance.setHasAnyUnread(false);
      if (mounted) setState(() { _isLoading = false; _conversations = []; });
      return;
    }
    if (!silent) setState(() { _isLoading = true; _error = null; });

    try {
      // Tek RPC çağrısı: get_my_dms (DM listesi + son mesaj + unread)
      final response = await supabase.rpc('get_my_dms');
      final rows = (response as List<dynamic>).cast<Map<String, dynamic>>();

      final tempList = rows.map<_ConversationItem?>((row) {
        final roomId = row['room_id'] as String?;
        if (roomId == null || roomId.isEmpty) return null;

        final otherUserId = (row['other_user_id'] as String?) ?? '';
        if (otherUserId.isEmpty) return null;

        final otherDisplayName =
            (row['name'] as String?)?.trim() ?? 'Kullanıcı';
        final avatarUrl = (row['image_url'] as String?)?.trim();
        final lastContent =
            (row['last_message'] as String?)?.trim() ?? '';
        final lastAt = row['last_message_at'] as String?;
        final unreadRaw = row['unread_count'];
        int unreadCount = int.tryParse(unreadRaw?.toString() ?? '0') ?? 0;

        return _ConversationItem(
          roomId: roomId,
          otherUserId: otherUserId,
          otherDisplayName: otherDisplayName,
          otherAvatarUrl:
              (avatarUrl != null && avatarUrl.isNotEmpty) ? avatarUrl : null,
          lastMessageContent: lastContent,
          lastMessageAt: lastAt,
          unreadCount: unreadCount,
        );
      }).whereType<_ConversationItem>().toList();

      // SQL zaten en son mesaja göre sıralıyor; yine de emniyet için:
      tempList.sort(
        (a, b) => (b.lastMessageAt ?? '').compareTo(a.lastMessageAt ?? ''),
      );
      DmUnreadService.instance.setHasAnyUnread(
        tempList.any((item) => item.unreadCount > 0),
      );

      if (mounted) {
        setState(() {
          _conversations = tempList;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _conversations = [];
          _isLoading = false;
        });
      }
    }
  }

  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _fetchConversations();
    _refreshTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted) {
        _fetchConversations(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  /// Skeleton list that mimics ListTile (avatar + title + subtitle). Dark theme, premium shimmer.
  Widget _buildSkeleton() {
    const baseColor = FluxColors.surfaceElevated;
    const highlightColor = Color(0xFF454545);
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: 10,
      itemBuilder: (context, index) {
        return Shimmer.fromColors(
          baseColor: baseColor,
          highlightColor: highlightColor,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(
                    color: baseColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        height: 16,
                        width: 140,
                        decoration: BoxDecoration(
                          color: baseColor,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        height: 12,
                        width: 220,
                        decoration: BoxDecoration(
                          color: baseColor,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Sekme değişip geri gelince listeyi sessizce yenile (silinen sohbetler gitsin; silme davranışı bozulmasın)
    final isCurrent = ModalRoute.of(context)?.isCurrent ?? false;
    if (isCurrent && !_wasCurrentRoute) {
      _wasCurrentRoute = true;
      if (!_isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _fetchConversations(silent: true);
        });
      }
    } else if (!isCurrent) {
      _wasCurrentRoute = false;
    }

    final topPadding = MediaQuery.of(context).padding.top + kToolbarHeight;
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
        ),
        title: const Text(
          'Sohbetlerim',
          style: TextStyle(
            color: FluxColors.textPrimary,
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
        ),
        leading: const FluxPillBackButton(),
      ),
      body: FluxBackground(
        child: Padding(
          padding: EdgeInsets.only(top: topPadding),
          child: _isLoading
              ? _buildSkeleton()
              : RefreshIndicator(
                  onRefresh: () async { await _fetchConversations(); },
                  color: FluxColors.primaryAction,
                  backgroundColor: FluxColors.surface,
                  child: _error != null
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(24),
                          children: [
                            SizedBox(
                              height: MediaQuery.of(context).size.height * 0.5,
                              child: Center(
                                child: Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: FluxColors.error, fontSize: 14),
                                ),
                              ),
                            ),
                          ],
                        )
                      : _conversations.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.symmetric(vertical: 24),
                              children: [
                                SizedBox(
                                  height: MediaQuery.of(context).size.height * 0.5,
                                  child: Center(
                                    child: Text(
                                      'Henüz sohbetiniz yok.',
                                      style: TextStyle(
                                        color: FluxColors.textSecondary.withOpacity(0.9),
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : ListView.builder(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              itemCount: _conversations.length,
                              itemBuilder: (context, index) {
                                final item = _conversations[index];
                                return Dismissible(
                                  key: ValueKey(item.roomId),
                                  direction: DismissDirection.endToStart,
                                  background: Container(
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.only(right: 24),
                                    decoration: BoxDecoration(
                                      color: Colors.red.shade700,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(
                                      Icons.delete_outline,
                                      color: Colors.white,
                                      size: 28,
                                    ),
                                  ),
                                  confirmDismiss: (direction) async {
                                    final confirmed = await showDialog<bool>(
                                      context: context,
                                      barrierDismissible: false,
                                      builder: (ctx) => Dialog(
                                        backgroundColor: FluxColors.surface,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(16),
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.all(24),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment: CrossAxisAlignment.stretch,
                                            children: [
                                              const Text(
                                                'Sohbeti Sil',
                                                style: TextStyle(
                                                  color: FluxColors.textPrimary,
                                                  fontSize: 20,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                              const SizedBox(height: 12),
                                              Text(
                                                'Bu sohbet kalıcı olarak silinsin mi?',
                                                style: TextStyle(
                                                  color: FluxColors.textSecondary,
                                                  fontSize: 15,
                                                  height: 1.35,
                                                ),
                                              ),
                                              const SizedBox(height: 24),
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: TextButton(
                                                      onPressed: () => Navigator.of(ctx).pop(false),
                                                      style: TextButton.styleFrom(
                                                        foregroundColor: FluxColors.textSecondary,
                                                        padding: const EdgeInsets.symmetric(vertical: 14),
                                                      ),
                                                      child: const Text('Hayır'),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 12),
                                                  Expanded(
                                                    child: FilledButton(
                                                      onPressed: () => Navigator.of(ctx).pop(true),
                                                      style: FilledButton.styleFrom(
                                                        backgroundColor: Colors.red.shade700,
                                                        foregroundColor: Colors.white,
                                                        padding: const EdgeInsets.symmetric(vertical: 14),
                                                        shape: RoundedRectangleBorder(
                                                          borderRadius: BorderRadius.circular(24),
                                                        ),
                                                      ),
                                                      child: const Text('Evet'),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                    return confirmed ?? false;
                                  },
                                  onDismissed: (direction) async {
                                    final removedItem = item;
                                    setState(() => _conversations.removeWhere((c) => c.roomId == removedItem.roomId));
                                    try {
                                      await supabase.rpc('delete_conversation_force', params: {
                                        'target_room_id': removedItem.roomId,
                                      });
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('Sohbet silindi')),
                                        );
                                      }
                                    } catch (e) {
                                      if (mounted) {
                                        setState(() {
                                          _conversations.add(removedItem);
                                          _conversations.sort((a, b) => (b.lastMessageAt ?? '').compareTo(a.lastMessageAt ?? ''));
                                        });
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('Silinemedi!')),
                                        );
                                      }
                                    }
                                  },
                                  child: ListTile(
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    tileColor: FluxColors.surface,
                                    leading: ValueListenableBuilder<Set<String>>(
                                      valueListenable: PresenceService.instance.onlineUserIds,
                                      builder: (context, onlineIds, _) {
                                        final isOnline = onlineIds.contains(item.otherUserId);
                                        final Widget baseAvatar = item.otherAvatarUrl != null
                                            ? CircleAvatar(
                                                radius: 24,
                                                backgroundColor: FluxColors.surfaceElevated,
                                                backgroundImage: CachedNetworkImageProvider(item.otherAvatarUrl!),
                                              )
                                            : FluxDefaultAvatar(
                                                radius: 24,
                                                accentColor: FluxColors.accentForUserId(item.otherUserId),
                                              );
                                        if (!isOnline) return baseAvatar;
                                        return Stack(
                                          clipBehavior: Clip.none,
                                          children: [
                                            baseAvatar,
                                            Positioned(
                                              right: -1,
                                              bottom: -1,
                                              child: Container(
                                                width: 15,
                                                height: 15,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: FluxColors.surface, // Beyaz yerine arka planla bütünleşik kesik halka
                                                ),
                                                alignment: Alignment.center,
                                                child: Container(
                                                  width: 11,
                                                  height: 11,
                                                  decoration: BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    color: const Color(0xFF00E676), // Neon yeşili
                                                    boxShadow: [
                                                      BoxShadow(
                                                        color: const Color(0xFF00E676).withOpacity(0.5),
                                                        blurRadius: 6,
                                                        spreadRadius: 1,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                    title: Text(
                                      item.otherDisplayName,
                                      style: const TextStyle(
                                        color: FluxColors.textPrimary,
                                        fontWeight: FontWeight.w500,
                                        fontSize: 16,
                                      ),
                                    ),
                                    subtitle: item.lastMessageContent.isNotEmpty
                                        ? Text(
                                            _lastMessagePreview(item.lastMessageContent),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: _isImagePreview(item.lastMessageContent)
                                                  ? FluxColors.textSecondary.withOpacity(0.7)
                                                  : FluxColors.textSecondary.withOpacity(0.9),
                                              fontSize: 14,
                                            ),
                                          )
                                        : null,
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (item.lastMessageAt != null && item.lastMessageAt!.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(right: 4),
                                            child: Text(
                                              _formatHhMm(item.lastMessageAt),
                                              style: TextStyle(
                                                color: FluxColors.textSecondary.withOpacity(0.8),
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                        if (item.unreadCount > 0) ...[
                                          const SizedBox(width: 4),
                                          Container(
                                            height: 24,
                                            width: item.unreadCount > 9 ? null : 24,
                                            constraints: const BoxConstraints(minWidth: 24, maxHeight: 24),
                                            padding: EdgeInsets.symmetric(horizontal: item.unreadCount > 9 ? 6 : 0),
                                            decoration: BoxDecoration(
                                              borderRadius: BorderRadius.circular(999),
                                              color: const Color(0xFF0A1628), // Koyu lacivert
                                              border: Border.all(
                                                color: const Color(0xFF5EE6FF).withOpacity(0.7),
                                                width: 1.5,
                                              ),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: const Color(0xFF5EE6FF).withOpacity(0.25),
                                                  blurRadius: 8,
                                                  spreadRadius: 0,
                                                ),
                                              ],
                                            ),
                                            alignment: Alignment.center,
                                            child: Text(
                                              item.unreadCount > 99 ? '99+' : '${item.unreadCount}',
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                color: Color(0xFF5EE6FF),
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                letterSpacing: -0.2,
                                                height: 1.0,
                                              ),
                                            ),
                                          ),
                                        ],
                                        const SizedBox(width: 4),
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          color: FluxColors.textSecondary.withOpacity(0.7),
                                          size: 24,
                                        ),
                                      ],
                                    ),
                                    onTap: () async {
                                      if (item.unreadCount > 0) {
                                        setState(() {
                                          final idx = _conversations.indexWhere((c) => c.roomId == item.roomId);
                                          if (idx != -1) {
                                            _conversations[idx] = _ConversationItem(
                                              roomId: item.roomId,
                                              otherUserId: item.otherUserId,
                                              otherDisplayName: item.otherDisplayName,
                                              otherAvatarUrl: item.otherAvatarUrl,
                                              lastMessageContent: item.lastMessageContent,
                                              lastMessageAt: item.lastMessageAt,
                                              unreadCount: 0,
                                            );
                                          }
                                        });
                                        DmUnreadService.instance.setHasAnyUnread(
                                          _conversations.any((c) => c.unreadCount > 0),
                                        );
                                      }
                                      
                                      await Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => DirectChatPage(
                                            roomId: item.roomId,
                                            otherUserId: item.otherUserId,
                                            initialOtherDisplayName:
                                                item.otherDisplayName,
                                          ),
                                        ),
                                      );
                                      if (mounted) _fetchConversations();
                                    },
                                  ),
                                );
                              },
                            ),
                        ),
        ),
      ),
    );
  }
}

class _ConversationItem {
  final String roomId;
  final String otherUserId;
  final String otherDisplayName;
  final String? otherAvatarUrl;
  final String lastMessageContent;
  final String? lastMessageAt;
  final int unreadCount;

  _ConversationItem({
    required this.roomId,
    required this.otherUserId,
    required this.otherDisplayName,
    this.otherAvatarUrl,
    required this.lastMessageContent,
    this.lastMessageAt,
    this.unreadCount = 0,
  });
}

bool _isImagePreview(String content) {
  final t = content.trim();
  return t.startsWith('http') && t.contains('supabase');
}

String _lastMessagePreview(String content) {
  if (_isImagePreview(content)) return 'Fotoğraf';
  return content;
}

String _formatHhMm(String? iso) {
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
