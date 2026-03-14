import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../supabase_client.dart';

class SupportUnreadService {
  SupportUnreadService._();
  static final SupportUnreadService instance = SupportUnreadService._();

  static const String _storageKeyPrefix = 'flux_support_read_state_v1';
  final ValueNotifier<bool> hasAnyUnreadNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<int> updateTrigger = ValueNotifier<int>(0);

  bool _hasAnyUnread = false;
  DateTime? _lastGlobalRefreshAt;

  bool get hasAnyUnread => _hasAnyUnread;

  /// Tüm ticket okuma durumunu şu an olarak damgala ve badge'i sıfırla.
  Future<void> resetAllReadState() async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return;

    try {
      final myTicketsRes = await supabase
          .from('support_posts')
          .select('id')
          .eq('profile_id', userId);

      final myCommentsRes = await supabase
          .from('support_post_comments')
          .select('support_post_id')
          .eq('profile_id', userId);

      final now = DateTime.now().toUtc().toIso8601String();
      final Map<String, Map<String, String>> newState = {};

      for (final row
          in (myTicketsRes as List<dynamic>).cast<Map<String, dynamic>>()) {
        final id = row['id'] as String;
        newState[id] = {'lastVisitedAt': now, 'lastSeenMessageAt': now};
      }
      for (final row
          in (myCommentsRes as List<dynamic>).cast<Map<String, dynamic>>()) {
        final id = row['support_post_id'] as String;
        newState.putIfAbsent(
            id, () => {'lastVisitedAt': now, 'lastSeenMessageAt': now});
      }

      await _writeState(newState);
      _setHasAnyUnreadValue(false);
      _lastGlobalRefreshAt = null;
    } catch (e) {
      debugPrint('SupportUnreadService.resetAllReadState error: $e');
    }
  }

  Future<void> markTicketRead({
    required String ticketId,
    DateTime? seenMessageAt,
  }) async {
    final id = ticketId.trim();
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

    _setHasAnyUnreadValue(false, onlyIfUnknown: true);
    await refreshHasAnyUnread(force: true);
  }

  /// Verilen community ID listesi için hangi community'nin okunmamış destek talebi
  /// yorumu olduğunu döndürür: { communityId: bool }
  Future<Map<String, bool>> getUnreadSupportMapForCommunityIds(
      List<String> communityIds) async {
    final result = <String, bool>{for (final id in communityIds) id: false};
    final userId = supabase.auth.currentUser?.id;
    if (userId == null || communityIds.isEmpty) return result;

    try {
      // 1. Bu community'lerdeki tüm ticket'ları çek (community_id ile)
      final ticketsRes = await supabase
          .from('support_posts')
          .select('id, created_at, community_id, profile_id')
          .inFilter('community_id', communityIds);

      final tickets =
          (ticketsRes as List<dynamic>).cast<Map<String, dynamic>>();
      if (tickets.isEmpty) return result;

      // ticket_id → {community_id, created_at}
      final Map<String, String> ticketToCommunity = {};
      final Map<String, DateTime> ticketCreatedAt = {};
      for (final t in tickets) {
        final id = t['id'] as String? ?? '';
        final cid = t['community_id'] as String? ?? '';
        final createdAt = _parseUtc(t['created_at'] as String?);
        if (id.isEmpty || cid.isEmpty) continue;
        ticketToCommunity[id] = cid;
        if (createdAt != null) ticketCreatedAt[id] = createdAt;
      }

      final allTicketIds = ticketToCommunity.keys.toList();
      if (allTicketIds.isEmpty) return result;

      // 2. Kullanıcının bu ticket'lara yaptığı yorumları çek (katılım tespiti)
      final myCommentsRes = await supabase
          .from('support_post_comments')
          .select('support_post_id, created_at')
          .inFilter('support_post_id', allTicketIds)
          .eq('profile_id', userId)
          .order('created_at', ascending: false);

      // ticket_id → kullanıcının son yorum tarihi
      final Map<String, DateTime> myLastCommentAt = {};
      for (final row
          in (myCommentsRes as List<dynamic>).cast<Map<String, dynamic>>()) {
        final tid = row['support_post_id'] as String? ?? '';
        final t = _parseUtc(row['created_at'] as String?);
        if (tid.isEmpty || t == null) continue;
        if (!myLastCommentAt.containsKey(tid) ||
            t.isAfter(myLastCommentAt[tid]!)) {
          myLastCommentAt[tid] = t;
        }
      }

      // 3. Tickets where user is owner OR participant
      final Set<String> relevantTickets = {
        // sahip olduğu ticket'lar
        ...tickets
            .where((t) => t['profile_id'] == userId)
            .map((t) => t['id'] as String? ?? '')
            .where((id) => id.isNotEmpty),
        // yorum yaptığı ticket'lar
        ...myLastCommentAt.keys,
      };

      if (relevantTickets.isEmpty) return result;

      final state = await _readState();

      // 4. Bu ticket'lara başkalarının yazdığı yorumları kontrol et
      final othersCommentsRes = await supabase
          .from('support_post_comments')
          .select('support_post_id, created_at')
          .inFilter('support_post_id', relevantTickets.toList())
          .neq('profile_id', userId)
          .order('created_at', ascending: false);

      final othersComments =
          (othersCommentsRes as List<dynamic>).cast<Map<String, dynamic>>();

      for (final comment in othersComments) {
        final tid = comment['support_post_id'] as String? ?? '';
        final cTime = _parseUtc(comment['created_at'] as String?);
        if (tid.isEmpty || cTime == null) continue;

        final communityId = ticketToCommunity[tid];
        if (communityId == null) continue;

        // Zaten unread işaretliyse atla
        if (result[communityId] == true) continue;

        final stateRow = state[tid];
        DateTime? seenAt;

        if (stateRow != null) {
          // Ticket detayına daha önce girilmiş
          seenAt = _parseUtc(stateRow['lastSeenMessageAt']) ??
              _parseUtc(stateRow['lastVisitedAt']);
        } else if (myLastCommentAt.containsKey(tid)) {
          // Ticket'a yorum yapmış ama detay sayfasını açmamış
          // → son kendi yorumunu seenAt olarak kullan
          seenAt = myLastCommentAt[tid];
        } else {
          // Sadece sahip olduğu ticket, hiç açmamış → ticket created_at referans
          seenAt = ticketCreatedAt[tid];
        }

        if (seenAt != null && cTime.isAfter(seenAt)) {
          result[communityId] = true;
        }
      }
    } catch (e) {
      debugPrint('SupportUnreadService.getUnreadSupportMapForCommunityIds: $e');
    }

    return result;
  }

  Future<void> refreshHasAnyUnread({bool force = false}) async {
    final now = DateTime.now().toUtc();
    if (!force &&
        _lastGlobalRefreshAt != null &&
        now.difference(_lastGlobalRefreshAt!) < const Duration(seconds: 12)) {
      return;
    }
    _lastGlobalRefreshAt = now;

    final userId = supabase.auth.currentUser?.id;
    if (userId == null) {
      _setHasAnyUnreadValue(false);
      return;
    }

    try {
      // 1. Kullanıcının sahip olduğu ticket'lar
      final myTicketsRes = await supabase
          .from('support_posts')
          .select('id, created_at')
          .eq('profile_id', userId);

      // 2. Kullanıcının yorum yaptığı ticket'lar + son yorum tarihi
      final myCommentsRes = await supabase
          .from('support_post_comments')
          .select('support_post_id, created_at')
          .eq('profile_id', userId)
          .order('created_at', ascending: false);

      final Map<String, DateTime> ticketCreatedAt = {};
      for (final row
          in (myTicketsRes as List<dynamic>).cast<Map<String, dynamic>>()) {
        final id = row['id'] as String;
        final createdAt = _parseUtc(row['created_at'] as String?);
        if (createdAt != null) ticketCreatedAt[id] = createdAt;
      }

      // ticket_id → kullanıcının son yorum tarihi (katılımcı tespiti için)
      final Map<String, DateTime> myLastCommentAt = {};
      final Set<String> participatedTicketIds = {};
      for (final row
          in (myCommentsRes as List<dynamic>).cast<Map<String, dynamic>>()) {
        final tid = row['support_post_id'] as String? ?? '';
        final t = _parseUtc(row['created_at'] as String?);
        if (tid.isEmpty) continue;
        participatedTicketIds.add(tid);
        if (t != null &&
            (!myLastCommentAt.containsKey(tid) ||
                t.isAfter(myLastCommentAt[tid]!))) {
          myLastCommentAt[tid] = t;
        }
      }

      final Set<String> ticketIds = {
        ...ticketCreatedAt.keys,
        ...participatedTicketIds,
      };

      if (ticketIds.isEmpty) {
        _setHasAnyUnreadValue(false);
        return;
      }

      final state = await _readState();
      bool hasUnread = false;

      // Başkaları tarafından yazılmış yorumları kontrol et
      final allCommentsRes = await supabase
          .from('support_post_comments')
          .select('support_post_id, created_at')
          .inFilter('support_post_id', ticketIds.toList())
          .neq('profile_id', userId)
          .order('created_at', ascending: false);

      final comments =
          (allCommentsRes as List<dynamic>).cast<Map<String, dynamic>>();

      for (final comment in comments) {
        final tid = comment['support_post_id'] as String;
        final cTime = _parseUtc(comment['created_at'] as String?);
        if (cTime == null) continue;

        final stateRow = state[tid];
        DateTime? seenAt;

        if (stateRow != null) {
          // Ticket detayına daha önce girilmiş
          seenAt = _parseUtc(stateRow['lastSeenMessageAt']) ??
              _parseUtc(stateRow['lastVisitedAt']);
        } else if (myLastCommentAt.containsKey(tid)) {
          // Yorum yapmış ama detay sayfasını açmamış → kendi son yorumu referans
          seenAt = myLastCommentAt[tid];
        } else {
          // Sadece sahip, hiç açmamış → ticket oluşturulma tarihi referans
          seenAt = ticketCreatedAt[tid];
        }

        // seenAt == null → güvenli fallback: unread sayma
        if (seenAt != null && cTime.isAfter(seenAt)) {
          hasUnread = true;
          break;
        }
      }

      _setHasAnyUnreadValue(hasUnread);
    } catch (e) {
      debugPrint('SupportUnreadService error: $e');
    }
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
