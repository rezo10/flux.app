import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:convert';

import '../app_router.dart';
import '../features/messages/direct_chat_page.dart';
import '../features/feed/comments_sheet.dart';
import '../features/communities/community_chat_page.dart';
import '../features/news/news_page.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static final pendingTabIndex = ValueNotifier<int?>(null);

  FirebaseMessaging? _firebaseMessaging;
  FlutterLocalNotificationsPlugin? _localNotifications;
  StreamSubscription<AuthState>? _authSubscription;
  int _pendingTapAttempts = 0;

  Future<void> initialize() async {
    // 🌍 WEB KONTROLÜ: Web'de bildirimler çalışmayacağı için (ve hata verdiği için) duruyoruz.
    // Ama Mobil'de (kIsWeb=false) aşağıdaki tüm kodlar aynen çalışmaya devam eder.
    if (kIsWeb) {
      debugPrint('ℹ️ Web platformunda bildirim init atlandı.');
      return;
    }

    try {
      _firebaseMessaging = FirebaseMessaging.instance;
      _localNotifications = FlutterLocalNotificationsPlugin();

      await _initLocalNotifications();

      final settings = await _firebaseMessaging!.requestPermission(
        alert: true, badge: true, sound: true, provisional: false,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        debugPrint('✅ Bildirim izni verildi.');

        final token = await _firebaseMessaging!.getToken();
        if (token != null) await updateToken(token);

        _firebaseMessaging!.onTokenRefresh.listen((newToken) => updateToken(newToken));
        
        _setupForegroundMessageHandler();
        _setupBackgroundMessageHandler();

        // Uygulama kapalıyken bildirim ile açıldıysa ilk mesajı buradan yakalarız.
        final initialMessage = await _firebaseMessaging!.getInitialMessage();
        if (initialMessage != null && initialMessage.data.isNotEmpty) {
          await _handleNotificationTap(jsonEncode(initialMessage.data));
        }

        // Giriş/Çıkış takibi
        _authSubscription?.cancel();
        _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
          if (data.event == AuthChangeEvent.signedIn || data.event == AuthChangeEvent.tokenRefreshed) {
            await updateToken();
          }
        });
      }
    } catch (e) {
      debugPrint('❌ Notification Service Başlatılamadı: $e');
    }
  }

  Future<void> _initLocalNotifications() async {
    if (_localNotifications == null) return;
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings();
    await _localNotifications!.initialize(
      const InitializationSettings(android: android, iOS: ios),
      onDidReceiveNotificationResponse: (details) {
        if (details.payload != null) _handleNotificationTap(details.payload!);
      },
    );
  }

  void _setupForegroundMessageHandler() {
    FirebaseMessaging.onMessage.listen((message) {
      // Kaç adet push olayı aldığımızı görmek için log ekleyelim.
      debugPrint(
        '⚡ onMessage: id=${message.messageId} data=${message.data}',
      );

      _showLocalNotification(
        title: message.notification?.title ?? 'Yeni Bildirim',
        body: message.notification?.body ?? '',
        payload: jsonEncode(message.data),
      );
    });
  }

  void _setupBackgroundMessageHandler() {
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      _handleNotificationTap(jsonEncode(message.data));
    });
  }

  Future<void> _showLocalNotification({required String title, required String body, required String payload}) async {
    if (_localNotifications == null) return;
    await _localNotifications!.show(
      DateTime.now().millisecond, title, body,
      const NotificationDetails(
        android: AndroidNotificationDetails('flux_channel', 'FLUX', 
          importance: Importance.high, priority: Priority.high),
        iOS: DarwinNotificationDetails(presentAlert: true, presentBadge: true, presentSound: true),
      ),
      payload: payload,
    );
  }

  // 🎯 BURASI EN KRİTİK YER: Hiçbir navigasyon senaryosunu eksik bırakmadım.
  Future<void> _handleNotificationTap(String payload, {int attempt = 0}) async {
    debugPrint('🎯 Bildirime tıklandı: $payload');
    try {
      final data = jsonDecode(payload);
      final nav = appNavigatorKey.currentState;
      if (nav == null || !nav.mounted) {
        _pendingTapAttempts = attempt + 1;
        if (_pendingTapAttempts <= 5) {
          await Future.delayed(const Duration(milliseconds: 350));
          await _handleNotificationTap(payload, attempt: _pendingTapAttempts);
        }
        return;
      }

      final type = (data['event_type'] ?? data['type']) as String?;

      switch (type) {
        case 'dm_message':
        case 'new_message': {
          final roomId = data['room_id'] ?? data['roomId'];
          final payloadSenderId = data['sender_id'] ?? data['senderId'];
          final senderName = data['sender_name'] ?? data['senderName'];

          if (roomId is! String || roomId.isEmpty) break;

          String? otherUserId;
          if (payloadSenderId is String && payloadSenderId.isNotEmpty) {
            otherUserId = payloadSenderId;
          } else {
            otherUserId = await _inferOtherUserIdFromDmRoom(roomId);
          }

          if (otherUserId == null || otherUserId.isEmpty) break;

          nav.push(
            MaterialPageRoute(
              builder: (_) => DirectChatPage(
                roomId: roomId,
                otherUserId: otherUserId!,
                initialOtherDisplayName:
                    senderName is String ? senderName : null,
              ),
            ),
          );
          break;
        }
        case 'post_comment_batch':
        case 'new_comment':
          final postId = data['post_id'] ?? data['postId'];
          if (postId is String && postId.isNotEmpty) {
            Future.delayed(const Duration(milliseconds: 250), () {
              if (nav.overlay?.context != null) {
                showCommentsSheet(nav.overlay!.context, postId: postId);
              }
            });
          }
          break;

        case 'community_reply':
          final commId = data['community_id'];
          final messageId = data['message_id'];
          if (commId is String &&
              commId.isNotEmpty &&
              messageId is String &&
              messageId.isNotEmpty) {
            final cat = data['category'] as String?;
            final initialTab = cat == 'teknik' ? 1 : 0;

            _navigateToCommunity(
              nav: nav,
              communityId: commId,
              initialTab: initialTab,
              initialMessageId: messageId,
            );
          }
          break;

        case 'support_new_ticket':
        case 'support_new_comment':
          final supportPostId = data['support_post_id'] ?? data['supportPostId'];
          final payloadCommunityId = data['community_id'];
          if (supportPostId is! String || supportPostId.isEmpty) break;

          final communityId = payloadCommunityId is String && payloadCommunityId.isNotEmpty
              ? payloadCommunityId
              : await _inferCommunityIdForSupportPost(supportPostId);
          if (communityId == null || communityId.isEmpty) break;

          _navigateToCommunity(
            nav: nav,
            communityId: communityId,
            initialTab: 2,
            initialTicketId: supportPostId,
          );
          break;

        case 'news_published':
          final newsId = data['news_id'] ?? data['newsId'];
          if (newsId is! String || newsId.isEmpty) break;

          final res = await Supabase.instance.client
              .from('news')
              .select()
              .eq('id', newsId)
              .maybeSingle();
          if (res == null) break;

          nav.push(
            MaterialPageRoute(
              builder: (_) => NewsDetailPage(news: res, index: 0),
            ),
          );
          break;

        case 'popular_discussion_changed':
          final commId = data['community_id'];
          if (commId is String && commId.isNotEmpty) {
            _navigateToCommunity(nav: nav, communityId: commId, initialTab: 0);
          }
          break;

        default:
          debugPrint('⚠️ Bilinmeyen bildirim tipi: $type');
      }
    } catch (e) {
      debugPrint('❌ Navigasyon Hatası: $e');
    }
  }

  Future<void> _navigateToCommunity({
    required NavigatorState nav,
    required String communityId,
    required int initialTab,
    String? initialMessageId,
    String? initialTicketId,
  }) async {
    try {
      final res = await Supabase.instance.client.from('communities').select().eq('id', communityId).maybeSingle();
      if (res != null) {
        nav.push(
          MaterialPageRoute(
            builder: (_) => CommunityChatPage(
              community: res,
              initialTab: initialTab,
              initialMessageId: initialMessageId,
              initialTicketId: initialTicketId,
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('❌ Topluluk Hatası: $e');
    }
  }

  Future<String?> _inferOtherUserIdFromDmRoom(String roomId) async {
    final me = Supabase.instance.client.auth.currentUser?.id;
    if (me == null) return null;

    try {
      final res = await Supabase.instance.client
          .from('room_participants')
          .select('profile_id')
          .eq('room_id', roomId)
          .neq('profile_id', me)
          .maybeSingle();
      final pid = res?['profile_id'];
      return pid is String && pid.isNotEmpty ? pid : null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _inferCommunityIdForSupportPost(String supportPostId) async {
    try {
      final res = await Supabase.instance.client
          .from('support_posts')
          .select('community_id')
          .eq('id', supportPostId)
          .maybeSingle();
      final cid = res?['community_id'];
      return cid is String && cid.isNotEmpty ? cid : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> updateToken([String? token]) async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;

      final fcmToken = token ?? await _firebaseMessaging?.getToken();
      if (fcmToken == null) return;

      final platform = kIsWeb ? 'web' : (defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android');

      await Supabase.instance.client.from('user_fcm_tokens').upsert({
        'user_id': user.id,
        'fcm_token': fcmToken,
        'platform': platform,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id, fcm_token');
      
      debugPrint('✅ FCM Token Güncellendi ($platform)');
    } catch (e) {
      debugPrint('❌ Token Hatası: $e');
    }
  }
}

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('🔔 Arka Plan Bildirimi: ${message.notification?.title}');
}
