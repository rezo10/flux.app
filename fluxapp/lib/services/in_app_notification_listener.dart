import 'package:supabase_flutter/supabase_flutter.dart';
import '../supabase_client.dart';
import 'in_app_notification_service.dart';
import 'dm_unread_service.dart';
import 'community_unread_service.dart';
import 'support_unread_service.dart';

class InAppNotificationListener {
  InAppNotificationListener._();

  static final InAppNotificationListener instance = InAppNotificationListener._();

  RealtimeChannel? _dmChannel;
  RealtimeChannel? _communityChannel;
  RealtimeChannel? _supportChannel;
  RealtimeChannel? _unreadChannel;

  bool _isListening = false;

  Future<void> startListening() async {
    if (_isListening) return;
    _isListening = true;

    final user = supabase.auth.currentUser;
    if (user == null) return;

    // 1. DM mesajları dinle
    _startDmListener(user.id);

    // 2. Topluluk yanıtları dinle
    _startCommunityReplyListener(user.id);

    // 3. Destek talepleri dinle (moderatör ise)
    _startSupportTicketListener(user.id);
    
    // 4. Okunmamış (Unread) sayaç/badgeleri anında yenilemek için dinle
    _startUnreadRealtimeTriggers(user.id);
  }

  void stopListening() {
    _isListening = false;
    _dmChannel?.unsubscribe();
    _communityChannel?.unsubscribe();
    _supportChannel?.unsubscribe();
    _unreadChannel?.unsubscribe();

    if (_dmChannel != null) supabase.removeChannel(_dmChannel!);
    if (_communityChannel != null) supabase.removeChannel(_communityChannel!);
    if (_supportChannel != null) supabase.removeChannel(_supportChannel!);
    if (_unreadChannel != null) supabase.removeChannel(_unreadChannel!);

    _dmChannel = null;
    _communityChannel = null;
    _supportChannel = null;
    _unreadChannel = null;
  }

  void _startDmListener(String userId) async {
    try {
      // Tüm room'ların mesajlarını dinle, yeni odalar da dahil
      _dmChannel = supabase.channel('in_app_dm_notifications').onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'messages',
        callback: (payload) async {
          final newRow = payload.newRecord;
          final senderId = newRow['profile_id'] as String?;
          final roomId = newRow['room_id'] as String?;
          final content = newRow['content'] as String?;

          // Kendi mesajını gösterme
          if (senderId == userId || roomId == null || content == null) return;

          // Bu odada olup olmadığımı anlık sorgula (eski listeye bağlı kalma)
          try {
            final checkRes = await supabase
                .from('room_participants')
                .select('room_id')
                .eq('room_id', roomId)
                .eq('profile_id', userId)
                .maybeSingle();
            
            if (checkRes == null) return;

            final profileRes = await supabase
                .from('profiles')
                .select('nickname, username, full_name, avatar_url')
                .eq('id', senderId!)
                .maybeSingle();

            if (profileRes != null) {
              final profile = Map<String, dynamic>.from(profileRes as Map);
              final senderName = profile['nickname']?.toString() ??
                  profile['username']?.toString() ??
                  profile['full_name']?.toString() ??
                  'Kullanıcı';

              final notification = InAppNotificationService.instance.createDmNotification(
                senderId: senderId,
                senderName: senderName,
                roomId: roomId,
                messagePreview: content.length > 50 ? '${content.substring(0, 50)}...' : content,
                avatarUrl: profile['avatar_url']?.toString(),
              );

              InAppNotificationService.instance.showNotification(notification);
            }
          } catch (_) {}
        },
      );
      _dmChannel!.subscribe();
    } catch (_) {
      // Listener başlatma hatalarını yut
    }
  }

  void _startCommunityReplyListener(String userId) {
    _communityChannel = supabase
        .channel('in_app_community_reply_notifications')
        .onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'messages',
      callback: (payload) async {
        final newRow = payload.newRecord;
        final replyToMessageId = newRow['reply_to_message_id'] as String?;
        final senderId = newRow['profile_id'] as String?;
        final content = newRow['content'] as String?;
        final communityId = newRow['community_id'] as String?;
        final messageId = newRow['id'] as String?;

        // Yanıt değilse veya kendi mesajıysa pas geç
        if (replyToMessageId == null || senderId == userId) return;

        // Yanıtlanan mesaj benim mi?
        try {
          final originalMessage = await supabase
              .from('messages')
              .select('profile_id')
              .eq('id', replyToMessageId)
              .maybeSingle();

          if (originalMessage == null) return;
          final originalSenderId = originalMessage['profile_id'] as String?;

          // Yanıtlanan mesaj benim değilse bildirim gösterme
          if (originalSenderId != userId) return;

          // Yanıtlayan kişinin profilini al
          final profileRes = await supabase
              .from('profiles')
              .select('nickname, username, full_name, avatar_url')
              .eq('id', senderId!)
              .maybeSingle();

          if (profileRes != null && communityId != null && messageId != null) {
            final profile = Map<String, dynamic>.from(profileRes as Map);
            final senderName = profile['nickname']?.toString() ??
                profile['username']?.toString() ??
                profile['full_name']?.toString() ??
                'Kullanıcı';

            final notification =
                InAppNotificationService.instance.createCommunityReplyNotification(
              senderName: senderName,
              communityId: communityId,
              messageId: messageId,
              messagePreview: content?.substring(0, content.length > 50 ? 50 : content.length) ??
                  'Yeni yanıt',
              avatarUrl: profile['avatar_url']?.toString(),
            );

            InAppNotificationService.instance.showNotification(notification);
          }
        } catch (_) {}
      },
    );
    _communityChannel!.subscribe();
  }

  void _startSupportTicketListener(String userId) {
    // support_tickets tablosunu dinle
    _supportChannel = supabase
        .channel('in_app_support_ticket_notifications')
        .onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'support_tickets',
      callback: (payload) async {
        final newRow = payload.newRecord;
        final communityId = newRow['community_id'] as String?;
        final title = newRow['title'] as String?;
        final ticketId = newRow['id'] as String?;
        final creatorId = newRow['created_by'] as String?;

        // Kendi talebi ise bildirim gösterme
        if (creatorId == userId || communityId == null || ticketId == null) return;

        // Kullanıcı bu toplulukta moderatör mü kontrol et
        try {
          final moderatorRes = await supabase
              .from('community_moderators')
              .select('is_active')
              .eq('community_id', communityId)
              .eq('profile_id', userId)
              .eq('is_active', true)
              .maybeSingle();

          // Moderatör değilse veya aktif değilse bildirim gösterme
          if (moderatorRes == null) return;

          final notification =
              InAppNotificationService.instance.createSupportTicketNotification(
            communityId: communityId,
            ticketTitle: title ?? 'Yeni talep',
            ticketId: ticketId,
          );

          InAppNotificationService.instance.showNotification(notification);
        } catch (_) {}
      },
    );
    _supportChannel!.subscribe();
  }

  void _startUnreadRealtimeTriggers(String userId) {
    _unreadChannel = supabase
        .channel('in_app_global_unread_triggers')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'support_post_comments',
          callback: (payload) {
             SupportUnreadService.instance.updateTrigger.value++;
             SupportUnreadService.instance.refreshHasAnyUnread(force: true);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'support_posts',
          callback: (payload) {
             SupportUnreadService.instance.updateTrigger.value++;
             SupportUnreadService.instance.refreshHasAnyUnread(force: true);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          callback: (payload) {
             DmUnreadService.instance.updateTrigger.value++;
             DmUnreadService.instance.refreshHasAnyUnread(force: true);
             
             CommunityUnreadService.instance.updateTrigger.value++;
             CommunityUnreadService.instance.refreshHasAnyUnread(force: true);
          },
        );
    _unreadChannel!.subscribe();
  }
}
