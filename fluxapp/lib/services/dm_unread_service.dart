import 'package:flutter/foundation.dart';

import '../supabase_client.dart';

class DmUnreadService {
  DmUnreadService._();

  static final DmUnreadService instance = DmUnreadService._();

  final ValueNotifier<bool> hasAnyUnreadNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<int> updateTrigger = ValueNotifier<int>(0);

  bool _hasAnyUnread = false;
  DateTime? _lastRefreshAt;

  bool get hasAnyUnread => _hasAnyUnread;

  Future<void> refreshHasAnyUnread({bool force = false}) async {
    final now = DateTime.now().toUtc();
    if (!force &&
        _lastRefreshAt != null &&
        now.difference(_lastRefreshAt!) < const Duration(seconds: 8)) {
      return;
    }
    _lastRefreshAt = now;

    final user = supabase.auth.currentUser;
    if (user == null) {
      _setHasAnyUnread(false);
      return;
    }

    try {
      final response = await supabase.rpc('get_my_dms');
      final rows = (response as List<dynamic>).cast<Map<String, dynamic>>();
      final hasUnread = rows.any((row) {
        final raw = row['unread_count'];
        final count = int.tryParse(raw?.toString() ?? '0') ?? 0;
        return count > 0;
      });
      _setHasAnyUnread(hasUnread);
    } catch (_) {
      // Keep existing value on transient errors.
    }
  }

  void setHasAnyUnread(bool value) {
    _setHasAnyUnread(value);
  }

  void _setHasAnyUnread(bool value) {
    if (_hasAnyUnread == value) return;
    _hasAnyUnread = value;
    hasAnyUnreadNotifier.value = value;
  }
}
