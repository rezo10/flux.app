import 'dart:async';
import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_router.dart';
import '../features/messages/direct_chat_page.dart';
import '../features/feed/comments_sheet.dart';
import '../features/communities/community_chat_page.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  /// Bildirime tıklanınca belirli bir tab'a geçmek için sinyal.
  /// MainScaffold bu ValueNotifier'ı dinler.
  static final pendingTabIndex = ValueNotifier<int?>(null);

  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  StreamSubscription<AuthState>? _authSubscription;

  /// Initialize notification service
  Future<void> initialize() async {
    try {
      // Initialize local notifications first
      await _initLocalNotifications();

      // Request permission for notifications
      final NotificationSettings settings =
          await _firebaseMessaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        debugPrint('✅ Notification permission granted');

        // Get FCM Token
        final String? token = await _firebaseMessaging.getToken();
        if (token != null) {
          // Save token to Supabase database
          await updateToken(token);
        }

        // Listen for token refresh
        _firebaseMessaging.onTokenRefresh.listen((newToken) async {
          debugPrint('🔄 FCM Token refreshed: $newToken');
          await updateToken(newToken);
        });

        // Setup foreground message handler
        _setupForegroundMessageHandler();

        // Setup background message handler
        _setupBackgroundMessageHandler();

        // 🔄 Listen for Auth State Changes
        _authSubscription?.cancel();
        _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
          final event = data.event;
          
          if (event == AuthChangeEvent.signedIn || event == AuthChangeEvent.tokenRefreshed) {
            debugPrint('🔑 Auth state changed ($event), updating FCM token...');
            await updateToken();
          } else if (event == AuthChangeEvent.signedOut) {
            debugPrint('🔑 Auth state changed ($event), clearing remote FCM token...');
            // Optional: Remove token from server on logout so no more pushes go to this device for this user
            // deleteToken(); 
          }
        });
      } else if (settings.authorizationStatus == AuthorizationStatus.denied) {
        debugPrint('❌ Notification permission denied');
      } else {
        debugPrint('⚠️ Notification permission not determined');
      }
    } catch (e) {
      debugPrint('❌ Error initializing notifications: $e');
    }
  }

  /// Initialize local notifications
  Future<void> _initLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings();

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (details) {
        debugPrint('📱 Bildirime tıklandı (foreground): ${details.payload}');
        if (details.payload != null && details.payload!.isNotEmpty) {
          _handleNotificationTap(details.payload!);
        }
      },
    );

    // Create Android notification channel
    const androidChannel = AndroidNotificationChannel(
      'flux_channel',
      'FLUX Bildirimleri',
      description: 'Genel FLUX bildirimleri',
      importance: Importance.high,
      playSound: true,
      enableVibration: true,
    );

    await _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(androidChannel);

    debugPrint('✅ Local notifications initialized');
  }

  /// Handle foreground messages (uygulama açıkken)
  void _setupForegroundMessageHandler() {
    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      debugPrint('📩 Foreground message received:');
      debugPrint('  Title: ${message.notification?.title}');
      debugPrint('  Body: ${message.notification?.body}');
      debugPrint('  Data: ${message.data}');

      // Foreground'da local notification göster
      await _showLocalNotification(
        title: message.notification?.title ?? 'Yeni Bildirim',
        body: message.notification?.body ?? '',
        payload: _encodePayload(message.data),
      );
    });
  }

  /// Setup background message handler
  void _setupBackgroundMessageHandler() {
    // Handle notification tap when app is in background/terminated
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      debugPrint('🚀 Notification opened app (background):');
      debugPrint('  Title: ${message.notification?.title}');
      debugPrint('  Data: ${message.data}');

      // Navigate based on notification data
      _handleNotificationTap(_encodePayload(message.data));
    });

    // Check if app was opened from a terminated state by tapping notification
    _checkInitialMessage();
  }

  /// Check if app was opened from terminated state via notification
  Future<void> _checkInitialMessage() async {
    final RemoteMessage? initialMessage =
        await _firebaseMessaging.getInitialMessage();

    if (initialMessage != null) {
      debugPrint('🚀 App opened from terminated state via notification');
      debugPrint('  Data: ${initialMessage.data}');

      // Wait for app to be ready, then navigate
      Future.delayed(const Duration(milliseconds: 500), () {
        _handleNotificationTap(_encodePayload(initialMessage.data));
      });
    }
  }

  /// Show local notification (foreground)
  Future<void> _showLocalNotification({
    required String title,
    required String body,
    required String payload,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'flux_channel',
      'FLUX Bildirimleri',
      channelDescription: 'Genel FLUX bildirimleri',
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      icon: '@mipmap/ic_launcher',
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      notificationDetails,
      payload: payload,
    );

    debugPrint('✅ Local notification shown');
  }

  /// Handle notification tap - navigate to appropriate screen
  void _handleNotificationTap(String payload) {
    debugPrint('🎯 Handling notification tap with payload: $payload');

    try {
      final data = _decodePayload(payload);
      final nav = appNavigatorKey.currentState;
      if (nav == null || !nav.mounted) {
        debugPrint('⚠️ Navigator not ready');
        return;
      }

      // Edge Function 'event_type' gönderir, eski kodda 'type' vardı — ikisini de destekle
      final type = (data['event_type'] ?? data['type']) as String?;
      debugPrint('  Notification type: $type');

      switch (type) {
        // ── DM mesajı ──────────────────────────────────────────
        case 'dm_message':
        case 'new_message':
          final roomId   = (data['room_id']   ?? data['roomId'])   as String?;
          final senderId = (data['sender_id'] ?? data['senderId']) as String?;
          if (roomId != null && senderId != null) {
            debugPrint('  → Navigating to DirectChatPage');
            nav.push(
              MaterialPageRoute(
                builder: (_) => DirectChatPage(
                  roomId: roomId,
                  otherUserId: senderId,
                ),
              ),
            );
          }
          break;

        // ── Tartışma yorumu ────────────────────────────────────
        case 'post_comment_batch':
        case 'new_comment':
          final postId = (data['post_id'] ?? data['postId']) as String?;
          if (postId != null) {
            debugPrint('  → Opening comments sheet');
            Future.delayed(const Duration(milliseconds: 300), () {
              if (nav.overlay?.context != null) {
                showCommentsSheet(nav.overlay!.context, postId: postId);
              }
            });
          }
          break;

        // ── Topluluk sohbeti yanıtı ────────────────────────────
        case 'community_reply':
          final crCommunityId = data['community_id'] as String?;
          if (crCommunityId != null && crCommunityId.isNotEmpty) {
            final category = data['category'] as String? ?? 'genel';
            final crTab = category == 'teknik' ? 1 : 0; // genel=0, teknik=1
            debugPrint('  → Opening community chat (tab $crTab / $category) for $crCommunityId');
            _navigateToCommunity(
              nav: nav,
              communityId: crCommunityId,
              initialTab: crTab,
            );
          }
          break;

        // ── Destek talebi ──────────────────────────────────────
        case 'support_new_ticket':
        case 'support_new_comment':
          final stCommunityId = data['community_id'] as String?;
          if (stCommunityId != null && stCommunityId.isNotEmpty) {
            debugPrint('  → Opening community Destek (tab 2) for $stCommunityId');
            _navigateToCommunity(
              nav: nav,
              communityId: stCommunityId,
              initialTab: 2,
            );
          }
          break;

        // ── Popüler Tartışma ────────────────────────────────────
        case 'popular_discussion_changed':
          final popCommunityId = data['community_id'] as String?;
          if (popCommunityId != null && popCommunityId.isNotEmpty) {
            debugPrint('  → Opening popular discussion for $popCommunityId');
            _navigateToCommunity(
              nav: nav,
              communityId: popCommunityId,
              initialTab: 0, // Genelde genel tab'dadır
            );
          }
          break;

        // ── Yeni haber ─────────────────────────────────────────
        case 'news_published':
          debugPrint('  → Switching to Haberler tab (index 1)');
          nav.popUntil((route) => route.isFirst);
          NotificationService.pendingTabIndex.value = 1;
          break;

        case 'new_like':
          debugPrint('  → Navigating to feed/profile');
          break;

        default:
          debugPrint('  ⚠️ Unknown notification type: $type');
      }
    } catch (e, stackTrace) {
      debugPrint('❌ Error handling notification tap: $e');
      debugPrint('Stack trace: $stackTrace');
    }
  }

  /// Supabase'den topluluk bilgisini al ve CommunityChatPage'i aç.
  Future<void> _navigateToCommunity({
    required NavigatorState nav,
    required String communityId,
    required int initialTab,
  }) async {
    try {
      final res = await Supabase.instance.client
          .from('communities')
          .select()
          .eq('id', communityId)
          .maybeSingle();
      if (res == null || !nav.mounted) return;
      nav.push(
        MaterialPageRoute<void>(
          builder: (_) => CommunityChatPage(
            community: res,
            initialTab: initialTab,
          ),
        ),
      );
    } catch (e) {
      debugPrint('❌ Error navigating to community: $e');
    }
  }

  /// Encode notification data to JSON string payload.
  /// JSON format, UUID ve timestamp gibi ':' içeren değerlerde bozulmuyor.
  String _encodePayload(Map<String, dynamic> data) {
    try {
      return jsonEncode(data);
    } catch (_) {
      return '{}';
    }
  }

  /// Decode JSON payload string to map.
  Map<String, dynamic> _decodePayload(String payload) {
    if (payload.isEmpty) return {};
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
      return {};
    } catch (_) {
      return {};
    }
  }

  /// Save FCM token to Supabase
  Future<void> updateToken([String? token]) async {
    try {
      final client = Supabase.instance.client;
      final userId = client.auth.currentUser?.id;
      
      if (userId == null) {
        debugPrint('ℹ️ No logged-in user, skipping FCM token update.');
        return;
      }

      final fcmToken = token ?? await _firebaseMessaging.getToken();
      if (fcmToken == null) {
        debugPrint('⚠️ Cannot update FCM token: token is null');
        return;
      }

      final platform = switch (defaultTargetPlatform) {
        TargetPlatform.iOS => 'ios',
        TargetPlatform.android => 'android',
        TargetPlatform.fuchsia => 'unknown',
        TargetPlatform.linux => 'linux',
        TargetPlatform.macOS => 'macos',
        TargetPlatform.windows => 'windows',
      };

      debugPrint('✍️ Upserting FCM token for user $userId (Platform: $platform)');

      // user_id ve fcm_token ikilisi üzerinden upsert yapıyoruz.
      // Eklenti: updated_at bilgisini de güncelliyoruz.
      await client.from('user_fcm_tokens').upsert({
        'user_id': userId,
        'fcm_token': fcmToken,
        'platform': platform,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id, fcm_token');

      debugPrint('✅ FCM token successfully upserted to Supabase');
    } catch (e) {
      debugPrint('❌ Error updating FCM token: $e');
    }
  }

  /// Delete FCM token from Supabase on logout
  Future<void> deleteToken() async {
    try {
      final client = Supabase.instance.client;
      final userId = client.auth.currentUser?.id;
      if (userId == null) return;

      final fcmToken = await _firebaseMessaging.getToken();
      if (fcmToken == null) return;

      await client
          .from('user_fcm_tokens')
          .delete()
          .match({'user_id': userId, 'fcm_token': fcmToken});
      
      debugPrint('🗑️ FCM token deleted from Supabase');
    } catch (e) {
      debugPrint('❌ Error deleting FCM token: $e');
    }
  }

  /// Cancel subscriptions when needed (though this is a singleton)
  void dispose() {
    _authSubscription?.cancel();
  }
}

/// Background message handler (must be top-level function)
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('🔔 Background message received:');
  debugPrint('  Title: ${message.notification?.title}');
  debugPrint('  Body: ${message.notification?.body}');
}
