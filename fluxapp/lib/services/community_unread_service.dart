import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../supabase_client.dart';

class CommunityUnreadService {
  CommunityUnreadService._();

  static final CommunityUnreadService instance = CommunityUnreadService._();

  static const Duration _activeWindow = Duration(hours: 48);
  static const String _storageKeyPrefix = 'flux_community_read_state_v1';

  final ValueNotifier<bool> hasAnyUnreadNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<int> totalUnreadCountNotifier = ValueNotifier<int>(0);
  final ValueNotifier<int> updateTrigger = ValueNotifier<int>(0);

  bool _hasAnyUnread = false;
  int _totalUnreadCount = 0;
  DateTime? _lastGlobalRefreshAt;

  // In-memory count cache: community_id → unread count
  // Sayfa anlık açılsın diye her fetch sonucu burada saklanır.
  static final Map<String, int> _countCache = {};
  static final Map<String, bool> _replyCache = {};
  static DateTime? _lastCountCacheAt;

  bool get hasAnyUnread => _hasAnyUnread;
  int get totalUnreadCount => _totalUnreadCount;

  Future<void> markCommunityRead({
    required String communityId,
    DateTime? seenMessageAt,
  }) async {
    final id = communityId.trim();
    if (id.isEmpty) return;

    final now = DateTime.now().toUtc();
    final safeSeenAt = (seenMessageAt ?? now).toUtc();
    final current = await _readState();
    final prev = current[id];
    final prevSeen = _parseUtc(prev?['lastSeenMessageAt']);
    final mergedSeen = (prevSeen != null && prevSeen.isAfter(safeSeenAt))
        ? prevSeen
        : safeSeenAt;

    current[id] = {
      'lastVisitedAt': now.toIso8601String(),
      'lastSeenMessageAt': mergedSeen.toIso8601String(),
    };
    await _writeState(current);

    // Fast local optimistic update; network-backed refresh runs after.
    _setHasAnyUnreadValue(false, onlyIfUnknown: true);
    await refreshHasAnyUnread(force: true);
  }

  Future<void> refreshHasAnyUnread({bool force = false}) async {
    final now = DateTime.now().toUtc();
    if (!force &&
        _lastGlobalRefreshAt != null &&
        now.difference(_lastGlobalRefreshAt!) < const Duration(seconds: 12)) {
      return;
    }
    _lastGlobalRefreshAt = now;

    final rows = await _readState();
    final activeCommunityIds = rows.entries
        .where((e) {
          final visitedAt = _parseUtc(e.value['lastVisitedAt']);
          if (visitedAt == null) return false;
          return now.difference(visitedAt) <= _activeWindow;
        })
        .map((e) => e.key)
        .toList();

    if (activeCommunityIds.isEmpty) {
      _setHasAnyUnreadValue(false);
      return;
    }

    final unreadMap = await getUnreadMapForCommunityIds(activeCommunityIds);
    bool hasFavUnread = false;

    if (unreadMap.containsValue(true)) {
      final prefs = await SharedPreferences.getInstance();
      final favListStr = prefs.getStringList('fav_models') ?? [];
      final favSet = <String>{};
      for (final str in favListStr) {
        try {
          final decoded = jsonDecode(str) as Map;
          final b = decoded['brand']?['name']?.toString() ?? '';
          final m = decoded['model']?['name']?.toString() ?? '';
          if (b.isNotEmpty && m.isNotEmpty) favSet.add('${b}_$m');
        } catch (_) {}
      }

      if (favSet.isNotEmpty || true) { // Always check for global chats
        final unreadCountMap = await getUnreadCountMapForCommunityIds(activeCommunityIds);
        final unreadCommunityIds = unreadCountMap.entries.where((e) => e.value > 0).map((e) => e.key).toList();
        
        if (unreadCommunityIds.isNotEmpty) {
           try {
             final res = await supabase.from('communities').select('id, brand, model').inFilter('id', unreadCommunityIds);
             int totalCount = 0;
             bool hasFav = false;
             
             for (final row in res as List) {
               final id = row['id']?.toString() ?? '';
               final b = row['brand']?.toString() ?? '';
               final m = row['model']?.toString() ?? '';
               final count = unreadCountMap[id] ?? 0;

               // Favorilerde var mı?
               if (favSet.contains('${b}_$m')) {
                   hasFav = true;
                   totalCount += count;
               } 
               // Veya Genel markasına mı ait? (Genel Sohbet veya Popüler Tartışma)
               else if (b == 'Genel') {
                 hasFav = true;
                 totalCount += count;
               }
             }
             hasFavUnread = hasFav;
             _totalUnreadCount = totalCount;
             totalUnreadCountNotifier.value = totalCount;
           } catch (_) {}
        } else {
          _totalUnreadCount = 0;
          totalUnreadCountNotifier.value = 0;
        }
      }
    } else {
      _totalUnreadCount = 0;
      totalUnreadCountNotifier.value = 0;
    }

    _setHasAnyUnreadValue(hasFavUnread);
  }

  Future<DateTime?> getLastSeenMessageAt(String communityId) async {
    final id = communityId.trim();
    if (id.isEmpty) return null;
    final state = await _readState();
    final row = state[id];
    if (row == null) return null;
    final raw = row['lastSeenMessageAt'] ?? row['lastVisitedAt'];
    return _parseUtc(raw);
  }

  Future<Map<String, bool>> getUnreadMapForCommunityIds(
    List<String> communityIds,
  ) async {
    final countMap = await getUnreadCountMapForCommunityIds(communityIds);
    return countMap.map((k, v) => MapEntry(k, v > 0));
  }

  /// Returns whether the user has unread replies per community.
  Future<Map<String, bool>> getUnreadReplyMapForCommunityIds(
    List<String> communityIds,
  ) async {
    final ids = communityIds.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (ids.isEmpty) return {};

    final cached = <String, bool>{};
    for (final id in ids) {
      cached[id] = _replyCache[id] ?? false;
    }
    return cached;
  }

  /// Returns unread message count per community (max 100 for perf; display cap is 99+).
  /// Cache'den anında döner, arka planda Supabase'den günceller.
  Future<Map<String, int>> getUnreadCountMapForCommunityIds(
    List<String> communityIds,
  ) async {
    final ids = communityIds.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (ids.isEmpty) return {};

    // Önce cache'den anlık dön
    final cached = <String, int>{};
    for (final id in ids) {
      cached[id] = _countCache[id] ?? 0;
    }

    // Arka planda Supabase'den gerçek sayıları çek ve cache'i güncelle
    _fetchAndCacheCounts(ids);

    return cached;
  }

  /// Gerçek sayıları Supabase'den çekip cache'e yazar.
  Future<void> _fetchAndCacheCounts(List<String> ids) async {
    final now = DateTime.now().toUtc();
    final state = await _readState();
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return;

    for (final communityId in ids) {
      final row = state[communityId];
      if (row == null) {
        _countCache[communityId] = 0;
        _replyCache[communityId] = false;
        continue;
      }
      final visitedAt = _parseUtc(row['lastVisitedAt']);
      if (visitedAt == null || now.difference(visitedAt) > _activeWindow) {
        _countCache[communityId] = 0;
        _replyCache[communityId] = false;
        continue;
      }
      final since = _parseUtc(row['lastSeenMessageAt']) ?? visitedAt;
      try {
        final res = await supabase
            .from('messages')
            .select('id, reply_to_message_id')
            .eq('community_id', communityId)
            .neq('profile_id', userId)
            .gt('created_at', since.toIso8601String())
            .limit(100);
            
        final list = List<Map<String, dynamic>>.from(res as List);
        _countCache[communityId] = list.length;
        
        bool hasMyReply = false;
        final replyIds = list.map((e) => e['reply_to_message_id']?.toString()).whereType<String>().where((s) => s.isNotEmpty).toList();
        if (replyIds.isNotEmpty) {
           final checkRes = await supabase.from('messages').select('id').inFilter('id', replyIds).eq('profile_id', userId).limit(1);
           if ((checkRes as List).isNotEmpty) {
               hasMyReply = true;
           }
        }
        _replyCache[communityId] = hasMyReply;
      } catch (_) {
        // Cache'deki değeri koru
      }
    }
    _lastCountCacheAt = now;
  }

  Future<Map<String, Map<String, String>>> _readState() async {
    try {
      final userId = supabase.auth.currentUser?.id;
      if (userId == null || userId.trim().isEmpty) return {};
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKeyForUser(userId));
      if (raw == null || raw.trim().isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final mapped = <String, Map<String, String>>{};
      decoded.forEach((key, value) {
        if (key is! String || value is! Map) return;
        final lastVisitedAt = value['lastVisitedAt']?.toString();
        final lastSeenMessageAt = value['lastSeenMessageAt']?.toString();
        mapped[key] = {
          if (lastVisitedAt != null) 'lastVisitedAt': lastVisitedAt,
          if (lastSeenMessageAt != null) 'lastSeenMessageAt': lastSeenMessageAt,
        };
      });
      return mapped;
    } catch (_) {
      return {};
    }
  }

  Future<void> _writeState(Map<String, Map<String, String>> state) async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null || userId.trim().isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKeyForUser(userId), jsonEncode(state));
  }

  DateTime? _parseUtc(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final dt = DateTime.tryParse(raw);
    return dt?.toUtc();
  }

  void _setHasAnyUnreadValue(bool value, {bool onlyIfUnknown = false}) {
    if (onlyIfUnknown && _lastGlobalRefreshAt != null) return;
    if (_hasAnyUnread == value) return;
    _hasAnyUnread = value;
    hasAnyUnreadNotifier.value = value;
  }

  String _storageKeyForUser(String userId) => '$_storageKeyPrefix:$userId';
}
