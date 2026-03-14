import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../supabase_client.dart';

/// Global presence service: tracks which users are online via Supabase Realtime.
class PresenceService {
  PresenceService._internal();
  static final PresenceService instance = PresenceService._internal();

  /// Reactive set of online user IDs.
  final ValueNotifier<Set<String>> onlineUserIds = ValueNotifier<Set<String>>(<String>{});

  RealtimeChannel? _channel;
  bool _initialized = false;

  /// Initialize the global presence channel.
  ///
  /// Safe to call multiple times; only the first call does real work.
  Future<void> init() async {
    if (_initialized) return;
    final user = supabase.auth.currentUser;
    if (user == null) return;

    _initialized = true;

    _channel = supabase
        .channel(
          'global_presence',
          opts: const RealtimeChannelConfig(self: true),
        )
      ..onPresenceSync((dynamic syncPayload) {
        _refreshOnlineFromState();
      });

    _channel!.subscribe((status, [ref]) {
      if (status == RealtimeSubscribeStatus.subscribed) {
        _channel!.track({'profile_id': user.id});
      }
    });
  }

  /// Refresh [onlineUserIds] based on the current presence state.
  void _refreshOnlineFromState() {
    final ch = _channel;
    if (ch == null) return;
    
    final Set<String> online = <String>{};
    try {
      final rawState = ch.presenceState();
      for (final state in rawState) {
        for (final p in state.presences) {
          final payload = p.payload;
          if (payload is Map && payload.containsKey('profile_id')) {
             online.add(payload['profile_id'] as String);
          }
        }
      }
    } catch (e) {
      debugPrint('Presence sync decode error: $e');
    }
    
    onlineUserIds.value = online;
  }

  /// Dispose the presence channel (e.g. on logout).
  Future<void> dispose() async {
    _initialized = false;
    onlineUserIds.value = <String>{};
    if (_channel != null) {
      try {
        await _channel!.unsubscribe();
        supabase.removeChannel(_channel!);
      } catch (_) {
        // ignore errors on dispose
      }
      _channel = null;
    }
  }
}

