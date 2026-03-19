import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';

/// Topluluk üyelikleri (join/leave + cache).
class CommunityMembershipService {
  CommunityMembershipService._();
  static final CommunityMembershipService instance =
      CommunityMembershipService._();

  final SupabaseClient _supabase = Supabase.instance.client;
  final Map<String, bool> _membershipCache = {};
  final ValueNotifier<int> updateTrigger = ValueNotifier<int>(0);

  String? get _userId => _supabase.auth.currentUser?.id;

  String _cacheKey(String userId, String communityId) =>
      '$userId::$communityId';

  /// UI akıcılığı için sync cache okuma (null => cache yok).
  bool? getCachedMembership(String communityId) {
    final uid = _userId;
    if (uid == null) return null;
    return _membershipCache[_cacheKey(uid, communityId)];
  }

  Future<bool> isMember(String communityId) async {
    final uid = _userId;
    if (uid == null) return false;

    final key = _cacheKey(uid, communityId);
    final cached = _membershipCache[key];
    if (cached != null) return cached;

    final res = await _supabase
        .from('community_members')
        .select('user_id')
        .eq('user_id', uid)
        .eq('community_id', communityId)
        .maybeSingle();

    final value = res != null;
    _membershipCache[key] = value;
    return value;
  }

  Future<void> join(String communityId) async {
    final uid = _userId;
    if (uid == null) return;

    await _supabase.from('community_members').upsert({
      'user_id': uid,
      'community_id': communityId,
    });

    _membershipCache[_cacheKey(uid, communityId)] = true;
    updateTrigger.value++;
  }

  Future<void> leave(String communityId) async {
    final uid = _userId;
    if (uid == null) return;

    await _supabase
        .from('community_members')
        .delete()
        .eq('user_id', uid)
        .eq('community_id', communityId);

    _membershipCache[_cacheKey(uid, communityId)] = false;
    updateTrigger.value++;
  }

  void clearCache() => _membershipCache.clear();
}

