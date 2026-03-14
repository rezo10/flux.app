import 'package:flutter/foundation.dart';

import '../supabase_client.dart';

class UserService {
  UserService._();

  static final UserService instance = UserService._();

  /// Engellenen kullanıcıları hafızada tutar; feed bu listeyi kullanarak filtreleme yapar.
  final ValueNotifier<Set<String>> blockedUserIds = ValueNotifier<Set<String>>(<String>{});

  Future<void> loadBlockedUsers(String currentUserId) async {
    final res = await supabase
        .from('blocks')
        .select('blocked_id')
        .eq('blocker_id', currentUserId);
    final list = (res as List<dynamic>).cast<Map<String, dynamic>>();
    final ids = list
        .map((m) => m['blocked_id'] as String?)
        .whereType<String>()
        .toSet();
    blockedUserIds.value = ids;
  }

  void clearBlocked() {
    blockedUserIds.value = <String>{};
  }

  Future<void> blockUser(String currentUserId, String blockedUserId) async {
    await supabase.from('blocks').upsert({
      'blocker_id': currentUserId,
      'blocked_id': blockedUserId,
    });
    final current = blockedUserIds.value;
    blockedUserIds.value = {...current, blockedUserId};
  }

  Future<void> unblockUser(String currentUserId, String blockedUserId) async {
    await supabase
        .from('blocks')
        .delete()
        .eq('blocker_id', currentUserId)
        .eq('blocked_id', blockedUserId);
    final current = blockedUserIds.value;
    final newSet = Set<String>.from(current)..remove(blockedUserId);
    blockedUserIds.value = newSet;
  }
}

