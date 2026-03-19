import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase/supabase.dart';

import '../../supabase_client.dart';
import '../../services/presence_service.dart';
import '../../theme.dart';
import '../../services/community_unread_service.dart';
import '../../services/support_unread_service.dart';
import '../../services/sound_service.dart';
import '../../services/message_service.dart';
import '../../widgets/chat_input_bar.dart';
import '../../widgets/flux_background.dart';
import '../../widgets/flux_default_avatar.dart';
import '../../widgets/spinning_flux_logo.dart';
import '../../widgets/typing_indicator.dart';
import '../profile/profile_page.dart';
import 'community_mock_data.dart';
import '../../services/content_filter_service.dart';
import '../../services/user_service.dart';
import '../../widgets/ugc_report_dialog.dart';
import '../../services/community_membership_service.dart';

/// Real-time community chat: TabBar (Genel/Teknik/Destek), Supabase messages
/// stream, send with user_id/category. Silent Luxury theme; sender label (email/id).
class CommunityChatPage extends StatefulWidget {
  final Map<String, dynamic> community;
  final int initialTab;
  final String? initialMessageId;
  final String? initialTicketId;

  const CommunityChatPage({
    super.key,
    required this.community,
    this.initialTab = 0,
    this.initialMessageId,
    this.initialTicketId,
  });

  @override
  State<CommunityChatPage> createState() => _CommunityChatPageState();
}

class _CommunityChatPageState extends State<CommunityChatPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _destekRefreshTrigger = 0;

  static const List<String> _tabLabels = ['Genel', 'Teknik', 'Destek'];

  String? _popularTopic;

  /// Global presence listener for online count.
  VoidCallback? _presenceListener;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 2),
    );
    _tabController.addListener(() => setState(() {}));
    _loadSupportAlertPreference();
    if (_isPopularDiscussion) {
      _loadPopularTopic();
    }
    _loadSupportUnreadCount();
    _loadMembershipInfo();
    // Global presence: kullanıcı uygulamada herhangi bir yerdeyken çevrimiçi say.
    PresenceService.instance.init();
    _presenceListener = () {
      if (!mounted) return;
      final online = PresenceService.instance.onlineUserIds.value;
      setState(() {
        _onlineCount = _memberIds.isEmpty
            ? 0
            : _memberIds.intersection(online).length;
      });
    };
    PresenceService.instance.onlineUserIds.addListener(_presenceListener!);
    SupportUnreadService.instance.updateTrigger
        .addListener(_loadSupportUnreadCount);

    // Bildirimden gelen "yanıt" için ilgili mesaja kaydır.
    if (widget.initialMessageId != null && widget.initialTab != 2) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (widget.initialTab == 0) {
          _genelKey.currentState?.scrollToMessageId(widget.initialMessageId!);
        } else if (widget.initialTab == 1) {
          _teknikKey.currentState?.scrollToMessageId(widget.initialMessageId!);
        }
      });
    }
  }

  Future<void> _loadSupportUnreadCount() async {
    final cid = _communityId;
    if (cid == null) return;
    final count = await SupportUnreadService.instance.getUnreadSupportCountForCommunity(cid);
    if (mounted) {
      setState(() => _supportUnreadCount = count);
      if (count > 0 && !_hasShownSupportHint && !_isGlobalChat) {
        _hasShownSupportHint = true;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 4),
            content: Text(
              'Sağdaki turuncu bildirim ikonuna dokunarak Destek sekmesindeki yeni talepleri görebilirsin.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _loadPopularTopic() async {
    final cid = _communityId;
    if (cid == null) return;
    try {
      final res = await supabase.from('communities').select('topic').eq('id', cid).maybeSingle();
      if (res != null && res['topic'] != null && mounted) {
        setState(() {
          _popularTopic = res['topic'] as String;
        });
      }
    } catch (e) {
      debugPrint('Error loading topic: $e');
    }
  }

  // Per-community presence kanalına artık gerek yok; global PresenceService kullanılıyor.
  Future<void> _loadMembershipInfo() async {
    final cid = _communityId;
    final user = supabase.auth.currentUser;
    if (cid == null || user == null) return;

    final membershipSvc = CommunityMembershipService.instance;
    var isMember = await membershipSvc.isMember(cid);

    try {
      final res = await supabase
          .from('community_members')
          .select('user_id')
          .eq('community_id', cid);
      if (!mounted) return;
      var list = res as List;

      // Eğer üye değilse ve tabloda kaydı yoksa: otomatik katıl + hoş geldin
      if (!isMember) {
        await membershipSvc.join(cid);
        isMember = true;
        list = List.from(list)..add({'user_id': user.id});
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              duration: Duration(milliseconds: 1500),
              content: Text('⚡ Topluluğa katıldınız!'),
            ),
          );
        }
      }

      if (mounted) {
        final ids = list
            .map((e) => (e['user_id'] ?? '').toString())
            .where((id) => id.isNotEmpty)
            .toSet();
        setState(() {
          _isMember = isMember;
          _memberCount = ids.length;
          _memberIds = ids;
          _hasMembershipLoaded = true;
          // Global presence ile anlık çevrimiçi sayısını da güncelle
          final online = PresenceService.instance.onlineUserIds.value;
          _onlineCount = _memberIds.intersection(online).length;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isMember = isMember;
        _hasMembershipLoaded = true;
      });
    }
  }

  @override
  void dispose() {
    SupportUnreadService.instance.updateTrigger
        .removeListener(_loadSupportUnreadCount);
    if (_presenceListener != null) {
      PresenceService.instance.onlineUserIds
          .removeListener(_presenceListener!);
    }
    _tabController.dispose();
    super.dispose();
  }

  String? get _supportAlertStorageKey {
    final uid = supabase.auth.currentUser?.id;
    final cid = _communityId;
    if (uid == null || uid.isEmpty || cid == null || cid.isEmpty) return null;
    return '$_supportAlertPrefPrefix:$uid:$cid';
  }

  Future<void> _loadSupportAlertPreference() async {
    final key = _supportAlertStorageKey;
    if (key == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final enabled = prefs.getBool(key) ?? false;
      if (!mounted) return;
      setState(() => _supportAlertsEnabled = enabled);
    } catch (_) {}
  }

  Future<void> _toggleSupportAlert() async {
    if (_supportAlertsLoading) return;
    final key = _supportAlertStorageKey;
    final communityId = _communityId;
    final user = supabase.auth.currentUser;
    if (key == null || communityId == null || user == null) return;
    setState(() => _supportAlertsLoading = true);
    final next = !_supportAlertsEnabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, next);

      // Backend ile senkronize et: support_watchers tablosu
      if (next) {
        // Yıldız açıldı → support_watchers upsert
        await supabase.from('support_watchers').upsert({
          'community_id': communityId,
          'profile_id': user.id,
        });
      } else {
        // Yıldız kapandı → support_watchers delete
        await supabase
            .from('support_watchers')
            .delete()
            .eq('community_id', communityId)
            .eq('profile_id', user.id);
      }

      if (!mounted) return;
      setState(() => _supportAlertsEnabled = next);
      if (next) {
        showFluxSnackBar(
          context,
          const SnackBar(
            duration: Duration(seconds: 5),
            content: Text(
              'Yeni destek talebi eklenmesi durumunda bildirim alacaksınız. Yardımalaşmaya devam !',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _supportAlertsLoading = false);
    }
  }

  /// Sohbet başlığı: sadece model adı (örn. T10X, Model Y) — minimal, premium
  String get _displayTitle {
    final model = widget.community['model'] as String?;
    if (model != null && model.trim().isNotEmpty) return model.trim();
    final name = widget.community['name'] as String?;
    if (name != null && name.trim().isNotEmpty) return name.trim();
    return 'Topluluk';
  }

  bool get _isGlobalChat {
    final brand = (widget.community['brand'] as String? ?? '').trim();
    return brand == 'Genel';
  }

  bool get _isPopularDiscussion {
    return _isGlobalChat && (widget.community['model'] as String? ?? '').trim() == 'Popüler Tartışma';
  }

  String get _globalChatTitleWithEmoji {
    final model = (widget.community['model'] as String? ?? '').trim();
    if (model == 'Genel Sohbet') return '⚡ Genel Sohbet';
    if (model == 'Popüler Tartışma') return '🔥 Popüler Tartışma';
    return model;
  }

  /// Marka logoları artık yerel assetlerden kullanılmıyor.
  String? get _brandLogoAsset {
    return null;
  }

  String? get _imageUrl => widget.community['image_url'] as String?;

  /// community_id: id int veya String olarak gelebilir; tüm modeller için dinamik.
  String? get _communityId {
    final id = widget.community['id'];
    if (id == null) return null;
    final s = id.toString().trim();
    return s.isEmpty ? null : s;
  }

  final GlobalKey<_ChannelChatState> _genelKey = GlobalKey<_ChannelChatState>();
  final GlobalKey<_ChannelChatState> _teknikKey =
      GlobalKey<_ChannelChatState>();
  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;
  bool _supportAlertsEnabled = false;
  bool _supportAlertsLoading = false;
  int _supportUnreadCount = 0;
  bool _hasShownSupportHint = false;
  static const String _supportAlertPrefPrefix = 'flux_support_alerts_v1';

  bool _isMember = true;
  int _memberCount = 0;
  int _onlineCount = 0;
  Set<String> _memberIds = <String>{};
  bool _hasMembershipLoaded = false;

  @override
  Widget build(BuildContext context) {
    // Popüler tartışmaya özel 'Konu' barı yüksekliği
    final double extraHeaderHeight = _isPopularDiscussion ? 38.0 : 0.0;
    final topPadding = MediaQuery.of(context).padding.top + kToolbarHeight + 48 + extraHeaderHeight;
    return PopScope(
      canPop: true,
      onPopInvoked: (didPop) {
        if (didPop) return;
        if (_isSearching) {
          setState(() {
            _isSearching = false;
            _searchController.clear();
            _genelKey.currentState?.clearSearch();
            _teknikKey.currentState?.clearSearch();
          });
        } else {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        backgroundColor: Colors.transparent,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          systemOverlayStyle: SystemUiOverlayStyle.light,
          flexibleSpace: ClipRect(
            child: ShaderMask(
              shaderCallback: (rect) {
                // Sadece blur yoğunluğu yukarı doğru artsın, renksiz kalsın.
                return const LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black,
                  ],
                  stops: [0.0, 1.0],
                ).createShader(rect);
              },
              blendMode: BlendMode.dstIn,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18.0, sigmaY: 18.0),
                child: Container(color: Colors.transparent),
              ),
            ),
          ),
          leading: FluxPillBackButton(
            isClose: _isSearching,
            onPressed: () {
              if (_isSearching) {
                setState(() {
                  _isSearching = false;
                  _searchController.clear();
                  _genelKey.currentState?.clearSearch();
                  _teknikKey.currentState?.clearSearch();
                });
              } else {
                Navigator.of(context).pop();
              }
            },
          ),
          title: _isSearching
              ? SizedBox(
                  height: 36,
                  child: TextField(
                    controller: _searchController,
                    autofocus: true,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                    ),
                    cursorColor: FluxColors.primaryAction,
                    decoration: InputDecoration(
                      hintText: 'Mesajlarda ara...',
                      hintStyle: TextStyle(
                        color: Colors.white.withOpacity(0.7),
                        fontSize: 14,
                      ),
                      border: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    onChanged: (value) {
                      final q = value.trim();
                      if (_isGlobalChat || _tabController.index == 0) {
                        _genelKey.currentState?.setSearchQuery(q);
                      } else if (!_isGlobalChat && _tabController.index == 1) {
                        _teknikKey.currentState?.setSearchQuery(q);
                      }
                    },
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.06),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.20),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF3DFF7A),
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF3DFF7A)
                                          .withOpacity(0.7),
                                      blurRadius: 8,
                                      spreadRadius: 0.5,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  _isGlobalChat
                                      ? _globalChatTitleWithEmoji
                                      : _displayTitle,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white.withOpacity(0.97),
                                    letterSpacing: 0.2,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Builder(
                      builder: (context) {
                        const style = TextStyle(
                          fontSize: 11,
                          color: Colors.white70,
                          fontWeight: FontWeight.w400,
                        );
                        final onlineText = _hasMembershipLoaded
                            ? '$_onlineCount çevrimiçi'
                            : 'Yükleniyor...';
                        final memberText = _hasMembershipLoaded
                            ? '$_memberCount üye  •  '
                            : 'Yükleniyor...  •  ';
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('👥 ', style: style),
                            Text(memberText, style: style),
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: const Color(0xFF3DFF7A),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF3DFF7A)
                                        .withOpacity(0.7),
                                    blurRadius: 8,
                                    spreadRadius: 0.5,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(onlineText, style: style),
                          ],
                        );
                      },
                    ),
                  ],
                ),
          actions: [
            // Üç nokta menüsü: büyüteçle aynı ölçüde, premium pill
            Padding(
              padding: const EdgeInsets.only(right: 10, top: 6, bottom: 6),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                  child: Container(
                    height: 36,
                    width: 36,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.white.withOpacity(0.14),
                          Colors.white.withOpacity(0.04),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withOpacity(0.30),
                        width: 1.3,
                      ),
                    ),
                    child: PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      color: Colors.black.withOpacity(0.82),
                      elevation: 8,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      iconSize: 0, // icon'u gizliyoruz, child kullanıyoruz
                      splashRadius: 22,
                      onSelected: (value) async {
                        if (value == 'leave') {
                          final cid = _communityId;
                          final user = supabase.auth.currentUser;
                          if (cid != null && user != null) {
                            await CommunityMembershipService.instance
                                .leave(cid);
                          }
                          if (mounted) {
                            Navigator.of(context).pop();
                          }
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem<String>(
                          value: 'leave',
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0xFFFF5B5B),
                                      Color(0xFFFF3040),
                                    ],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          const Color(0xFFFF3B3B).withOpacity(0.45),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.logout_rounded,
                                  size: 16,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Text(
                                'Ayrıl',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      child: Center(
                        child: Icon(
                          Icons.more_horiz_rounded,
                          color: Colors.white.withOpacity(0.96),
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_isSearching)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: Colors.grey.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white24, width: 0.5),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.keyboard_arrow_up, size: 18),
                          color: Colors.white,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () {
                            if (_isGlobalChat || _tabController.index == 0) {
                              _genelKey.currentState?._prevMatch();
                            } else if (!_isGlobalChat && _tabController.index == 1) {
                              _teknikKey.currentState?._prevMatch();
                            }
                          },
                        ),
                        Builder(
                          builder: (context) {
                            int current = 0;
                            int total = 0;
                            if ((_isGlobalChat || _tabController.index == 0) &&
                                _genelKey.currentState != null) {
                              total =
                                  _genelKey.currentState!._matchIndices.length;
                              if (total > 0) {
                                current =
                                    _genelKey.currentState!._currentMatchIndex +
                                        1;
                              }
                            } else if (!_isGlobalChat && _tabController.index == 1 &&
                                _teknikKey.currentState != null) {
                              total =
                                  _teknikKey.currentState!._matchIndices.length;
                              if (total > 0) {
                                current = _teknikKey
                                        .currentState!._currentMatchIndex +
                                    1;
                              }
                            }
                            return Text(
                              '${current} / ${total}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            );
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                          color: Colors.white,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () {
                            if (_isGlobalChat || _tabController.index == 0) {
                              _genelKey.currentState?._nextMatch();
                            } else if (!_isGlobalChat && _tabController.index == 1) {
                              _teknikKey.currentState?._nextMatch();
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(right: 12, top: 6, bottom: 6),
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      if (_isSearching) {
                        _isSearching = false;
                        _searchController.clear();
                        _genelKey.currentState?.clearSearch();
                        _teknikKey.currentState?.clearSearch();
                      } else {
                        _isSearching = true;
                      }
                    });
                  },
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                      child: Container(
                        height: 38,
                        width: 38,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: Colors.white.withOpacity(0.05),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.28),
                            width: 1.4,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.search_rounded,
                          size: 19,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
                ),
          ],
        ),
        body: SizedBox.expand(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusScope.of(context).unfocus(),
            child: _buildPremiumChatBackground(
              _communityId == null || _communityId!.isEmpty
                  ? const Center(
                      child: Text(
                        'Topluluk bilgisi eksik.',
                        style: TextStyle(color: FluxColors.textSecondary),
                      ),
                    )
                  : Stack(
                      children: [
                        if (_isGlobalChat)
                          _ChannelChat(
                            key: _genelKey,
                            communityId: _communityId!,
                            category: 'genel',
                            topPadding: topPadding,
                          )
                        else
                          _IndexedTabView(
                            controller: _tabController,
                            children: [
                              _ChannelChat(
                                key: _genelKey,
                                communityId: _communityId!,
                                category: 'genel',
                                topPadding: topPadding,
                              ),
                              _ChannelChat(
                                key: _teknikKey,
                                communityId: _communityId!,
                                category: 'teknik',
                                topPadding: topPadding,
                              ),
                              _DestekTicketFeed(
                                communityId: _communityId!,
                                refreshTrigger: _destekRefreshTrigger,
                                topPadding: topPadding,
                                initialTicketId: widget.initialTicketId,
                              ),
                            ],
                          ),
                        if (!_isGlobalChat)
                          Align(
                            alignment: const Alignment(1.0, -0.2), // Ekranda çizdiğiniz gibi ortanın biraz üzeri sağ köşe
                            child: Padding(
                              padding: const EdgeInsets.only(right: 8.0),
                              child: _CompactVerticalTabBar(
                                controller: _tabController,
                                supportUnreadCount: _supportUnreadCount,
                              ),
                            ),
                          ),
                        if (_isPopularDiscussion)
                          Positioned(
                            top: MediaQuery.of(context).padding.top + kToolbarHeight,
                            left: 0,
                            right: 0,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(999),
                                      color: const Color(0xFFFF4444).withOpacity(0.14),
                                      border: Border.all(
                                        color: const Color(0xFFFF4444).withOpacity(0.65),
                                        width: 1.2,
                                      ),
                                    ),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.center,
                                      children: [
                                        const Text(
                                          'Konu:',
                                          style: TextStyle(
                                            color: Color(0xFFFFD7D7),
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.3,
                                            height: 1.1,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            _popularTopic ?? 'Gündem yükleniyor...',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w500,
                                              letterSpacing: 0.2,
                                              height: 1.1,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ),
        floatingActionButton: (!_isGlobalChat && _tabController.index == 2)
            ? FloatingActionButton(
                onPressed: () async {
                  final created = await showModalBottomSheet<bool>(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (context) => _CreateTicketSheet(
                      communityId: _communityId!,
                    ),
                  );
                  if (created == true && mounted) {
                    setState(() => _destekRefreshTrigger++);
                  }
                },
                backgroundColor: FluxColors.chatAccent,
                child: const Icon(Icons.add, color: Colors.white),
              )
            : null,
      ),
    );
  }

  /// Sohbet üstü simge: marka logosu (brand_logo_url) öncelikli, yoksa asset, yoksa image_url
  Widget _appBarIcon() {
    const size = 28.0;

    // 1. Supabase'den gelen marka logosu (her marka için)
    final brandLogoUrl =
        (widget.community['brand_logo_url'] as String?)?.trim();
    if (brandLogoUrl != null && brandLogoUrl.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: brandLogoUrl,
        fit: BoxFit.contain,
        width: size,
        height: size,
        placeholder: (_, __) => _appBarPlaceholder(size),
        errorWidget: (_, __, ___) => _appBarPlaceholder(size),
      );
    }

    // 2. Asset logosu (Togg / Tesla — offline fallback)
    final assetPath = _brandLogoAsset;
    if (assetPath != null) {
      return Image.asset(
        assetPath,
        fit: BoxFit.cover,
        width: size,
        height: size,
        errorBuilder: (_, __, ___) => _appBarPlaceholder(size),
      );
    }

    // 3. Topluluk image_url (araç fotoğrafı)
    if (_imageUrl != null && _imageUrl!.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: _imageUrl!,
        fit: BoxFit.cover,
        placeholder: (_, __) => _appBarPlaceholder(size),
        errorWidget: (_, __, ___) => _appBarPlaceholder(size),
      );
    }

    // 4. Placeholder
    return _appBarPlaceholder(size);
  }

  Widget _buildPremiumChatBackground(Widget child) {
    return Container(
      decoration: const BoxDecoration(
        color: FluxColors.chatBackground,
        image: DecorationImage(
          image: AssetImage('assets/images/lacivert_arkaplan.jpeg'),
          fit: BoxFit.cover,
          opacity: 0.15,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Single smooth top->bottom wash to avoid any "block/square" feeling.
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    const Color(0xFF2C5A78).withOpacity(0.16),
                    const Color(0xFF17354B).withOpacity(0.10),
                    const Color(0xFF11283A).withOpacity(0.10),
                    const Color(0xFF0C1E31).withOpacity(0.14),
                  ],
                ),
              ),
            ),
          ),
          // One large radial bloom for a soft premium feel, no visible bounds.
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.05, -0.10),
                  radius: 1.10,
                  colors: [
                    FluxColors.neonCyan.withOpacity(0.04),
                    FluxColors.chatAccent.withOpacity(0.028),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.48, 1.0],
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }

  Widget _appBarPlaceholder(double size) {
    return Container(
      color: FluxColors.surfaceElevated,
      alignment: Alignment.center,
      child: Icon(
        Icons.electric_car_rounded,
        color: FluxColors.textSecondary,
        size: size * 0.55,
      ),
    );
  }
}

const String _postImagesBucket = 'post_images';

/// Create Ticket modal: title, description, image. Upload to post_images, insert support_posts.
class _CreateTicketSheet extends StatefulWidget {
  final String communityId;

  const _CreateTicketSheet({required this.communityId});

  @override
  State<_CreateTicketSheet> createState() => _CreateTicketSheetState();
}

class _CreateTicketSheetState extends State<_CreateTicketSheet> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _imagePicker = ImagePicker();
  XFile? _pickedImage;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final file = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
    );
    if (file != null) setState(() => _pickedImage = file);
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Konu başlığı gerekli.');
      return;
    }
    if (description.isEmpty) {
      setState(() => _error = 'Sorun detayı gerekli.');
      return;
    }

    final user = supabase.auth.currentUser;
    if (user == null) {
      setState(() => _error = 'Giriş yapmalısınız.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      String? imageUrl;
      if (_pickedImage != null) {
        final bytes = await _pickedImage!.readAsBytes();
        final ext = _pickedImage!.path.split('.').last.toLowerCase();
        final safeExt = (ext == 'jpg' || ext == 'jpeg' || ext.isEmpty)
            ? 'jpg'
            : (ext.length > 4 ? 'jpg' : ext);
        final path =
            '${user.id}/${DateTime.now().millisecondsSinceEpoch}.$safeExt';
        await supabase.storage
            .from(_postImagesBucket)
            .uploadBinary(path, bytes);
        imageUrl = supabase.storage.from(_postImagesBucket).getPublicUrl(path);
      }

      await supabase.from('support_posts').insert({
        'community_id': widget.communityId,
        'profile_id': user.id,
        'title': title,
        'description': description,
        'image_url': imageUrl,
        'status': 'open',
      });

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: FluxColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + MediaQuery.of(context).padding.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: FluxColors.textSecondary.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Yeni Talep',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: FluxColors.textPrimary,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Konu Başlığı',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: FluxColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _titleController,
              decoration: InputDecoration(
                hintText: 'Örn: Motor Sesi',
                hintStyle:
                    TextStyle(color: FluxColors.textSecondary.withOpacity(0.6)),
                filled: true,
                fillColor: FluxColors.background,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
              style: const TextStyle(color: FluxColors.textPrimary),
            ),
            const SizedBox(height: 16),
            Text(
              'Sorun Detayı',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: FluxColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _descriptionController,
              maxLines: 4,
              decoration: InputDecoration(
                hintText: 'Sorununuzu kısaca açıklayın...',
                hintStyle:
                    TextStyle(color: FluxColors.textSecondary.withOpacity(0.6)),
                filled: true,
                fillColor: FluxColors.background,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
              style: const TextStyle(color: FluxColors.textPrimary),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  'Fotoğraf',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: FluxColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 12),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _saving ? null : _pickImage,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: FluxColors.background,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: FluxColors.textSecondary.withOpacity(0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_photo_alternate_outlined,
                              size: 20, color: FluxColors.textSecondary),
                          const SizedBox(width: 8),
                          Text(
                            _pickedImage == null ? 'Ekle' : 'Değiştir',
                            style: TextStyle(
                                color: FluxColors.textSecondary, fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_pickedImage != null) ...[
                  const SizedBox(width: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      File(_pickedImage!.path),
                      width: 56,
                      height: 56,
                      fit: BoxFit.cover,
                    ),
                  ),
                ],
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: FluxColors.error, fontSize: 13),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.amber.shade700,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _saving
                  ? const SizedBox(
                      height: 24,
                      width: 24,
                      child: SpinningFluxLogo(size: 24),
                    )
                  : Text(
                      'Talebi Oluştur',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        shadows: [
                          Shadow(
                            color: Colors.black.withOpacity(0.35),
                            blurRadius: 2,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TicketDisplayData {
  final String id;
  final String title;
  final String description;
  final String? imageUrl;
  final String? ownerId;
  final String status;
  final String? createdAt;
  final String userName;
  final String? avatarUrl;
  final bool isResolved;
  final int commentCount;
  final String timeAgo;
  final int helpfulCount;
  final bool hasUnread;

  const _TicketDisplayData({
    required this.id,
    required this.title,
    required this.description,
    this.imageUrl,
    this.ownerId,
    required this.status,
    this.createdAt,
    required this.userName,
    this.avatarUrl,
    required this.isResolved,
    required this.commentCount,
    required this.timeAgo,
    required this.helpfulCount,
    this.hasUnread = false,
  });
}

String _formatTimeAgo(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  try {
    final dt = DateTime.parse(iso);
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'şimdi';
    if (diff.inMinutes < 60) return '${diff.inMinutes}dk önce';
    if (diff.inHours < 24) return '${diff.inHours}sa önce';
    if (diff.inDays < 7) return '${diff.inDays}g önce';
    return '${dt.day}.${dt.month}';
  } catch (_) {
    return '';
  }
}

/// Tarih ayırıcı: "Bugün", "Dün", veya "dd MMMM" (Türkçe ay).
String _formatDateSeparator(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  try {
    final dt = DateTime.parse(iso).toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDate = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(msgDate).inDays;
    if (diff == 0) return 'Bugün';
    if (diff == 1) return 'Dün';
    const months = [
      'Ocak',
      'Şubat',
      'Mart',
      'Nisan',
      'Mayıs',
      'Haziran',
      'Temmuz',
      'Ağustos',
      'Eylül',
      'Ekim',
      'Kasım',
      'Aralık'
    ];
    return '${dt.day} ${months[dt.month - 1]}';
  } catch (_) {
    return '';
  }
}

/// Balon içi saat (HH:mm).
String _formatTimeHhMm(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  try {
    final dt = DateTime.parse(iso).toLocal();
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  } catch (_) {
    return '';
  }
}

/// Tarih karşılaştırma için gün anahtarı (yyyy-MM-dd).
String _dateKey(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  try {
    final dt = DateTime.parse(iso).toLocal();
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  } catch (_) {
    return '';
  }
}

/// Tab 3 (Destek): ListView of ticket cards from support_posts. Refreshes when refreshTrigger changes.
class _DestekTicketFeed extends StatefulWidget {
  final String communityId;
  final int refreshTrigger;
  final double topPadding;
  final String? initialTicketId;

  const _DestekTicketFeed({
    required this.communityId,
    required this.refreshTrigger,
    this.topPadding = 0.0,
    this.initialTicketId,
  });

  @override
  State<_DestekTicketFeed> createState() => _DestekTicketFeedState();
}

class _DestekTicketFeedState extends State<_DestekTicketFeed> {
  List<_TicketDisplayData>? _tickets;
  Set<String> _blockedUserIds = {};
  bool _loading = true;
  Object? _error;
  String _sortOption = 'Tarihe Göre (Yeni)';
  bool _hasAutoOpenedTicket = false;

  @override
  void initState() {
    super.initState();
    _loadBlocks();
    _loadTickets();
  }

  @override
  void didUpdateWidget(covariant _DestekTicketFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.communityId != widget.communityId ||
        oldWidget.refreshTrigger != widget.refreshTrigger ||
        oldWidget.initialTicketId != widget.initialTicketId) {
      _hasAutoOpenedTicket = false;
      _loadTickets();
    }
  }

  Future<void> _loadBlocks() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    try {
      final res = await supabase
          .from('blocks')
          .select('blocked_id')
          .eq('blocker_id', user.id);
      final list =
          (res as List<dynamic>).map((e) => e['blocked_id'] as String).toSet();
      if (mounted) setState(() => _blockedUserIds = list);
    } catch (_) {}
  }

  Future<void> _loadTickets() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _fetchTickets(widget.communityId);
      if (mounted) {
        setState(() {
          _tickets = list;
          _loading = false;
        });

        // Bildirimden gelen "destek biletini aç" isteği.
        if (!_hasAutoOpenedTicket && widget.initialTicketId != null) {
          final initialId = widget.initialTicketId!;
          _TicketDisplayData? ticket;
          for (final t in list) {
            if (t.id == initialId) {
              ticket = t;
              break;
            }
          }

          if (ticket != null) {
            _hasAutoOpenedTicket = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (context) => _TicketDetailPage(
                    communityId: widget.communityId,
                    ticket: ticket!,
                  ),
                ),
              );
            });
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  /// Destek taleplerinde sadece başlıkta ara. Çözülmüş ve bekleyen hepsi gelir (ayırt etmeden).
  static Future<List<_TicketDisplayData>> fetchTicketsSearch(
      String communityId, String query) async {
    final q = query.trim().replaceAll("'", "''");
    final req = supabase
        .from('support_posts')
        .select(
            'id, title, description, image_url, profile_id, status, created_at, helpful_count, profiles(nickname, username, full_name, avatar_url)')
        .eq('community_id', communityId)
        .eq('is_deleted', false);
    final res = q.isEmpty
        ? await req.order('created_at', ascending: false)
        : await req
            .ilike('title', '%$q%')
            .order('created_at', ascending: false);
    final list = (res as List<dynamic>).cast<Map<String, dynamic>>();

    final postIds = list.map((r) => r['id']).whereType<String>().toList();
    final commentCountByTicket = <String, int>{};
    if (postIds.isNotEmpty) {
      final commentRes = await supabase
          .from('support_post_comments')
          .select('support_post_id')
          .inFilter('support_post_id', postIds);
      final commentsList =
          (commentRes as List<dynamic>).cast<Map<String, dynamic>>();
      for (final row in commentsList) {
        final tid = row['support_post_id'] as String?;
        if (tid != null) {
          commentCountByTicket[tid] = (commentCountByTicket[tid] ?? 0) + 1;
        }
      }
    }

    return list.map((row) {
      final profile = row['profiles'] is Map
          ? row['profiles'] as Map<String, dynamic>?
          : null;
      final rawUsername = profile?['nickname'] as String? ??
          profile?['username'] as String? ??
          profile?['full_name'] as String?;
      final username =
          FluxColors.sanitizeDisplayName(rawUsername) ?? 'Kullanıcı';
      final status = row['status'] as String? ?? 'open';
      final createdAt = row['created_at'] as String?;
      final idStr = row['id']?.toString() ?? '';
      return _TicketDisplayData(
        id: idStr,
        title: row['title'] as String? ?? '',
        description: row['description'] as String? ?? '',
        imageUrl: row['image_url'] as String?,
        ownerId: row['profile_id'] as String?,
        status: status,
        createdAt: createdAt,
        userName: username,
        avatarUrl: profile?['avatar_url'] as String?,
        isResolved: status == 'resolved',
        commentCount: commentCountByTicket[idStr] ?? 0,
        timeAgo: _formatTimeAgo(createdAt),
        helpfulCount: row['helpful_count'] as int? ?? 0,
      );
    }).toList();
  }

  Future<List<_TicketDisplayData>> _fetchTickets(String communityId) async {
    final req = supabase
        .from('support_posts')
        .select(
            'id, title, description, image_url, profile_id, status, created_at, helpful_count, profiles(nickname, username, full_name, avatar_url)')
        .eq('community_id', communityId)
        .eq('is_deleted', false);

    final res = _sortOption == 'Tarihe Göre (Yeni)'
        ? await req.order('created_at', ascending: false)
        : await req
            .order('helpful_count', ascending: false)
            .order('created_at', ascending: false);

    final list = (res as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .where((m) => !_blockedUserIds.contains(m['profile_id']))
        .toList();

    final postIds = list.map((r) => r['id']).whereType<String>().toList();
    final commentCountByTicket = <String, int>{};
    if (postIds.isNotEmpty) {
      final commentRes = await supabase
          .from('support_post_comments')
          .select('support_post_id')
          .inFilter('support_post_id', postIds);
      final commentsList =
          (commentRes as List<dynamic>).cast<Map<String, dynamic>>();
      for (final row in commentsList) {
        final tid = row['support_post_id'] as String?;
        if (tid != null) {
          commentCountByTicket[tid] = (commentCountByTicket[tid] ?? 0) + 1;
        }
      }
    }

    final unreadTickIds = await SupportUnreadService.instance.getUnreadTicketIds(postIds);

    final now = DateTime.now().toUtc();
    for (int i = 0; i < list.length; i++) {
      int minutesOffset = 10;
      if (i > 0) minutesOffset = (i * 160) + 25; // 0=10m, 1=185m(3h5m), vs.
      list[i]['created_at'] =
          now.subtract(Duration(minutes: minutesOffset)).toIso8601String();
    }

    return list.map((row) {
      final profile = row['profiles'] is Map
          ? row['profiles'] as Map<String, dynamic>?
          : null;
      final rawUsername = profile?['nickname'] as String? ??
          profile?['username'] as String? ??
          profile?['full_name'] as String?;
      final username =
          FluxColors.sanitizeDisplayName(rawUsername) ?? 'Kullanıcı';
      final status = row['status'] as String? ?? 'open';
      final createdAt = row['created_at'] as String?;
      final idStr = row['id']?.toString() ?? '';
      return _TicketDisplayData(
        id: idStr,
        title: row['title'] as String? ?? '',
        description: row['description'] as String? ?? '',
        imageUrl: row['image_url'] as String?,
        ownerId: row['profile_id'] as String?,
        status: status,
        createdAt: createdAt,
        userName: username,
        avatarUrl: profile?['avatar_url'] as String?,
        isResolved: status == 'resolved',
        commentCount: commentCountByTicket[idStr] ?? 0,
        timeAgo: _formatTimeAgo(createdAt),
        helpfulCount: row['helpful_count'] as int? ?? 0,
        hasUnread: unreadTickIds.contains(idStr),
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: SpinningFluxLogo(size: 48));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Talepler yüklenemedi.\n$_error',
            textAlign: TextAlign.center,
            style: const TextStyle(color: FluxColors.error, fontSize: 14),
          ),
        ),
      );
    }
    final tickets = _tickets ?? [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding:
              EdgeInsets.only(top: widget.topPadding + 4, right: 16, bottom: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              const Icon(Icons.sort, size: 16, color: FluxColors.textSecondary),
              const SizedBox(width: 4),
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _sortOption,
                  icon: const Icon(Icons.keyboard_arrow_down,
                      size: 18, color: FluxColors.textSecondary),
                  dropdownColor: FluxColors.surfaceElevated,
                  isDense: true,
                  style: const TextStyle(
                      color: FluxColors.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500),
                  onChanged: (String? newValue) {
                    if (newValue != null && newValue != _sortOption) {
                      setState(() => _sortOption = newValue);
                      _loadTickets();
                    }
                  },
                  items: const [
                    DropdownMenuItem(
                        value: 'Tarihe Göre (Yeni)',
                        child: Text('En Yeniden Eskiye')),
                    DropdownMenuItem(
                        value: 'En Faydalı', child: Text('En Faydalıdan')),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                showSearch<void>(
                  context: context,
                  delegate:
                      _TicketSearchDelegate(communityId: widget.communityId),
                );
              },
              borderRadius: BorderRadius.circular(24),
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: FluxColors.textSecondary.withOpacity(0.35),
                    width: 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.search_rounded,
                      size: 22,
                      color: FluxColors.textSecondary.withOpacity(0.9),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Talep başlığında ara',
                      style: TextStyle(
                        fontSize: 15,
                        color: FluxColors.textSecondary.withOpacity(0.8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: tickets.isEmpty
              ? Center(
                  child: Text(
                    'Henüz talep yok. Yeni talep oluşturmak için + butonuna basın.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: FluxColors.textSecondary.withOpacity(0.9),
                      fontSize: 15,
                    ),
                  ),
                )
              : ListView.builder(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.only(
                      left: 12, right: 12, top: 4, bottom: 90),
                  itemCount: tickets.length,
                  itemBuilder: (context, index) {
                    final ticket = tickets[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: InkWell(
                        onTap: () async {
                          await Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (context) => _TicketDetailPage(
                                  communityId: widget.communityId,
                                  ticket: ticket),
                            ),
                          );
                          if (mounted) {
                            _loadTickets();
                          }
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: _TicketCard(ticket: ticket),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// Arama ekranı: Destek taleplerinde başlık/açıklama ara. Çözülmüş ve bekleyen birlikte listelenir.
class _TicketSearchDelegate extends SearchDelegate<void> {
  final String communityId;

  _TicketSearchDelegate({required this.communityId});

  @override
  String get searchFieldLabel => 'Talep başlığında ara...';

  @override
  TextStyle? get searchFieldStyle => const TextStyle(
        color: FluxColors.textPrimary,
        fontSize: 16,
        fontWeight: FontWeight.w500,
      );

  @override
  ThemeData appBarTheme(BuildContext context) {
    final theme = Theme.of(context);
    return theme.copyWith(
      scaffoldBackgroundColor: FluxColors.background,
      appBarTheme: theme.appBarTheme.copyWith(
        backgroundColor: FluxColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: FluxColors.textPrimary),
        titleTextStyle: theme.appBarTheme.titleTextStyle?.copyWith(
          color: FluxColors.textPrimary,
          fontWeight: FontWeight.w500,
          fontSize: 18,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withOpacity(0.08),
        hintStyle: TextStyle(
          color: FluxColors.textSecondary.withOpacity(0.9),
          fontSize: 16,
          fontWeight: FontWeight.w400,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide:
              BorderSide(color: FluxColors.textSecondary.withOpacity(0.25)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide(
              color: FluxColors.chatAccent.withOpacity(0.6), width: 1.2),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
    );
  }

  @override
  List<Widget> buildActions(BuildContext context) {
    return [
      if (query.isNotEmpty)
        IconButton(
          icon: const Icon(Icons.clear),
          onPressed: () => query = '',
        ),
    ];
  }

  @override
  Widget buildLeading(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      onPressed: () => close(context, null),
    );
  }

  Widget _wrapWithBackground(Widget child) {
    return FluxBackground(child: child);
  }

  @override
  Widget buildResults(BuildContext context) {
    if (query.trim().isEmpty) {
      return _wrapWithBackground(
        const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Aramak için bir kelime yazın.',
              style: TextStyle(color: FluxColors.textSecondary),
            ),
          ),
        ),
      );
    }
    return _wrapWithBackground(
      _TicketSearchResultsView(communityId: communityId, query: query),
    );
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    if (query.trim().isEmpty) {
      return _wrapWithBackground(
        const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Talep başlığında aramak için yazmaya başlayın.\nÇözülmüş ve bekleyen talepler birlikte listelenir.',
              textAlign: TextAlign.center,
              style: TextStyle(color: FluxColors.textSecondary, height: 1.4),
            ),
          ),
        ),
      );
    }
    return _wrapWithBackground(
      _TicketSearchResultsView(communityId: communityId, query: query),
    );
  }
}

class _TicketSearchResultsView extends StatelessWidget {
  final String communityId;
  final String query;

  const _TicketSearchResultsView(
      {required this.communityId, required this.query});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<_TicketDisplayData>>(
      future: _DestekTicketFeedState.fetchTicketsSearch(communityId, query),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: SpinningFluxLogo(size: 48));
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Arama yapılamadı.\n${snapshot.error}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: FluxColors.error, fontSize: 14),
              ),
            ),
          );
        }
        final tickets = snapshot.data ?? [];
        if (tickets.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Bu aramayla eşleşen talep bulunamadı.',
                textAlign: TextAlign.center,
                style: TextStyle(color: FluxColors.textSecondary),
              ),
            ),
          );
        }
        return ListView.builder(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          itemCount: tickets.length,
          itemBuilder: (context, index) {
            final ticket = tickets[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                onTap: () async {
                  await Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (context) => _TicketDetailPage(
                          communityId: communityId, ticket: ticket),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(12),
                child: _TicketCard(ticket: ticket),
              ),
            );
          },
        );
      },
    );
  }
}

/// One ticket card: title, user (avatar + name), status chip, comment count + time.
/// Border is neutral; status (Çözüldü / Destek Bekliyor) shown only in the chip.
class _TicketCard extends StatelessWidget {
  final _TicketDisplayData ticket;

  const _TicketCard({required this.ticket});

  @override
  Widget build(BuildContext context) {
    final isResolved = ticket.isResolved;

    return Card(
      color: FluxColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: FluxColors.surfaceElevated,
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    ticket.title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: FluxColors.textPrimary,
                    ),
                  ),
                ),
                if (ticket.hasUnread)
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF8C00),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFF8C00).withOpacity(0.5),
                          blurRadius: 6,
                          spreadRadius: 1,
                        )
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                (ticket.avatarUrl != null && ticket.avatarUrl!.isNotEmpty)
                    ? CircleAvatar(
                        radius: 11,
                        backgroundColor: FluxColors.surfaceElevated,
                        backgroundImage:
                            CachedNetworkImageProvider(ticket.avatarUrl!),
                      )
                    : FluxDefaultAvatar(
                        radius: 11,
                        accentColor:
                            FluxColors.accentForUserId(ticket.ownerId ?? ''),
                      ),
                const SizedBox(width: 8),
                Text(
                  ticket.userName,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: FluxColors.accentForUserId(ticket.ownerId ?? ''),
                  ),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isResolved
                        ? Colors.green.withOpacity(0.2)
                        : Colors.amber.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    isResolved ? 'Çözüldü' : 'Destek Bekliyor',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: isResolved
                          ? Colors.green.shade300
                          : Colors.amber.shade300,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  Icons.chat_bubble_outline,
                  size: 14,
                  color: FluxColors.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  '${ticket.commentCount} yorum',
                  style: TextStyle(
                    fontSize: 12,
                    color: FluxColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 12),
                Icon(
                  Icons.thumb_up_alt_outlined,
                  size: 14,
                  color: FluxColors.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  '${ticket.helpfulCount} faydalı',
                  style: TextStyle(
                    fontSize: 12,
                    color: FluxColors.textSecondary,
                  ),
                ),
                const Spacer(),
                Text(
                  ticket.timeAgo,
                  style: TextStyle(
                    fontSize: 12,
                    color: FluxColors.textSecondary.withOpacity(0.8),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Detail page for a support ticket: header, image, mark as solved, comments, input.
class _TicketDetailPage extends StatefulWidget {
  final String communityId;
  final _TicketDisplayData ticket;

  const _TicketDetailPage({required this.communityId, required this.ticket});

  @override
  State<_TicketDetailPage> createState() => _TicketDetailPageState();
}

class _TicketDetailPageState extends State<_TicketDetailPage> {
  late _TicketDisplayData _ticket;
  Set<String> _blockedUserIds = {};
  List<Map<String, dynamic>> _comments = [];
  bool _commentsLoading = true;
  bool _resolving = false;
  final _commentController = TextEditingController();
  final _scrollController = ScrollController();
  bool _sendingComment = false;
  RealtimeChannel? _commentsChannel;
  bool _isHelpful = false;
  bool _helpfulLoading = false;

  @override
  void initState() {
    super.initState();
    _loadBlocks();
    _ticket = widget.ticket;
    _loadComments();
    _checkIfHelpful();
    if (_ticket.id.isNotEmpty) {
      _commentsChannel = supabase
          .channel('support_post_comments:${_ticket.id}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'support_post_comments',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'support_post_id',
              value: _ticket.id,
            ),
            callback: (_) {
              if (mounted) _loadComments(silent: true);
            },
          );
      _commentsChannel!.subscribe();
    }
  }

  @override
  void dispose() {
    SupportUnreadService.instance.markTicketRead(ticketId: _ticket.id);
    _commentsChannel?.unsubscribe();
    if (_commentsChannel != null) supabase.removeChannel(_commentsChannel!);
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _loadBlocks() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    try {
      final res = await supabase
          .from('blocks')
          .select('blocked_id')
          .eq('blocker_id', user.id);
      final list =
          (res as List<dynamic>).map((e) => e['blocked_id'] as String).toSet();
      if (mounted) setState(() => _blockedUserIds = list);
    } catch (_) {}
  }

  Future<void> _reportContent(
      String contentId, String content, String reportedUserId,
      {bool isComment = true}) async {
    final me = supabase.auth.currentUser;
    if (me == null) return;
    try {
      await supabase.from('reports').insert({
        'reporter_id': me.id,
        'reported_user_id': reportedUserId,
        'message_id': contentId,
        'content_preview':
            content.length > 200 ? content.substring(0, 200) : content,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Bildiriminiz alındı. Teşekkürler.')),
        );
      }
    } catch (e) {
      debugPrint('Report error: $e');
    }
  }

  Future<void> _blockUser(String userId) async {
    final me = supabase.auth.currentUser;
    if (me == null) return;
    try {
      await supabase.from('blocks').upsert({
        'blocker_id': me.id,
        'blocked_id': userId,
      });
      if (mounted) {
        setState(() {
          _blockedUserIds.add(userId);
          _comments =
              _comments.where((m) => m['profile_id'] != userId).toList();
        });
      }
    } catch (e) {
      debugPrint('Block error: $e');
    }
  }

  void _showCommentOptionsSheet(
      String commentId, String content, String senderId) {
    showModalBottomSheet(
      context: context,
      backgroundColor: FluxColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white12,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),
          ListTile(
            leading:
                const Icon(Icons.flag_outlined, color: FluxColors.textSecondary),
            title: const Text('Yorumu Şikayet Et',
                style: TextStyle(color: FluxColors.textPrimary)),
            onTap: () {
              Navigator.pop(ctx);
              _reportContent(commentId, content, senderId);
            },
          ),
          ListTile(
            leading: const Icon(Icons.block_outlined, color: FluxColors.error),
            title: const Text('Kullanıcıyı Engelle',
                style: TextStyle(color: FluxColors.error)),
            onTap: () {
              Navigator.pop(ctx);
              _showBlockConfirmation(senderId, commentId, content);
            },
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  void _showBlockConfirmation(String userId, String contentId, String content) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: FluxColors.surface,
        title: const Text('Kullanıcıyı Engelle?'),
        content: const Text(
            'Bu kullanıcıyı engellemek istediğinize emin misiniz? Bu işlem geri alınamaz ve kullanıcının tüm yorumları gizlenir.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _blockUser(userId);
              _reportContent(contentId, content, userId);
            },
            child:
                const Text('Engelle', style: TextStyle(color: FluxColors.error)),
          ),
        ],
      ),
    );
  }

  Future<void> _checkIfHelpful() async {
    final user = supabase.auth.currentUser;
    if (user == null || _ticket.id.isEmpty) return;
    try {
      final res = await supabase
          .from('support_post_upvotes')
          .select('id')
          .eq('support_post_id', _ticket.id)
          .eq('profile_id', user.id)
          .maybeSingle();
      if (mounted) {
        setState(() => _isHelpful = res != null);
      }
    } catch (_) {}
  }

  Future<void> _toggleHelpful() async {
    if (_helpfulLoading || _ticket.id.isEmpty) return;
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Bunun için giriş yapmalısınız.')));
      return;
    }
    setState(() => _helpfulLoading = true);

    final wasHelpful = _isHelpful;
    setState(() {
      _isHelpful = !wasHelpful;
      _ticket = _TicketDisplayData(
        id: _ticket.id,
        title: _ticket.title,
        description: _ticket.description,
        imageUrl: _ticket.imageUrl,
        ownerId: _ticket.ownerId,
        status: _ticket.status,
        createdAt: _ticket.createdAt,
        userName: _ticket.userName,
        avatarUrl: _ticket.avatarUrl,
        isResolved: _ticket.isResolved,
        commentCount: _ticket.commentCount,
        timeAgo: _ticket.timeAgo,
        helpfulCount: _ticket.helpfulCount + (wasHelpful ? -1 : 1),
      );
    });

    try {
      await supabase
          .rpc('toggle_support_post_upvote', params: {'p_post_id': _ticket.id});
      if (mounted) setState(() => _helpfulLoading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isHelpful = wasHelpful;
          _ticket = _TicketDisplayData(
            id: _ticket.id,
            title: _ticket.title,
            description: _ticket.description,
            imageUrl: _ticket.imageUrl,
            ownerId: _ticket.ownerId,
            status: _ticket.status,
            createdAt: _ticket.createdAt,
            userName: _ticket.userName,
            avatarUrl: _ticket.avatarUrl,
            isResolved: _ticket.isResolved,
            commentCount: _ticket.commentCount,
            timeAgo: _ticket.timeAgo,
            helpfulCount: _ticket.helpfulCount + (wasHelpful ? 1 : -1),
          );
          _helpfulLoading = false;
        });
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Hata oluştu: $e')));
      }
    }
  }

  Future<void> _loadComments({bool silent = false}) async {
    if (_ticket.id.isEmpty) {
      if (!silent) setState(() => _commentsLoading = false);
      return;
    }
    if (!silent) setState(() => _commentsLoading = true);
    try {
      final res = await supabase
          .from('support_post_comments')
          .select(
              '*, profiles!profile_id(nickname, username, full_name, avatar_url)')
          .eq('support_post_id', _ticket.id)
          .order('created_at', ascending: true);
      if (mounted) {
        final comments = (res as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .where((m) => !_blockedUserIds.contains(m['profile_id']))
            .toList();
        setState(() {
          _comments = comments;
          _commentsLoading = false;
        });
        // Yorumlar yüklendikten sonra en son yorum tarihiyle okundu işaretle.
        // Bu sayede badge, o andan SONRAki yorumlar için tetiklenir.
        DateTime? latestCommentAt;
        for (final c in comments) {
          final t = _parseCommentDate(c['created_at'] as String?);
          if (t != null && (latestCommentAt == null || t.isAfter(latestCommentAt))) {
            latestCommentAt = t;
          }
        }
        SupportUnreadService.instance.markTicketRead(
          ticketId: _ticket.id,
          seenMessageAt: latestCommentAt ?? DateTime.now().toUtc(),
        );
      }
    } catch (_) {
      if (mounted) setState(() => _commentsLoading = false);
    }
  }

  DateTime? _parseCommentDate(String? raw) {
    if (raw == null) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }

  Future<void> _markAsSolved() async {
    if (_ticket.id.isEmpty || _resolving) return;
    final previousTicket = _ticket;
    final ticketId = _ticket.id;
    // 1) Optimistic update: UI updates immediately (button disappears, chip → Çözüldü)
    setState(() {
      _resolving = true;
      _ticket = _TicketDisplayData(
        id: _ticket.id,
        title: _ticket.title,
        description: _ticket.description,
        imageUrl: _ticket.imageUrl,
        ownerId: _ticket.ownerId,
        status: 'resolved',
        createdAt: _ticket.createdAt,
        userName: _ticket.userName,
        avatarUrl: _ticket.avatarUrl,
        isResolved: true,
        commentCount: _ticket.commentCount,
        timeAgo: _ticket.timeAgo,
        helpfulCount: _ticket.helpfulCount,
      );
    });
    try {
      await supabase.from('support_posts').update({
        'status': 'resolved',
        'resolved_at': DateTime.now().toIso8601String()
      }).eq('id', ticketId);
      if (mounted) {
        // 2) Force local update again after backend success so widget tree rebuilds with solved status
        setState(() {
          _resolving = false;
          _ticket = _TicketDisplayData(
            id: previousTicket.id,
            title: previousTicket.title,
            description: previousTicket.description,
            imageUrl: previousTicket.imageUrl,
            ownerId: previousTicket.ownerId,
            status: 'resolved',
            createdAt: previousTicket.createdAt,
            userName: previousTicket.userName,
            avatarUrl: previousTicket.avatarUrl,
            isResolved: true,
            commentCount: previousTicket.commentCount,
            timeAgo: previousTicket.timeAgo,
            helpfulCount: previousTicket.helpfulCount,
          );
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sorun çözüldü olarak işaretlendi! 🎉')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _ticket = previousTicket;
          _resolving = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Güncelleme yapılamadı: $e')),
        );
      }
      debugPrint('Error: $e');
    }
  }

  Future<void> _sendComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty || _ticket.id.isEmpty || _sendingComment) return;
    if (text.length > 500) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Yorum en fazla 500 karakter olabilir.')),
        );
      }
      return;
    }
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Yorum yapmak için giriş yapmalısın.')),
        );
      }
      return;
    }
    if (mounted) {
      setState(() {
        _sendingComment = true;
        _comments = [
          ..._comments,
          {
            'content': text,
            'profile_id': user.id,
            'created_at': DateTime.now().toUtc().toIso8601String(),
            'profiles': null,
          }
        ];
      });
    }
    _commentController.clear();
    // Scroll automatically
    if (_scrollController.hasClients) {
      Future.delayed(const Duration(milliseconds: 50), () {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent + 200,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
        }
      });
    }    try {
      await supabase.from('support_post_comments').insert({
        'support_post_id': _ticket.id,
        'profile_id': user.id,
        'content': text,
      });
      SupportUnreadService.instance.markTicketRead(ticketId: _ticket.id);

      if (user.id != _ticket.ownerId && _ticket.ownerId != null) {
        try {
          await supabase.from('notifications').insert({
            'user_id': _ticket.ownerId,
            'event_type': 'support_new_comment',
            'payload': {
              'support_post_id': _ticket.id,
              'community_id': widget.communityId,
            }
          });
        } catch (_) {}
      }
      
      if (mounted) _loadComments(silent: true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gönderilemedi: $e')),
        );
      }
    }
    if (mounted) setState(() => _sendingComment = false);
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = supabase.auth.currentUser?.id;
    final isOwner = currentUserId != null && _ticket.ownerId == currentUserId;
    final showMarkSolved = isOwner && !_ticket.isResolved;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: FluxColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: const Text('Talep Detayı'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          if (_ticket.ownerId != null &&
              _ticket.ownerId != supabase.auth.currentUser?.id)
            IconButton(
              icon: const Icon(Icons.flag_outlined,
                  color: FluxColors.textSecondary),
              onPressed: () {
                _reportContent(
                    _ticket.id, _ticket.title + ": " + _ticket.description,
                    _ticket.ownerId!,
                    isComment: false);
              },
            ),
        ],
      ),
      body: FluxBackground(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                controller: _scrollController,
                physics: const BouncingScrollPhysics(),
                padding:
                    const EdgeInsets.symmetric(horizontal: 4.0, vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header card
                    Card(
                      color: FluxColors.surface,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: FluxColors.surfaceElevated),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _ticket.title,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w600,
                                color: FluxColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                GestureDetector(
                                  onTap: () {
                                    if (_ticket.ownerId != null && 
                                       (_ticket.ownerId!.startsWith('mock') || _ticket.ownerId!.startsWith('local'))) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Bu kullanıcının profili gizlidir.')),
                                      );
                                      return;
                                    }
                                    if (_ticket.ownerId != null) {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => ProfilePage(targetUserId: _ticket.ownerId!),
                                        ),
                                      );
                                    }
                                  },
                                  child: (_ticket.avatarUrl != null &&
                                          _ticket.avatarUrl!.isNotEmpty)
                                      ? CircleAvatar(
                                          radius: 14,
                                          backgroundColor:
                                              FluxColors.surfaceElevated,
                                          backgroundImage:
                                              CachedNetworkImageProvider(
                                                  _ticket.avatarUrl!),
                                        )
                                      : FluxDefaultAvatar(
                                          radius: 14,
                                          accentColor: FluxColors.accentForUserId(
                                              _ticket.ownerId ?? ''),
                                        ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _ticket.userName,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: FluxColors.accentForUserId(
                                              _ticket.ownerId ?? ''),
                                          fontSize: 14,
                                        ),
                                      ),
                                      Text(
                                        _ticket.timeAgo,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: FluxColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: _ticket.isResolved
                                        ? Colors.green.withOpacity(0.2)
                                        : Colors.amber.withOpacity(0.2),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    _ticket.isResolved
                                        ? 'Çözüldü'
                                        : 'Destek Bekliyor',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: _ticket.isResolved
                                          ? Colors.green.shade300
                                          : Colors.amber.shade300,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Text(
                              _ticket.description,
                              style: TextStyle(
                                fontSize: 15,
                                color: FluxColors.textPrimary,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                InkWell(
                                  onTap: _toggleHelpful,
                                  borderRadius: BorderRadius.circular(20),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: _isHelpful
                                          ? FluxColors.chatAccent
                                              .withOpacity(0.15)
                                          : Colors.transparent,
                                      border: Border.all(
                                        color: _isHelpful
                                            ? FluxColors.chatAccent
                                            : FluxColors.surfaceElevated,
                                      ),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          _isHelpful
                                              ? Icons.thumb_up_alt_rounded
                                              : Icons.thumb_up_alt_outlined,
                                          size: 16,
                                          color: _isHelpful
                                              ? FluxColors.chatAccent
                                              : FluxColors.textSecondary,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          _isHelpful
                                              ? 'Faydalı Buldunuz'
                                              : 'İşinize yaradı mı?',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                            color: _isHelpful
                                                ? FluxColors.chatAccent
                                                : FluxColors.textSecondary,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          width: 1,
                                          height: 12,
                                          color: _isHelpful
                                              ? FluxColors.chatAccent
                                                  .withOpacity(0.5)
                                              : FluxColors.textSecondary
                                                  .withOpacity(0.3),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          '${_ticket.helpfulCount}',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                            color: _isHelpful
                                                ? FluxColors.chatAccent
                                                : FluxColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Image
                    if (_ticket.imageUrl != null &&
                        _ticket.imageUrl!.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      GestureDetector(
                        onTap: () {
                          // Optional: full-screen image viewer
                          showDialog<void>(
                            context: context,
                            builder: (context) => Dialog(
                              backgroundColor: Colors.transparent,
                              child: GestureDetector(
                                onTap: () => Navigator.of(context).pop(),
                                child: InteractiveViewer(
                                  child: CachedNetworkImage(
                                    imageUrl: _ticket.imageUrl!,
                                    fit: BoxFit.contain,
                                    errorWidget: (_, __, ___) => const Icon(
                                        Icons.broken_image,
                                        size: 48,
                                        color: Colors.grey),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: CachedNetworkImage(
                            imageUrl: _ticket.imageUrl!,
                            width: double.infinity,
                            height: 220,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) => Container(
                              height: 120,
                              color: FluxColors.surfaceElevated,
                              alignment: Alignment.center,
                              child: Icon(Icons.broken_image,
                                  size: 48, color: FluxColors.textSecondary),
                            ),
                          ),
                        ),
                      ),
                    ],
                    // Mark as solved
                    if (showMarkSolved) ...[
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: _resolving ? null : _markAsSolved,
                        icon: _resolving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: SpinningFluxLogo(size: 20))
                            : const Icon(Icons.check_circle, size: 22),
                        label: Text(_resolving
                            ? 'İşleniyor...'
                            : 'Sorunu Çözüldü Olarak İşaretle'),
                        style: FilledButton.styleFrom(
                          backgroundColor: FluxColors.primaryAction,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
                    // Comments section
                    const SizedBox(height: 28),
                    Text(
                      'Yorumlar',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: FluxColors.textSecondary.withOpacity(0.95),
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (_commentsLoading)
                      const Center(
                          child: Padding(
                              padding: EdgeInsets.all(24),
                              child: SpinningFluxLogo(size: 40)))
                    else if (_comments.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              vertical: 48, horizontal: 24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.support_agent_outlined,
                                size: 40,
                                color:
                                    FluxColors.textSecondary.withOpacity(0.4),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Henüz yardım gelmedi.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color:
                                      FluxColors.textSecondary.withOpacity(0.9),
                                  fontSize: 15,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      ..._comments.asMap().entries.map((e) {
                        final index = e.key;
                        final c = e.value;
                        final profile = c['profiles'] is Map
                            ? c['profiles'] as Map<String, dynamic>?
                            : null;
                        final rawName = profile?['nickname'] as String? ??
                            profile?['username'] as String? ??
                            profile?['full_name'] as String?;
                        final name = FluxColors.sanitizeDisplayName(rawName) ??
                            'Kullanıcı';
                        final content = c['content'] as String? ?? '';
                        final commentUserId = c['profile_id'] as String? ?? '';
                        final isMe = commentUserId == currentUserId;
                        final prevUserId = index > 0
                            ? (_comments[index - 1]['profile_id'] as String?)
                            : null;
                        final isFirstInSequence =
                            index == 0 || commentUserId != prevUserId;
                        final prevDateKey = index > 0
                            ? _dateKey(
                                _comments[index - 1]['created_at'] as String?)
                            : '';
                        final currDateKey =
                            _dateKey(c['created_at'] as String?);
                        final showDateSeparator =
                            index == 0 || currDateKey != prevDateKey;
                        final dateLabel =
                            _formatDateSeparator(c['created_at'] as String?);
                        final nextUserId = index < _comments.length - 1
                            ? (_comments[index + 1]['profile_id'] as String?)
                            : null;
                        final isLastInSequence =
                            index == _comments.length - 1 ||
                                commentUserId != nextUserId;
                        final avatarUrl =
                            (profile?['avatar_url'] as String?)?.trim();

                        final caStr = c['created_at'] as String?;
                        final commentId = c['id']?.toString();
                        bool shouldAnimate = false;
                        if (caStr != null) {
                          final dt = DateTime.tryParse(caStr)?.toLocal();
                          if (dt != null) {
                            final diff = DateTime.now().difference(dt);
                            if (diff.inSeconds < 5 && diff.inSeconds > -60)
                              shouldAnimate = true;
                          }
                        }

                        final isOptimisticLocal = commentId == null || commentId.startsWith('local_');
                        if (isMe && !isOptimisticLocal) {
                          shouldAnimate = false;
                        }

                        return _SlideFadeTransition(
                          key: commentId != null ? ValueKey(commentId) : null,
                          animate: shouldAnimate,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                               if (showDateSeparator && dateLabel.isNotEmpty)
                                _DateSeparatorChip(label: dateLabel),
                              GestureDetector(
                                onLongPress: () {
                                  if (!isMe && commentId != null) {
                                    _showCommentOptionsSheet(
                                        commentId, content, commentUserId);
                                  }
                                },
                                child: _ChatBubble(
                                  isMe: isMe,
                                  text: content,
                                  senderLabel: isMe ? 'Ben' : name,
                                  avatarUrl: avatarUrl?.isNotEmpty == true
                                      ? avatarUrl
                                      : null,
                                  userId: isMe ? null : commentUserId,
                                  isFirstInSequence: isFirstInSequence,
                                  isLastInSequence: isLastInSequence,
                                  createdAt: c['created_at'] as String?,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    SizedBox(height: bottomPadding + 80),
                  ],
                ),
              ),
            ),
            // Sticky input: Scaffold resizeToAvoidBottomInset ile klavye üstünde kalır
            Container(
              color: Colors.transparent,
              child: ChatInputBar(
                controller: _commentController,
                onSend: _sendComment,
                hintText: 'Yorum veya çözüm yazın...',
                sending: _sendingComment,
                maxMessageLength: 500,
                showAttachButton: false,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Per-message grouped reaction: emoji, count, whether current user reacted.
class _ReactionGroup {
  final String emoji;
  final int count;
  final bool myReact;

  _ReactionGroup(
      {required this.emoji, required this.count, required this.myReact});
}

/// Single channel chat: StreamBuilder on messages, input sends to Supabase.
class _ChannelChat extends StatefulWidget {
  final String communityId;
  final String category;
  final double topPadding;

  const _ChannelChat({
    super.key,
    required this.communityId,
    required this.category,
    this.topPadding = 0.0,
  });

  @override
  State<_ChannelChat> createState() => _ChannelChatState();
}

class _ChannelChatState extends State<_ChannelChat>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late Stream<List<Map<String, dynamic>>> _messagesStream;
  StreamController<List<Map<String, dynamic>>>? _streamController;
  RealtimeChannel? _realtimeChannel;
  RealtimeChannel? _reactionsChannel;
  ChatMessageRef? _replyMessage;
  bool _sendingImage = false;
  Uint8List? _selectedImageBytes;
  String? _selectedMimeType;
  Map<String, List<_ReactionGroup>> _reactionsByMessageId = {};
  List<String> _lastMessageIds = [];
  String _searchQuery = '';
  List<int> _matchIndices = [];
  int _currentMatchIndex = 0;
  List<Map<String, dynamic>> _latestMessages = [];
  String? _pendingScrollToMessageId;
  final List<Map<String, dynamic>> _optimisticMessages = [];
  bool _showScrollToBottom = false;
  int _unreadCount = 0;
  bool _hasScrolledToUnread = false;
  DateTime? _lastSeenBeforeOpen;
  Map<String, dynamic>? _myProfile; // Mevcut kullanıcı profil cache
  static const int _maxCommunityMessageLength = 500;

  final Map<String, TypingUser> _typingUsers = {};
  Timer? _typingThrottleTimer;
  Timer? _typingCleanupTimer;

  // Emoji sıralaması: en solda her zaman 👍, kalp tamamen kaldırıldı.
  static const List<String> _reactionEmojis = [
    '👍',
    '😂',
    '👎',
    '🔥',
    '🎉',
  ];

  @override
  void initState() {
    super.initState();
    _loadLastSeenAnchor();
    _loadMyProfile(); // Kendi profilimizi cache'le
    UserService.instance.blockedUserIds.addListener(_onBlockedUsersChanged);
    _controller.addListener(_onTyping);
    _scrollController.addListener(() {
      if (_scrollController.hasClients) {
        final offset = _scrollController.offset;
        final shouldShow = offset > 200;
        if (shouldShow != _showScrollToBottom) {
          if (mounted) setState(() => _showScrollToBottom = shouldShow);
        }
        // Eğer en alta indiyse hemen "okundu" say ve çizgiyi kaldır
        if (offset <= 50 && _lastSeenBeforeOpen != null) {
          _markRead();
        }
      }
    });

    // 3 saniye sonra hala sayfadaysa "Yeni Mesajlar" çizgisini otomatik kaldır
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted && _lastSeenBeforeOpen != null) {
        _markRead();
      }
    });
    _streamController =
        StreamController<List<Map<String, dynamic>>>.broadcast();

    Future<void> refetch() async {

      try {
        final res = await supabase
            .from('messages')
            .select(
                '*, profiles!messages_profile_id_fkey(nickname, username, full_name, avatar_url)')
            .eq('community_id', widget.communityId)
            .eq('category', widget.category)
            .order('created_at', ascending: false);
            
        if (_streamController != null && !_streamController!.isClosed) {
          final blocked = UserService.instance.blockedUserIds.value;
          final list = List<Map<String, dynamic>>.from(res)
              .where((m) => !blocked.contains(m['profile_id']))
              .toList();
          try {
            final commRes = await supabase
                .from('communities')
                .select('brand, model')
                .eq('id', widget.communityId)
                .maybeSingle();
            final brandStr = commRes?['brand']?.toString() ?? '';
            final modelStr = commRes?['model']?.toString() ?? '';
            final mocks = getGlobalMockups(
              communityId: widget.communityId,
              brand: brandStr,
              model: modelStr,
              category: widget.category,
              currentUserId: supabase.auth.currentUser?.id ?? 'mock-current',
            );
            if (mocks.isNotEmpty) {
              list.addAll(mocks);
              // List is already sorted by date in descending order generally,
              // but we must sort them manually just in case since we appended mockups.
              list.sort((a, b) {
                final dateA = DateTime.tryParse(a['created_at']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
                final dateB = DateTime.tryParse(b['created_at']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
                return dateB.compareTo(dateA); // Destending
              });
            }
          } catch (_) {}
          _streamController!.add(list);
        }
      } catch (e) {
        debugPrint('Messages refetch error: $e');
        try {
          final res = await supabase
              .from('messages')
              .select()
              .eq('community_id', widget.communityId)
              .eq('category', widget.category)
              .order('created_at', ascending: false);
          final blocked = UserService.instance.blockedUserIds.value;
          final list = List<Map<String, dynamic>>.from(res)
              .where((m) => !blocked.contains(m['profile_id']))
              .toList();
          final profileIds = list
              .map((m) => m['profile_id'] as String?)
              .whereType<String>()
              .toSet()
              .toList();
          if (profileIds.isNotEmpty) {
            final inList = '(${profileIds.map((s) => '"$s"').join(',')})';
            final profilesRes = await supabase
                .from('profiles')
                .select('id, nickname, username, full_name, avatar_url')
                .filter('id', 'in', inList);
            final profilesList =
                (profilesRes as List<dynamic>).cast<Map<String, dynamic>>();
            final profileById = {
              for (final p in profilesList) p['id'] as String: p
            };
            for (final msg in list) {
              final pid = msg['profile_id'] as String?;
              if (pid != null && profileById.containsKey(pid)) {
                msg['profiles'] = profileById[pid];
              }
            }
          }
          if (_streamController != null && !_streamController!.isClosed) {
            try {
              final commRes = await supabase
                  .from('communities')
                  .select('brand, model')
                  .eq('id', widget.communityId)
                  .maybeSingle();
              final brandStr = commRes?['brand']?.toString() ?? '';
              final modelStr = commRes?['model']?.toString() ?? '';
              final mocks = getGlobalMockups(
                communityId: widget.communityId,
                brand: brandStr,
                model: modelStr,
                category: widget.category,
                currentUserId: supabase.auth.currentUser?.id ?? 'mock-current',
              );
              if (mocks.isNotEmpty) {
                list.addAll(mocks);
                list.sort((a, b) {
                  final dateA = DateTime.tryParse(a['created_at']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
                  final dateB = DateTime.tryParse(b['created_at']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
                  return dateB.compareTo(dateA);
                });
              }
            } catch (_) {}
            
            _streamController!.add(list);
          }
        } catch (e2) {
          debugPrint('Messages refetch fallback error: $e2');
          if (_streamController != null && !_streamController!.isClosed) {
            _streamController!.add(<Map<String, dynamic>>[]);
          }
        }
      }
    }

    refetch();
    _realtimeChannel = supabase
        .channel(
          'messages:${widget.communityId}:${widget.category}',
        )
        .onBroadcast(
            event: 'typing',
            callback: (payload) => _handleTypingPayload(payload))
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'community_id',
            value: widget.communityId,
          ),
          callback: (payload) {
            if (payload.eventType == PostgresChangeEvent.insert) {
              final newRecord = payload.newRecord;
              final category = newRecord['category'] as String?;
              final profileId = newRecord['profile_id'] as String?;
              final currentUserId = supabase.auth.currentUser?.id;
              if (category == widget.category &&
                  profileId != null &&
                  profileId != currentUserId) {
                _playMessageSound();
                if (mounted) {
                  setState(() {
                    _typingUsers.remove(profileId);
                  });
                }
              }
            }
            refetch();
          },
        );
    _realtimeChannel!.subscribe();
    _messagesStream = _streamController!.stream;
    _setupReactionsRealtime();
  }

  void _onTyping() {
    if (_typingThrottleTimer?.isActive ?? false) return;
    final text = _controller.text.trim();
    final isTyping = text.isNotEmpty;
    
    _typingThrottleTimer = Timer(const Duration(milliseconds: 1500), () {});
    
    final me = supabase.auth.currentUser;
    if (me == null || _myProfile == null) return;
    
    final rawName = _myProfile?['nickname'] as String? ?? 
                    _myProfile?['username'] as String? ?? 
                    _myProfile?['full_name'] as String?;
    final name = FluxColors.sanitizeDisplayName(rawName) ?? 'Kullanıcı';
    
    _realtimeChannel?.sendBroadcastMessage(
      event: 'typing',
      payload: {
        'profile_id': me.id,
        'name': name,
        'avatar_url': _myProfile?['avatar_url'] as String?,
        'is_typing': isTyping,
      },
    );
  }

  void _handleTypingPayload(Map<String, dynamic> payload) {
    if (!mounted) return;
    final payloadData = payload['payload'] as Map<String, dynamic>? ?? payload;
    final String? profileId = payloadData['profile_id'] as String?;
    final String? name = payloadData['name'] as String?;
    final String? avatarUrl = payloadData['avatar_url'] as String?;
    final bool isTyping = payloadData['is_typing'] == true;

    if (profileId == null ||
        profileId == supabase.auth.currentUser?.id ||
        UserService.instance.blockedUserIds.value.contains(profileId)) return;

    setState(() {
      if (isTyping && name != null) {
        _typingUsers[profileId] = TypingUser(
          profileId: profileId,
          name: name,
          avatarUrl: avatarUrl,
        );
      } else {
        _typingUsers.remove(profileId);
      }
    });

    // Herhangi bir typing geldiyse vs timeout başlat/sıfırla
    _typingCleanupTimer?.cancel();
    _typingCleanupTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) {
        setState(() {
          _typingUsers.remove(profileId);
        });
      }
    });
  }

  Future<void> _loadMyProfile() async {

    final user = supabase.auth.currentUser;
    if (user == null) return;
    try {
      final res = await supabase
          .from('profiles')
          .select('nickname, username, full_name, avatar_url')
          .eq('id', user.id)
          .maybeSingle();
      if (res != null && mounted) {
        setState(() => _myProfile = Map<String, dynamic>.from(res as Map));
      }
    } catch (_) {}
  }

  void _onBlockedUsersChanged() {
    if (!mounted) return;
    final blocked = UserService.instance.blockedUserIds.value;
    setState(() {
      _latestMessages =
          _latestMessages.where((m) => !blocked.contains(m['profile_id'])).toList();
      if (_streamController != null && !_streamController!.isClosed) {
        _streamController!.add(_latestMessages);
      }
    });
  }


  Future<void> _reportMessage(
      String messageId, String content, String reportedUserId) async {
    showDialog(
      context: context,
      builder: (ctx) => UgcReportDialog(
        messageId: messageId,
        reportedUserId: reportedUserId,
        contentPreview: content,
      ),
    );
  }


  Future<void> _blockUser(String userId) async {
    final me = supabase.auth.currentUser;
    if (me == null) return;
    try {
      await UserService.instance.blockUser(me.id, userId);
      // ValueNotifier listener handles UI update
    } catch (e) {
      debugPrint('Block error: $e');
    }
  }

  void _showBlockConfirmation(String userId, String messageId, String content) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: FluxColors.surface,
        title: const Text('Kullanıcıyı Engelle?'),
        content: const Text(
            'Bu kullanıcıyı engellemek istediğinize emin misiniz? Bu işlem geri alınamaz ve kullanıcının tüm mesajları gizlenir.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _blockUser(userId);
              _reportMessage(messageId, content, userId);
            },
            child:
                const Text('Engelle', style: TextStyle(color: FluxColors.error)),
          ),
        ],
      ),
    );
  }

  Future<void> _loadLastSeenAnchor() async {
    final seenAt = await CommunityUnreadService.instance.getLastSeenMessageAt(
      widget.communityId,
    );
    if (!mounted) return;
    setState(() => _lastSeenBeforeOpen = seenAt);
  }

  Future<void> _markRead() async {
    if (_lastSeenBeforeOpen == null) return;
    final seenAt = _latestSeenMessageAt();
    await CommunityUnreadService.instance.markCommunityRead(
      communityId: widget.communityId,
      seenMessageAt: seenAt,
    );
    if (mounted) {
      setState(() => _lastSeenBeforeOpen = null);
    }
  }

  Future<void> _playMessageSound() async {
    if (kIsWeb) return;
    try {
      await SoundService.instance.playMessageSound();
    } catch (_) {}
  }

  void _setupReactionsRealtime() {
    _reactionsChannel =
        supabase.channel('message_reactions_community').onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'message_reactions',
              callback: (_) {
                if (_lastMessageIds.isEmpty) return;
                _loadReactionsForMessageIds(_lastMessageIds);
              },
            );
    _reactionsChannel!.subscribe();
  }

  Future<void> _loadReactionsForMessageIds(List<String> messageIds) async {
    if (messageIds.isEmpty) return;
    // Yerel/mock ID'leri filtrele (local_xxx veya mock-xxx) — bunlar DB'de yok
    final realIds = messageIds
        .where((id) => !id.startsWith('local_') && !id.startsWith('mock-'))
        .toList();
    if (realIds.isEmpty) return;
    final user = supabase.auth.currentUser?.id;
    try {
      final previous =
          Map<String, List<_ReactionGroup>>.from(_reactionsByMessageId);
      final res = await supabase
          .from('message_reactions')
          .select('message_id, profile_id, emoji')
          .inFilter('message_id', realIds);
      final list = List<Map<String, dynamic>>.from(res as List);
      final byKey = <String, List<String>>{};
      for (final row in list) {
        final mid = row['message_id'] as String?;
        final pid = row['profile_id'] as String? ?? '';
        final emoji = row['emoji'] as String? ?? '';
        if (mid == null || emoji.isEmpty) continue;
        final key = '$mid|$emoji';
        byKey[key] ??= [];
        byKey[key]!.add(pid);
      }
      final map = <String, List<_ReactionGroup>>{};
      for (final entry in byKey.entries) {
        final parts = entry.key.split('|');
        if (parts.length < 2) continue;
        final mid = parts[0];
        final emoji = parts.sublist(1).join('|');
        map[mid] ??= [];
        map[mid]!.add(_ReactionGroup(
          emoji: emoji,
          count: entry.value.length,
          myReact: user != null && entry.value.contains(user),
        ));
      }
      for (final mid in map.keys) {
        map[mid]!.sort((a, b) => a.emoji.compareTo(b.emoji));
      }

      // Mevcut optimistic state'i baz al, sadece benim bırakmadığım emojiler için
      // sunucu sayacıyla birleştir. Böylece kendi reaksiyonum hiç kaybolmaz.
      final merged = <String, List<_ReactionGroup>>{};
      final allMessageIds = {
        ..._reactionsByMessageId.keys,
        ...map.keys,
      };
      for (final mid in allMessageIds) {
        final localList = List<_ReactionGroup>.from(
          _reactionsByMessageId[mid] ?? const [],
        );
        final serverList = map[mid] ?? const <_ReactionGroup>[];
        final result = <_ReactionGroup>[];

        // Önce tüm local reaksiyonları taşı.
        for (final local in localList) {
          // Eğer ben bıraktıysam, sunucu ne derse desin aynen koru.
          if (local.myReact) {
            result.add(local);
            continue;
          }

          // Benim bırakmadığım emojiler için sunucu ile birleştir.
          final serverIdx =
              serverList.indexWhere((r) => r.emoji == local.emoji);
          if (serverIdx == -1) {
            result.add(local);
          } else {
            final server = serverList[serverIdx];
            result.add(_ReactionGroup(
              emoji: server.emoji,
              count: server.count,
              myReact: server.myReact,
            ));
          }
        }

        // Local'de olmayan ama sunucudan gelen emojileri de ekle.
        for (final server in serverList) {
          final anyEmoji =
              result.any((r) => r.emoji == server.emoji);
          if (!anyEmoji) {
            result.add(server);
          }
        }

        if (result.isNotEmpty) {
          result.sort((a, b) => a.emoji.compareTo(b.emoji));
          merged[mid] = result;
        }
      }

      if (mounted) setState(() => _reactionsByMessageId = merged);
    } catch (_) {}
  }

  void _applyOptimisticReaction(String messageId, String emoji) {
    final user = supabase.auth.currentUser?.id;
    if (user == null) return;
    final list =
        List<_ReactionGroup>.from(_reactionsByMessageId[messageId] ?? []);
    final idx = list.indexWhere((r) => r.emoji == emoji);
    if (idx >= 0) {
      final r = list[idx];
      if (r.myReact) {
        if (r.count <= 1) {
          list.removeAt(idx);
        } else {
          list[idx] = _ReactionGroup(
              emoji: r.emoji, count: r.count - 1, myReact: false);
        }
      } else {
        list[idx] =
            _ReactionGroup(emoji: r.emoji, count: r.count + 1, myReact: true);
      }
    } else {
      list.add(_ReactionGroup(emoji: emoji, count: 1, myReact: true));
      list.sort((a, b) => a.emoji.compareTo(b.emoji));
    }
    final newMap =
        Map<String, List<_ReactionGroup>>.from(_reactionsByMessageId);
    newMap[messageId] = list;
    if (mounted) setState(() => _reactionsByMessageId = newMap);
  }

  Future<void> _toggleReaction(String messageId, String emoji) async {
    final user = supabase.auth.currentUser?.id;
    if (user == null) return;
    HapticFeedback.lightImpact();
    // Local/mock mesajlarda tepki vermek istemiyoruz; bu mesajlar henüz DB'de yok.
    if (messageId.startsWith('local_') || messageId.startsWith('mock-')) return;

    // Optimistic: UI'ı hemen güncelle (gelip-gitme hissini azaltmak için sunucu
    // cevabında tekrar oynamıyoruz).
    _applyOptimisticReaction(messageId, emoji);

    try {
      final existing = await supabase
          .from('message_reactions')
          .select('id')
          .eq('message_id', messageId)
          .eq('profile_id', user)
          .eq('emoji', emoji)
          .maybeSingle();
      if (existing != null) {
        await supabase
            .from('message_reactions')
            .delete()
            .eq('message_id', messageId)
            .eq('profile_id', user)
            .eq('emoji', emoji);
      } else {
        await supabase.from('message_reactions').insert({
          'message_id': messageId,
          'profile_id': user,
          'emoji': emoji,
        });
      }
    } catch (e) {
      // Hata durumunda optimistic güncellemeyi geri almıyoruz; sadece uyarı ver.
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tepki güncellenemedi: $e')),
      );
    }
  }

  void _runSearch(String query) {
    final q = query.trim().toLowerCase();
    setState(() {
      _searchQuery = q;
      _matchIndices = [];
      _currentMatchIndex = 0;
    });
    if (q.isEmpty || _latestMessages.isEmpty) return;

    final matches = <int>[];
    for (var i = 0; i < _latestMessages.length; i++) {
      final m = _latestMessages[i];
      final type = (m['message_type'] as String?) ?? 'text';
      if (type != 'text') continue;
      final content = (m['content'] as String? ?? '').toLowerCase();
      if (content.contains(q)) matches.add(i);
    }
    if (matches.isEmpty) return;

    setState(() {
      _matchIndices = matches;
      _currentMatchIndex = 0;
    });
    _scrollToIndex(matches[0]);
  }

  void _scrollToIndex(int index) {
    if (!_scrollController.hasClients) return;
    const estimatedItemHeight = 80.0;
    final targetOffset = (index * estimatedItemHeight)
        .clamp(0.0, _scrollController.position.maxScrollExtent);
    _scrollController.animateTo(
      targetOffset,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOutCubic,
    );
  }

  /// Bildirimden gelen [messageId] için bu kanalda ilgili mesaja kaydır.
  /// Mesajlar henüz yüklenmediyse istek bekletilir ve stream gelince denenir.
  void scrollToMessageId(String messageId) {
    _pendingScrollToMessageId = messageId;
    // StreamBuilder içinde mesajlar set edilince ayrıca tetiklenecek.
    // Burada erken denemeyi sadece clients hazırsa yapıyoruz.
    if (_scrollController.hasClients && _latestMessages.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _tryScrollToPendingMessageId();
      });
    }
  }

  void _tryScrollToPendingMessageId() {
    final targetId = _pendingScrollToMessageId;
    if (targetId == null || _latestMessages.isEmpty) return;
    if (!_scrollController.hasClients) return;

    final index =
        _latestMessages.indexWhere((m) => (m['id'] as String?) == targetId);
    if (index < 0) return;

    const estimatedItemHeight = 72.0;
    final targetOffset = (index * estimatedItemHeight).clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );

    _scrollController.animateTo(
      targetOffset,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOutCubic,
    );
    _pendingScrollToMessageId = null;
  }

  void _nextMatch() {
    if (_matchIndices.isEmpty) return;
    setState(() {
      _currentMatchIndex = (_currentMatchIndex + 1) % _matchIndices.length;
    });
    _scrollToIndex(_matchIndices[_currentMatchIndex]);
  }

  void _prevMatch() {
    if (_matchIndices.isEmpty) return;
    setState(() {
      _currentMatchIndex = (_currentMatchIndex - 1 + _matchIndices.length) %
          _matchIndices.length;
    });
    _scrollToIndex(_matchIndices[_currentMatchIndex]);
  }

  // Dış AppBar'dan gelen arama sorgusunu uygula
  void setSearchQuery(String query) {
    if (!mounted) return;
    _runSearch(query);
  }

  // Aramayı temizle
  void clearSearch() {
    if (!mounted) return;
    setState(() {
      _searchQuery = '';
      _matchIndices = [];
      _currentMatchIndex = 0;
    });
  }

  @override
  void dispose() {
    _typingThrottleTimer?.cancel();
    _typingCleanupTimer?.cancel();
    _controller.removeListener(_onTyping);
    UserService.instance.blockedUserIds.removeListener(_onBlockedUsersChanged);
    final seenAt = _latestSeenMessageAt();
    // Sayfa kapanmadan badge güncellenmeli (instant feedback)
    CommunityUnreadService.instance.markCommunityRead(
      communityId: widget.communityId,
      seenMessageAt: seenAt,
    );
    _reactionsChannel?.unsubscribe();
    if (_reactionsChannel != null) supabase.removeChannel(_reactionsChannel!);
    if (_realtimeChannel != null) {
      _realtimeChannel!.unsubscribe();
      supabase.removeChannel(_realtimeChannel!);
    }
    _streamController?.close();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  DateTime? _latestSeenMessageAt() {
    if (_latestMessages.isEmpty) return DateTime.now().toUtc();
    DateTime? latest;
    for (final msg in _latestMessages) {
      final raw = msg['created_at']?.toString();
      if (raw == null || raw.trim().isEmpty) continue;
      final dt = DateTime.tryParse(raw)?.toUtc();
      if (dt == null) continue;
      if (latest == null || dt.isAfter(latest)) latest = dt;
    }
    return latest ?? DateTime.now().toUtc();
  }

  Future<void> _sendMessage() async {
    final membershipSvc = CommunityMembershipService.instance;
    final cachedMembership = membershipSvc.getCachedMembership(widget.communityId);
    final isMember =
        cachedMembership ?? await membershipSvc.isMember(widget.communityId);
    if (!isMember) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Mesaj yazmak için topluluğa katılmalısınız.'),
        ),
      );
      return;
    }
    final text = _controller.text.trim();
    final hasImage =
        _selectedImageBytes != null && _selectedImageBytes!.isNotEmpty;
    if (text.isEmpty && !hasImage) return;
    if (text.length > _maxCommunityMessageLength) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Mesaj en fazla 500 karakter olabilir.')),
      );
      return;
    }

    final user = supabase.auth.currentUser;
    if (user == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Mesaj göndermek için giriş yapmalısın.')),
      );
      return;
    }

    try {
      if (hasImage) {
        await _uploadAndSendImageDraft();
      }
      if (text.isNotEmpty) {
        final replyId = _replyMessage?.id;
        final fakeMsg = {
          'id': 'local_${DateTime.now().millisecondsSinceEpoch}',
          'community_id': widget.communityId,
          'category': widget.category,
          'profile_id': user.id,
          'content': text,
          'message_type': 'text',
          'created_at': DateTime.now().toUtc().toIso8601String(),
          if (replyId != null) 'reply_to_message_id': replyId,
          // Profil bilgisini ekle — avatar anında görünsün
          'profiles': _myProfile ?? {
            'nickname': null,
            'username': null,
            'full_name': null,
            'avatar_url': null,
          },
        };

        setState(() {
          _optimisticMessages.insert(0, fakeMsg);
          _replyMessage = null;
        });
        _typingThrottleTimer?.cancel();
        _controller.clear();

        if (_scrollController.hasClients) {
          Future.delayed(const Duration(milliseconds: 50), () {
            if (_scrollController.hasClients) {
              _scrollController.animateTo(
                0.0,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
              );
            }
          });
        }

        await MessageService().sendCommunityMessage(
          communityId: widget.communityId,
          profileId: user.id,
          content: text,
          messageType: 'text',
          category: widget.category,
          replyToMessageId: replyId,
        );
      }
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString();
      String message = 'Mesaj gönderilemedi: $e';
      if (raw.contains('SocketException') ||
          raw.contains('Network') ||
          raw.contains('Failed host lookup') ||
          raw.contains('Connection refused')) {
        message = 'İnternet bağlantısı yok. Lütfen kontrol edin.';
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  /// Yanıtlanan mesaja tıklanınca o mesajın olduğu yere kaydır.
  void _scrollToMessageId(
      String messageId, List<Map<String, dynamic>> messages) {
    final index = messages.indexWhere((m) => (m['id'] as String?) == messageId);
    if (index < 0 || !_scrollController.hasClients) return;
    const estimatedItemHeight = 72.0;
    final targetOffset = (index * estimatedItemHeight)
        .clamp(0.0, _scrollController.position.maxScrollExtent);
    _scrollController.animateTo(
      targetOffset,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOutCubic,
    );
  }

  void _showAttachSheet() {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: Text(
          'Görsel ekle',
          style: TextStyle(
            fontSize: 13,
            color: CupertinoColors.inactiveGray,
          ),
        ),
        actions: <Widget>[
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              _pickImageForDraft(ImageSource.camera);
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(CupertinoIcons.camera,
                    size: 24.0, color: CupertinoColors.systemBlue),
                const SizedBox(width: 10),
                Text(
                  'Kamera',
                  style: TextStyle(
                    fontSize: 20.0,
                    fontWeight: FontWeight.w400,
                    color: CupertinoColors.systemBlue,
                  ),
                ),
              ],
            ),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              _pickImageForDraft(ImageSource.gallery);
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(CupertinoIcons.photo,
                    size: 24.0, color: CupertinoColors.systemBlue),
                const SizedBox(width: 10),
                Text(
                  'Galeri',
                  style: TextStyle(
                    fontSize: 20.0,
                    fontWeight: FontWeight.w400,
                    color: CupertinoColors.systemBlue,
                  ),
                ),
              ],
            ),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(ctx),
          child: Text(
            'Vazgeç',
            style: TextStyle(
              fontSize: 20.0,
              fontWeight: FontWeight.w500,
              color: CupertinoColors.systemBlue,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickImageForDraft(ImageSource source) async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Görsel göndermek için giriş yapmalısın.')),
      );
      return;
    }
    final picker = ImagePicker();
    final xFile = await picker.pickImage(
        source: source, imageQuality: 85, maxWidth: 1600);
    if (xFile == null || !mounted) return;
    try {
      final bytes = await xFile.readAsBytes();
      if (bytes.isEmpty || !mounted) return;
      setState(() {
        _selectedImageBytes = bytes;
        _selectedMimeType = xFile.mimeType ?? 'image/jpeg';
      });
    } catch (e) {
      debugPrint('HATA: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Görsel okunamadı: $e')),
        );
      }
    }
  }

  Future<void> _uploadAndSendImageDraft() async {
    final bytes = _selectedImageBytes;
    if (bytes == null || bytes.isEmpty) return;
    final user = supabase.auth.currentUser;
    if (user == null) return;
    setState(() => _sendingImage = true);
    try {
      final fileName = '${DateTime.now().millisecondsSinceEpoch}.jpg';
      final filePath =
          'chat_images/community/${widget.communityId}/${widget.category}/$fileName';
      await supabase.storage.from('chat_uploads').uploadBinary(
            filePath,
            bytes,
            fileOptions: FileOptions(
              contentType: _selectedMimeType ?? 'image/jpeg',
              upsert: true,
            ),
          );
      final url = supabase.storage.from('chat_uploads').getPublicUrl(filePath);
      await MessageService().sendCommunityMessage(
        communityId: widget.communityId,
        profileId: user.id,
        content: url,
        messageType: 'image',
        category: widget.category,
        replyToMessageId: _replyMessage?.id,
      );
      setState(() {
        _selectedImageBytes = null;
        _selectedMimeType = null;
        _replyMessage = null;
      });
      if (_scrollController.hasClients) {
        Future.delayed(const Duration(milliseconds: 100), () {
          if (_scrollController.hasClients) {
            _scrollController.animateTo(0.0,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut);
          }
        });
      }
    } catch (e) {
      debugPrint('HATA: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Görsel yüklenemedi: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sendingImage = false);
    }
  }

  Future<void> _showCommunityReactionsSheet(ChatMessageRef message) async {
    final currentUser = supabase.auth.currentUser;
    final isNotMe = message.replyToProfileId != null &&
        currentUser != null &&
        message.replyToProfileId != currentUser.id;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: FluxColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: _reactionEmojis
                    .map(
                      (e) => GestureDetector(
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _toggleReaction(message.id, e);
                        },
                        child: Text(
                          e,
                          style: const TextStyle(
                            fontSize: 28,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              if (isNotMe) ...[
                const SizedBox(height: 20),
                const Divider(color: Colors.white10),
                ListTile(
                  leading: const Icon(Icons.flag_outlined,
                      color: FluxColors.textSecondary),
                  title: const Text('Şikayet Et',
                      style: TextStyle(color: FluxColors.textPrimary)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _reportMessage(
                        message.id, message.content, message.replyToProfileId!);
                  },
                ),
                ListTile(
                  leading:
                      const Icon(Icons.block_outlined, color: FluxColors.error),
                  title: const Text('Kullanıcıyı Engelle',
                      style: TextStyle(color: FluxColors.error)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showBlockConfirmation(message.replyToProfileId!,
                        message.id, message.content);
                  },
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final currentUserId = supabase.auth.currentUser?.id;

    return Stack(
      children: [
        Positioned.fill(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: _messagesStream,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: SpinningFluxLogo(size: 48));
              }
              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Mesajlar yüklenemedi.\n${snapshot.error}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: FluxColors.error),
                    ),
                  ),
                );
              }

              final streamMessages = snapshot.data ?? [];
              final completeMessages = <Map<String, dynamic>>[];
              completeMessages.addAll(streamMessages);
              
              for (final optMsg in _optimisticMessages.reversed) {
                 final exists = streamMessages.take(15).any((m) => 
                     m['profile_id'] == optMsg['profile_id'] && 
                     m['content'] == optMsg['content'] && 
                     m['message_type'] == optMsg['message_type']);
                 if (!exists) {
                     completeMessages.insert(0, optMsg);
                 }
              }
              final messages = completeMessages;
              _latestMessages = messages;

              // Bildirimle istenen mesaja scroll işlemi: mesajlar stream üzerinden
              // geldiği anda denenir.
              if (_pendingScrollToMessageId != null) {
                final pending = _pendingScrollToMessageId;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  if (_pendingScrollToMessageId != pending) return;
                  _tryScrollToPendingMessageId();
                });
              }

              if (messages.isEmpty && _optimisticMessages.isEmpty) {
                return Center(
                  child: Text(
                    'Henüz mesaj yok. İlk mesajı sen yaz!',
                    style: TextStyle(
                      color: FluxColors.textSecondary.withOpacity(0.9),
                      fontSize: 15,
                    ),
                  ),
                );
              }

              final ids = messages
                  .map((m) => m['id'] as String?)
                  .whereType<String>()
                  .toList();
              if (ids.isNotEmpty && (Set.of(ids) != Set.of(_lastMessageIds))) {
                _lastMessageIds = ids;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _loadReactionsForMessageIds(_lastMessageIds);
                });
              }

              int currentUnreadCount = 0;
              int? firstUnreadIndex;
              for (int i = 0; i < messages.length; i++) {
                final createdAtRaw = messages[i]['created_at']?.toString();
                final createdAt = createdAtRaw != null ? DateTime.tryParse(createdAtRaw)?.toUtc() : null;
                final isMe = messages[i]['profile_id'] == currentUserId;
                if (!isMe && _lastSeenBeforeOpen != null && createdAt != null && createdAt.isAfter(_lastSeenBeforeOpen!)) {
                  currentUnreadCount++;
                  firstUnreadIndex = i; // En yüksek index, yani en eski unread message bu olacak
                }
              }

              if (firstUnreadIndex != null && currentUnreadCount > 0 && !_hasScrolledToUnread) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted || !_scrollController.hasClients) return;
                  final targetOffset = (firstUnreadIndex! * 72.0).clamp(0.0, _scrollController.position.maxScrollExtent);
                  _scrollController.animateTo(
                    targetOffset,
                    duration: const Duration(milliseconds: 400),
                    curve: Curves.easeOutCubic,
                  );
                  if (mounted) {
                    setState(() {
                      _hasScrolledToUnread = true;
                      _unreadCount = currentUnreadCount;
                    });
                  }
                });
              } else if (mounted && _unreadCount != currentUnreadCount) {
                 WidgetsBinding.instance.addPostFrameCallback((_) {
                   if (mounted) setState(() => _unreadCount = currentUnreadCount);
                 });
              }

              return ListView.builder(
                controller: _scrollController,
                reverse: true,
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.only(
                    left: 4.0,
                    right: 4.0,
                    top: widget.topPadding + 8.0,
                    bottom: 60.0 + MediaQuery.of(context).padding.bottom),
                itemCount: messages.length + 1,
                itemBuilder: (context, index) {
                  // index 0 = yazıyor indikatörü (en alta, son mesajın hemen altına)
                  if (index == 0) {
                    return AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      child: _typingUsers.isEmpty
                          ? const SizedBox.shrink()
                          : CommunityTypingIndicator(
                              typingUsers: _typingUsers.values.toList(),
                            ),
                    );
                  }
                  final msg = messages[index - 1];
                  final isCurrentMatch = _matchIndices.isNotEmpty &&
                      (index - 1) == _matchIndices[_currentMatchIndex];
                  final isMe = msg['profile_id'] == currentUserId;
                  final content = msg['content'] as String? ?? '';
                  final messageType = msg['message_type'] as String? ?? 'text';
                  final isImage = messageType == 'image';
                  final userId = msg['profile_id'] as String? ?? '';
                  // reversed list: index-1 = current, index = older msg, index-2 = newer msg
                  final nextMsg =
                      index < messages.length ? messages[index] : null;
                  final nextUserId = nextMsg?['profile_id'] as String?;
                  final isFirstInSequence =
                      index == messages.length || userId != nextUserId;
                  final prevMsg = index >= 2 ? messages[index - 2] : null;
                  final sameUserBelow = prevMsg != null &&
                      userId == (prevMsg['profile_id'] as String?);
                  final bubbleBottomMargin = sameUserBelow ? 2.0 : 8.0;
                  final isLastInSequence = index == 1 ||
                      userId != (prevMsg?['profile_id'] as String?);
                  final nextDateKey = nextMsg != null
                      ? _dateKey(nextMsg['created_at'] as String?)
                      : '';
                  final currDateKey = _dateKey(msg['created_at'] as String?);
                  final showDateSeparator = index == messages.length ||
                      currDateKey != nextDateKey;
                  final dateLabel =
                      _formatDateSeparator(msg['created_at'] as String?);
                  final createdAtRaw = msg['created_at']?.toString();
                  final createdAt = createdAtRaw != null
                      ? DateTime.tryParse(createdAtRaw)?.toUtc()
                      : null;
                  final olderMsgCreatedAtRaw =
                      nextMsg?['created_at']?.toString();
                  final olderMsgCreatedAt = olderMsgCreatedAtRaw != null
                      ? DateTime.tryParse(olderMsgCreatedAtRaw)?.toUtc()
                      : null;
                  final isUnread = !isMe &&
                      _lastSeenBeforeOpen != null &&
                      createdAt != null &&
                      createdAt.isAfter(_lastSeenBeforeOpen!);
                  final olderIsReadOrMissing = olderMsgCreatedAt == null ||
                      _lastSeenBeforeOpen == null ||
                      !olderMsgCreatedAt.isAfter(_lastSeenBeforeOpen!);
                  final showNewMessagesSeparator =
                      isUnread && olderIsReadOrMissing;
                  final profileRaw = msg['profiles'];
                  final profile = profileRaw is Map<String, dynamic>
                      ? profileRaw
                      : (profileRaw is Map
                          ? Map<String, dynamic>.from(profileRaw as Map)
                          : null);
                  final nickname = (profile?['nickname'] as String?)?.trim();
                  final username = (profile?['username'] as String?)?.trim();
                  final fullName = (profile?['full_name'] as String?)?.trim();
                  final rawDisplayName =
                      (nickname != null && nickname.isNotEmpty)
                          ? nickname
                          : (username != null && username.isNotEmpty)
                              ? username
                              : (fullName != null && fullName.isNotEmpty
                                  ? fullName
                                  : null);
                  final displayName =
                      FluxColors.sanitizeDisplayName(rawDisplayName);
                  final fallbackLabel =
                      displayName ?? (isMe ? 'Sen' : 'Kullanıcı');
                  final avatarUrl = (profile?['avatar_url'] as String?)?.trim();
                  final messageId = msg['id'] as String?;
                  final replyToId = msg['reply_to_message_id'] as String?;
                  String? replyPreview;
                  String? replyToSenderName;
                  String? replyToProfileIdForQuote;
                  if (replyToId != null && replyToId.isNotEmpty) {
                    try {
                      Map<String, dynamic>? original;
                      for (final m in messages) {
                        if (m['id'] == replyToId) {
                          original = m;
                          break;
                        }
                      }
                      if (original != null) {
                        final origType =
                            original['message_type'] as String? ?? 'text';
                        replyPreview = origType == 'image'
                            ? 'Fotoğraf'
                            : (original['content'] as String?)?.trim();
                        if (replyPreview == null) replyPreview = '';
                        final origUserId =
                            original['profile_id'] as String? ?? '';
                        replyToProfileIdForQuote = origUserId;
                        final origProfile = original['profiles'];
                        final origMap = origProfile is Map<String, dynamic>
                            ? origProfile
                            : (origProfile is Map
                                ? Map<String, dynamic>.from(origProfile as Map)
                                : null);
                        final origNick =
                            (origMap?['nickname'] as String?)?.trim();
                        final origUser =
                            (origMap?['username'] as String?)?.trim();
                        final origFull =
                            (origMap?['full_name'] as String?)?.trim();
                        final origRaw =
                            (origNick != null && origNick.isNotEmpty)
                                ? origNick
                                : (origUser != null && origUser.isNotEmpty)
                                    ? origUser
                                    : (origFull != null && origFull.isNotEmpty
                                        ? origFull
                                        : null);
                        replyToSenderName =
                            FluxColors.sanitizeDisplayName(origRaw) ??
                                'Kullanıcı';
                      }
                    } catch (_) {
                      // Original message not found or invalid: do not render reply block
                    }
                  }

                  // Animasyon: Son 5 saniye
                  bool shouldAnimate = false;
                  if (createdAt != null) {
                    final diff = DateTime.now().difference(createdAt);
                    if (diff.inSeconds < 5 && diff.inSeconds > -60)
                      shouldAnimate = true;
                  }

                  final isOptimisticLocal = messageId != null && messageId.startsWith('local_');
                  if (isMe && !isOptimisticLocal) {
                    shouldAnimate = false;
                  }

                  return _SlideFadeTransition(
                    key: messageId != null ? ValueKey(messageId) : null,
                    animate: shouldAnimate,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showDateSeparator && dateLabel.isNotEmpty)
                          _DateSeparatorChip(label: dateLabel),
                        if (showNewMessagesSeparator)
                          const _NewMessagesSeparatorChip(),
                        _SwipeToReplyWrapper(
                          isMe: isMe,
                          onReply: messageId != null
                              ? () => setState(() {
                                    _replyMessage = ChatMessageRef(
                                      id: messageId,
                                      content: content,
                                      replyToProfileId: userId,
                                      replyToDisplayName: fallbackLabel,
                                    );
                                  })
                              : () {},
                          onLongPress: messageId != null
                              ? () => _showCommunityReactionsSheet(
                                    ChatMessageRef(
                                      id: messageId,
                                      content: content,
                                      replyToProfileId: userId,
                                    ),
                                  )
                              : () {},
                          child: _ChatBubble(
                            isMe: isMe,
                            text: content,
                            isImage: isImage,
                            senderLabel: fallbackLabel,
                            avatarUrl: avatarUrl?.isNotEmpty == true
                                ? avatarUrl
                                : null,
                            userId: isMe ? null : userId,
                            isFirstInSequence: isFirstInSequence,
                            isLastInSequence: isLastInSequence,
                            createdAt: msg['created_at'] as String?,
                            bottomMargin: bubbleBottomMargin,
                            replyPreviewText: replyPreview,
                            replyToSenderName: replyToSenderName,
                            replyToProfileIdForQuote: replyToProfileIdForQuote,
                            onReplyPreviewTap: null,
                            messageId: messageId,
                            reactions: messageId != null
                                ? (_reactionsByMessageId[messageId] ?? [])
                                : [],
                            onReactionTap: messageId != null
                                ? (emoji) => _toggleReaction(messageId, emoji)
                                : null,
                            searchQuery: _searchQuery,
                            isPrimaryMatch: isCurrentMatch,
                            isPending: isOptimisticLocal,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
        if (_showScrollToBottom)
          Positioned(
            right: 16,
            bottom: 74 + MediaQuery.of(context).padding.bottom + (_selectedImageBytes != null || _replyMessage != null ? 70 : 0),
            child: GestureDetector(
              onTap: () {
                _scrollController.animateTo(
                  0.0,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOut,
                );
              },
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: FluxColors.surfaceElevated,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white, size: 28),
                  ),
                  if (_unreadCount > 0)
                    Positioned(
                      top: -4,
                      right: -4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: FluxColors.primaryAction,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _unreadCount > 99 ? '99+' : _unreadCount.toString(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_selectedImageBytes != null)
                _CommunityImageDraftPreview(
                  imageBytes: _selectedImageBytes!,
                  onRemove: () => setState(() {
                    _selectedImageBytes = null;
                    _selectedMimeType = null;
                  }),
                ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: _replyMessage == null
                    ? const SizedBox.shrink(key: ValueKey('no-reply'))
                    : _CommunityReplyPreviewCard(
                        key: const ValueKey('reply-preview'),
                        replyToName:
                            _replyMessage!.replyToDisplayName ?? 'Kullanıcı',
                        replyToAccentColor: FluxColors.accentForUserId(
                            _replyMessage!.replyToProfileId ?? ''),
                        content: _replyMessage!.content,
                        onClose: () => setState(() => _replyMessage = null),
                      ),
              ),
              ChatInputBar(
                controller: _controller,
                onSend: _sendMessage,
                onAttachTap: _showAttachSheet,
                sending: _sendingImage,
                hasImageDraft: _selectedImageBytes != null,
                maxMessageLength: _maxCommunityMessageLength,
                cooldownSeconds: 10,
                premiumStyle: false, // Arka plan barını tamamen kaldırıp blur koruması!
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Entry animation: slide up + fade in. Used for chat bubbles and date separators.
class _SlideFadeTransition extends StatefulWidget {
  final Widget child;
  final bool animate;

  const _SlideFadeTransition({
    super.key,
    required this.child,
    this.animate = true,
  });

  @override
  State<_SlideFadeTransition> createState() => _SlideFadeTransitionState();
}

class _SlideFadeTransitionState extends State<_SlideFadeTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _offset;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400), // Biraz daha yumuşak
    );
    _opacity = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutQuart),
    );
    _offset =
        Tween<Offset>(begin: const Offset(0, 0.5), end: Offset.zero).animate(
      CurvedAnimation(
          parent: _controller,
          curve: const Interval(0.0, 0.8, curve: Curves.easeOutCubic)),
    );

    if (widget.animate) {
      _controller.forward();
    } else {
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _offset,
        child: widget.child,
      ),
    );
  }
}

/// Tarih ayırıcı chip: "Bugün", "Dün", "dd MMMM" — koyu tema uyumlu.
class _DateSeparatorChip extends StatelessWidget {
  final String label;

  const _DateSeparatorChip({required this.label});

  @override
  Widget build(BuildContext context) {
    if (label.isEmpty) return const SizedBox.shrink();
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 16),
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.4),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

/// Unread boundary marker shown above first message sent after last exit.
class _NewMessagesSeparatorChip extends StatelessWidget {
  const _NewMessagesSeparatorChip();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.only(top: 4, bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              FluxColors.chatAccent.withOpacity(0.24),
              FluxColors.primaryAction.withOpacity(0.14),
            ],
          ),
          border: Border.all(
            color: FluxColors.chatAccent.withOpacity(0.55),
            width: 1,
          ),
        ),
        child: const Text(
          'Yeni Mesajlar',
          style: TextStyle(
            color: FluxColors.textPrimary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }
}

/// Image message as sticker: no bubble, rounded corners, timestamp overlaid bottom-right.
class _CommunityImageSticker extends StatelessWidget {
  final String url;
  final String timeStr;

  const _CommunityImageSticker({required this.url, required this.timeStr});

  static const double _radius = 18;

  @override
  Widget build(BuildContext context) {
    final maxW = MediaQuery.sizeOf(context).width * 0.7;
    return GestureDetector(
      onTap: () {
        showDialog<void>(
          context: context,
          barrierColor: Colors.black87,
          builder: (ctx) => GestureDetector(
            onTap: () => Navigator.of(ctx).pop(),
            child: Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.all(16),
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(_radius),
                  child: CachedNetworkImage(
                    imageUrl: url,
                    fit: BoxFit.contain,
                    placeholder: (_, __) => SizedBox(
                      height: 200,
                      child: Center(
                        child: CircularProgressIndicator(
                            color: FluxColors.chatAccent),
                      ),
                    ),
                    errorWidget: (_, __, ___) => const SizedBox(
                      height: 120,
                      child: Center(
                          child: Icon(Icons.broken_image_outlined,
                              color: Colors.white54, size: 48)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_radius),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxW, maxHeight: 280),
          child: Stack(
            alignment: Alignment.bottomRight,
            children: [
              CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                width: maxW,
                height: 280,
                placeholder: (_, __) => Container(
                  height: 180,
                  color: Colors.transparent,
                  alignment: Alignment.center,
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: FluxColors.chatAccent,
                    ),
                  ),
                ),
                errorWidget: (_, __, ___) => Container(
                  height: 120,
                  color: Colors.white.withOpacity(0.08),
                  alignment: Alignment.center,
                  child: const Icon(Icons.broken_image_outlined,
                      color: Colors.white54, size: 40),
                ),
              ),
              if (timeStr.isNotEmpty)
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      timeStr,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.white,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HighlightedCommunityText extends StatelessWidget {
  final String text;
  final String query;
  final bool isPrimary;

  const _HighlightedCommunityText({
    super.key,
    required this.text,
    required this.query,
    required this.isPrimary,
  });

  @override
  Widget build(BuildContext context) {
    const baseStyle = TextStyle(
      color: Colors.white,
      fontSize: 15.5,
      fontWeight: FontWeight.w400,
      height: 1.3,
      letterSpacing: 0.1,
    );

    if (query.isEmpty) {
      final filteredText = ContentFilterService.isObjectionable(text)
          ? ContentFilterService.scrubContent(text)
          : text;
      return Text(
        filteredText,
        style: baseStyle,
      );
    }
    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final spans = <TextSpan>[];
    int start = 0;
    while (true) {
      final index = lowerText.indexOf(lowerQuery, start);
      if (index < 0) {
        spans.add(TextSpan(
          text: text.substring(start),
          style: baseStyle,
        ));
        break;
      }
      if (index > start) {
        spans.add(TextSpan(
          text: text.substring(start, index),
          style: baseStyle,
        ));
      }
      spans.add(
        TextSpan(
          text: text.substring(index, index + lowerQuery.length),
          style: baseStyle.copyWith(
            backgroundColor: isPrimary
                ? Colors.amberAccent.withOpacity(0.7)
                : Colors.amber.withOpacity(0.35),
          ),
        ),
      );
      start = index + lowerQuery.length;
    }
    return Text.rich(
      TextSpan(children: spans),
    );
  }
}

/// One message bubble: Togg / Rica ederim style — premium, elite, modern.
/// [isFirstInSequence] false = aynı kullanıcının devamı; [isLastInSequence] false = altında aynı kullanıcı var (köşe keskin).
class _ChatBubble extends StatelessWidget {
  final bool isMe;
  final String text;
  final bool isImage;
  final String senderLabel;
  final String? avatarUrl;

  /// Kullanıcıya atanan sabit renk (avatar arka plan + isim) — Telegram tarzı.
  final String? userId;
  final bool isFirstInSequence;
  final bool isLastInSequence;
  final String? createdAt;

  /// Altında aynı kullanıcının mesajı varsa 2, yoksa 20. Null ise isFirstInSequence ile hesaplanır.
  final double? bottomMargin;
  final String? replyPreviewText;

  /// Display name of the user being replied to (shown in quoted block).
  final String? replyToSenderName;

  /// User id of the user being replied to (for accent color of the quoted block).
  final String? replyToProfileIdForQuote;
  final VoidCallback? onReplyPreviewTap;
  final String? messageId;
  final List<_ReactionGroup> reactions;
  final void Function(String emoji)? onReactionTap;
  final String searchQuery;
  final bool isPrimaryMatch;
  final bool isPending;

  const _ChatBubble({
    required this.isMe,
    required this.text,
    this.isImage = false,
    this.senderLabel = '',
    this.avatarUrl,
    this.userId,
    this.isFirstInSequence = true,
    this.isLastInSequence = true,
    this.createdAt,
    this.bottomMargin,
    this.replyPreviewText,
    this.replyToSenderName,
    this.replyToProfileIdForQuote,
    this.onReplyPreviewTap,
    this.messageId,
    this.reactions = const [],
    this.onReactionTap,
    this.searchQuery = '',
    this.isPrimaryMatch = false,
    this.isPending = false,
  });

  @override
  Widget build(BuildContext context) {
    final timeStr = _formatTimeHhMm(createdAt);
    const radius = 24.0;
    final Widget contentWidget;
    if (isImage && text.trim().isNotEmpty) {
      contentWidget = _CommunityImageSticker(url: text, timeStr: timeStr);
    } else {
      final bubbleContent = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (replyPreviewText != null && replyPreviewText!.trim().isNotEmpty)
            GestureDetector(
              onTap: onReplyPreviewTap,
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: isMe
                      ? Colors.black.withOpacity(0.05)
                      : Colors.black.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border(
                    left: BorderSide(
                      color: (replyToProfileIdForQuote != null &&
                              replyToProfileIdForQuote!.isNotEmpty)
                          ? FluxColors.accentForUserId(
                              replyToProfileIdForQuote!)
                          : Colors.white54,
                      width: 4,
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (replyToSenderName != null &&
                        replyToSenderName!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(
                          replyToSenderName!,
                          style: TextStyle(
                            color: (replyToProfileIdForQuote != null &&
                                    replyToProfileIdForQuote!.isNotEmpty)
                                ? FluxColors.accentForUserId(
                                    replyToProfileIdForQuote!)
                                : Colors.white70,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    Text(
                      replyPreviewText!.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.end,
            runSpacing: 2,
            children: [
              _HighlightedCommunityText(
                text: text,
                query: searchQuery,
                isPrimary: isPrimaryMatch,
              ),
              if (timeStr.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 10, bottom: 2, right: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        timeStr,
                        style: TextStyle(
                          fontSize: 10,
                          color: isMe ? Colors.white.withOpacity(0.65) : Colors.white54,
                        ),
                      ),
                      if (isMe) ...[
                        const SizedBox(width: 3),
                        Icon(
                          isPending ? Icons.schedule_rounded : Icons.check_rounded,
                          size: 11,
                          color: Colors.white.withOpacity(isPending ? 0.45 : 0.65),
                        ),
                      ]
                    ],
                  ),
                ),
            ],
          ),
        ],
      );
      contentWidget = Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
        decoration: BoxDecoration(
          color: isMe ? FluxColors.chatMyBubble : FluxColors.chatOtherBubble,
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.2),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: bubbleContent,
      );
    }
    final accentColor = userId != null && userId!.isNotEmpty
        ? FluxColors.accentForUserId(userId!)
        : FluxColors.accentForUsername(senderLabel);
    final label = isFirstInSequence && senderLabel.isNotEmpty
        ? Padding(
            padding: const EdgeInsets.only(bottom: 2, left: 4, right: 4),
            child: Text(
              senderLabel,
              style: TextStyle(
                color: accentColor,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          )
        : const SizedBox.shrink();
    final reactionChips = reactions.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 4, left: 4, right: 4),
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              alignment: isMe ? WrapAlignment.end : WrapAlignment.start,
              children: reactions
                  .map(
                    (r) => GestureDetector(
                      onTap: onReactionTap != null
                          ? () => onReactionTap!(r.emoji)
                          : null,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: r.myReact
                              ? FluxColors.chatAccent.withOpacity(0.35)
                              : Colors.white.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: r.myReact
                              ? Border.all(
                                  color: FluxColors.chatAccent.withOpacity(0.6),
                                  width: 1)
                              : null,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text(
                              r.emoji,
                              style: const TextStyle(
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${r.count}',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.white.withOpacity(0.95),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          );
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [label, contentWidget, reactionChips],
    );
    // Birden fazla mesaj varsa profil resmi son mesajın yanında; tek mesajda da son (o tek mesaj) yanında.
    final avatarWidget = isLastInSequence
        ? (avatarUrl != null && avatarUrl!.isNotEmpty
            ? CircleAvatar(
                radius: 14,
                backgroundColor: FluxColors.surfaceElevated,
                backgroundImage: CachedNetworkImageProvider(avatarUrl!),
              )
            : FluxDefaultAvatar(radius: 14, accentColor: accentColor))
        : const SizedBox(width: 28, height: 28);
    // Avatar tıklanınca o kullanıcının profil sayfasına git (targetUserId = mesaj gönderen).
    final avatar = GestureDetector(
      onTap: () {
        if (userId != null && (userId!.startsWith('mock') || userId!.startsWith('local'))) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Bu kullanıcının profili gizlidir.')),
          );
          return;
        }
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ProfilePage(targetUserId: userId),
          ),
        );
      },
      child: avatarWidget,
    );
    // Alt boşluk: aynı kullanıcının bir sonraki mesajı varsa 2px, farklı kullanıcı veya son mesajsa 20px (isLastInSequence).
    final margin = bottomMargin ?? (isLastInSequence ? 20.0 : 2.0);
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.only(bottom: margin),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.88),
        child: isMe
            ? Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Flexible(child: column),
                  const SizedBox(width: 4),
                  avatar,
                ],
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  avatar,
                  const SizedBox(width: 4),
                  Flexible(child: column),
                ],
              ),
      ),
    );
  }
}

/// Kaydırma ile yanıt: başkasının mesajı sağa, kendi mesajın sola kaydırılınca yanıt tetiklenir.
class _SwipeToReplyWrapper extends StatefulWidget {
  final bool isMe;
  final VoidCallback onReply;
  final VoidCallback onLongPress;
  final Widget child;

  const _SwipeToReplyWrapper({
    required this.isMe,
    required this.onReply,
    required this.onLongPress,
    required this.child,
  });

  @override
  State<_SwipeToReplyWrapper> createState() => _SwipeToReplyWrapperState();
}

class _SwipeToReplyWrapperState extends State<_SwipeToReplyWrapper>
    with SingleTickerProviderStateMixin {
  static const double _maxDrag = 80;
  static const double _replyThreshold = 44;
  double _dragDx = 0;
  double _snapFrom = 0;
  late AnimationController _snapController;

  void _onSnapTick() => setState(() {});

  @override
  void initState() {
    super.initState();
    _snapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _snapController.addListener(_onSnapTick);
  }

  @override
  void dispose() {
    _snapController.removeListener(_onSnapTick);
    _snapController.dispose();
    super.dispose();
  }

  void _onDragStart(DragStartDetails _) {
    _snapController.stop();
    _snapController.reset();
  }

  void _onDragUpdate(DragUpdateDetails d) {
    final dx = d.delta.dx;
    setState(() {
      if (widget.isMe) {
        _dragDx = (_dragDx + dx).clamp(-_maxDrag, 0.0);
      } else {
        _dragDx = (_dragDx + dx).clamp(0.0, _maxDrag);
      }
    });
  }

  void _onDragEnd(DragEndDetails _) {
    final triggered =
        widget.isMe ? _dragDx <= -_replyThreshold : _dragDx >= _replyThreshold;
    if (triggered) widget.onReply();
    _snapFrom = _dragDx;
    setState(() => _dragDx = 0);
    _snapController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final isSnapping = _snapController.isAnimating ||
        _snapController.status == AnimationStatus.forward;
    final offset =
        isSnapping ? _snapFrom * (1 - _snapController.value) : _dragDx;
    final showHint =
        (widget.isMe && offset < -8) || (!widget.isMe && offset > 8);
    return GestureDetector(
      onLongPress: widget.onLongPress,
      onHorizontalDragStart: _onDragStart,
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
      child: ClipRect(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (showHint)
              Positioned(
                left: widget.isMe ? null : 12,
                right: widget.isMe ? 12 : null,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Icon(
                    Icons.reply_rounded,
                    size: 22,
                    color: FluxColors.chatAccent.withOpacity(
                      (offset.abs() / _replyThreshold).clamp(0.2, 1.0),
                    ),
                  ),
                ),
              ),
            Transform.translate(
              offset: Offset(offset, 0),
              child: widget.child,
            ),
          ],
        ),
      ),
    );
  }
}

/// Draft image preview above the input: thumbnail + remove button.
class _CommunityImageDraftPreview extends StatelessWidget {
  final Uint8List imageBytes;
  final VoidCallback onRemove;

  const _CommunityImageDraftPreview({
    super.key,
    required this.imageBytes,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.25),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            Image.memory(
              imageBytes,
              height: 120,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onRemove,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  margin: const EdgeInsets.all(6),
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close, color: Colors.white, size: 18),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Telegram-style reply preview card above the text field: 4px accent line, "Replying to [Name]", body, close.
class _CommunityReplyPreviewCard extends StatelessWidget {
  final String replyToName;
  final Color replyToAccentColor;
  final String content;
  final VoidCallback onClose;

  const _CommunityReplyPreviewCard({
    super.key,
    required this.replyToName,
    required this.replyToAccentColor,
    required this.content,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: FluxColors.surface.withOpacity(0.95),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            decoration: BoxDecoration(
              color: replyToAccentColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Replying to $replyToName',
                  style: TextStyle(
                    color: replyToAccentColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  content,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: FluxColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded,
                size: 18, color: FluxColors.textSecondary),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

class ChatMessageRef {
  final String id;
  final String content;

  /// Yanıtlanan mesajın sahibinin profile_id — yanıt önizleme çizgisinde onun rengi kullanılır.
  final String? replyToProfileId;

  /// Yanıtlanan mesajın sahibinin görünen adı — "Replying to [name]" için.
  final String? replyToDisplayName;

  ChatMessageRef({
    required this.id,
    required this.content,
    this.replyToProfileId,
    this.replyToDisplayName,
  });
}

/// İnceliği ve minimalist yapısıyla hiç yer kaplamayan yüzen sağ menü.
class _CompactVerticalTabBar extends StatelessWidget {
  final TabController controller;
  final int supportUnreadCount;

  const _CompactVerticalTabBar({
    super.key,
    required this.controller,
    this.supportUnreadCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.06),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: Colors.white.withOpacity(0.08),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 10,
                    spreadRadius: 2,
                  )
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildTab(0, Icons.chat_bubble_outline_rounded, FluxColors.chatAccent),
                  const SizedBox(height: 8),
                  _buildTab(1, Icons.build_outlined, const Color(0xFF00BFA5)), // Yeşilimsi mavi
                  const SizedBox(height: 8),
                  // Siren hissi vermesi için aktif bildirim/alarm ikonu ve turuncu renk
                  _buildTab(2, Icons.notifications_active_rounded, Colors.deepOrangeAccent, showBadge: supportUnreadCount > 0, badgeCount: supportUnreadCount),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTab(int index, IconData iconData, Color activeColor, {bool showBadge = false, int badgeCount = 0}) {
    final isSelected = controller.index == index;
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        controller.animateTo(index);
      },
      behavior: HitTestBehavior.opaque,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            width: 32, // İkonlara uygun biraz genişlik
            height: 32, // Metin olmadığı için kare ve kompakt form
            decoration: BoxDecoration(
              color: isSelected ? activeColor.withOpacity(0.85) : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              border: isSelected ? Border.all(color: Colors.white.withOpacity(0.2), width: 0.5) : null,
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: activeColor.withOpacity(0.3),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      )
                    ]
                  : null,
            ),
            child: Center(
              child: Icon(
                iconData,
                size: 18,
                color: isSelected ? Colors.white : Colors.white54,
              ),
            ),
          ),
          if (showBadge)
            Positioned(
              top: -4,
              right: -4,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: Color(0xFFFF8C00),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 2)),
                  ],
                ),
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                child: Center(
                  child: Text(
                    badgeCount > 99 ? '99+' : badgeCount.toString(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// TabBarView yerine tum childlari bastan init eden IndexedStack tabanli tab view.
/// Hic ziyaret edilmemis tab'lar bile Realtime kanallarini hemen kurar.
class _IndexedTabView extends StatefulWidget {
  final TabController controller;
  final List<Widget> children;

  const _IndexedTabView({
    required this.controller,
    required this.children,
  });

  @override
  State<_IndexedTabView> createState() => _IndexedTabViewState();
}

class _IndexedTabViewState extends State<_IndexedTabView> {
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.controller.index;
    widget.controller.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    if (!widget.controller.indexIsChanging) return;
    if (mounted) setState(() => _currentIndex = widget.controller.index);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTabChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: _currentIndex,
      children: widget.children,
    );
  }
}
