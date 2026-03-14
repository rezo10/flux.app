import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/user_service.dart';
import '../../supabase_client.dart';
import '../../theme.dart';
import '../../widgets/flux_background.dart';
import '../../widgets/flux_default_avatar.dart';

/// Lists users blocked by the current user; allows unblock.
class BlockedUsersPage extends StatefulWidget {
  const BlockedUsersPage({super.key});

  @override
  State<BlockedUsersPage> createState() => _BlockedUsersPageState();
}

class _BlockedUsersPageState extends State<BlockedUsersPage> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    setState(() => _loading = true);
    try {
      final res = await supabase
          .from('user_blocks')
          .select('blocked_id')
          .eq('blocker_id', user.id);
      final list = (res as List<dynamic>).cast<Map<String, dynamic>>();
      final blockedIds = list
          .map((m) => m['blocked_id'] as String?)
          .whereType<String>()
          .toList();
      List<Map<String, dynamic>> rows = list;
      if (blockedIds.isNotEmpty) {
        final profRes = await supabase
            .from('profiles')
            .select('id, nickname, username, full_name, avatar_url')
            .inFilter('id', blockedIds);
        final profiles = (profRes as List<dynamic>).cast<Map<String, dynamic>>();
        final byId = {for (final p in profiles) p['id'] as String?: p};
        rows = list.map((r) {
          final bid = r['blocked_id'] as String?;
          final p = bid != null ? byId[bid] : null;
          return {'blocked_id': bid, 'profile': p};
        }).toList();
      }
      if (mounted) setState(() {
        _rows = rows;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _unblock(String blockedUserId) async {
    final currentUser = Supabase.instance.client.auth.currentUser;
    if (currentUser == null) return;
    final currentUserId = currentUser.id;
    try {
      await Supabase.instance.client
          .from('user_blocks')
          .delete()
          .eq('blocker_id', currentUserId)
          .eq('blocked_id', blockedUserId);
      final current = UserService.instance.blockedUserIds.value;
      UserService.instance.blockedUserIds.value = {...current}..remove(blockedUserId);
      if (!mounted) return;
      setState(() {
        _rows.removeWhere((item) => (item['blocked_id'] as String?) == blockedUserId);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Engel kaldırıldı')),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Engel kaldırılamadı: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top + kToolbarHeight;
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
        ),
        centerTitle: true,
        title: const Text(
          'Engellenenler',
          style: TextStyle(
            color: FluxColors.textPrimary,
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
        ),
        iconTheme: const IconThemeData(color: FluxColors.textPrimary),
      ),
      body: FluxBackground(
        child: Padding(
          padding: EdgeInsets.only(top: topPadding),
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: FluxColors.primaryAction))
              : _rows.isEmpty
                  ? Center(
                      child: Text(
                        'Engellenen kullanıcı yok',
                        style: TextStyle(color: FluxColors.textSecondary, fontSize: 16),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                      itemCount: _rows.length,
                      itemBuilder: (context, index) {
                        final row = _rows[index];
                        final blockedId = row['blocked_id'] as String? ?? '';
                        final profile = row['profile'] as Map<String, dynamic>?;
                        final name = profile?['nickname'] as String? ??
                            profile?['username'] as String? ??
                            profile?['full_name'] as String? ??
                            'Engellenen kullanıcı';
                        return ListTile(
                          leading: FluxDefaultAvatar(
                            radius: 22,
                            accentColor: FluxColors.accentForUserId(blockedId),
                          ),
                          title: Text(
                            name,
                            style: const TextStyle(
                              color: FluxColors.textPrimary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          trailing: TextButton(
                            onPressed: () => _unblock(blockedId),
                            child: const Text('Engeli kaldır', style: TextStyle(color: FluxColors.primaryAction)),
                          ),
                        );
                      },
                    ),
        ),
      ),
    );
  }
}
