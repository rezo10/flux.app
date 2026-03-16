import 'dart:async';
import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../../supabase_client.dart';
import '../../theme.dart';
import '../../services/community_unread_service.dart';
import '../../services/support_unread_service.dart';
import '../../services/dm_unread_service.dart';
import '../../services/haptic_service.dart';
import '../../services/in_app_notification_listener.dart';
import '../../services/notification_service.dart';
import '../../services/presence_service.dart';
import '../../services/user_service.dart';
import '../../widgets/flux_background.dart';
import '../../widgets/in_app_notification_overlay.dart';
import '../showcase/showcase_page.dart';
import '../communities/communities_page.dart';
import '../feed/create_post_page.dart';
import '../feed/feed_page.dart';
import '../news/news_page.dart';
import '../profile/profile_page.dart';

class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold>
    with WidgetsBindingObserver {
  static const String _onboardingSeenKey = 'flux_onboarding_v1_seen';
  static const String _onboardingForceKey = 'flux_onboarding_v1_force_show';
  int _currentIndex = 0;
  int _feedRefreshTrigger = 0;
  int _profileRefreshTrigger = 0;
  final ValueNotifier<bool> _profileNeedsRefresh = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _feedNeedsRefresh = ValueNotifier<bool>(false);

  /// Ev simgesine basıldığında (zaten Akış'tayken) FeedPage scroll-to-top veya refresh yapar.
  final ValueNotifier<int> _feedTabTappedWhileVisible = ValueNotifier<int>(0);

  /// Gönderi başarıyla oluşturulduğunda artar; FeedPage bu sayede yenileyip başarı sesini çalar.
  final ValueNotifier<int> _postCreatedCounter = ValueNotifier<int>(0);

  /// Profil sayfasından "Aracımla İlgili Tartışmalar" butonuna basınca,
  /// FeedPage'e bu filtreyi iletmek için kullanılır.
  final ValueNotifier<Map<String, dynamic>?> _feedFilterRequest =
      ValueNotifier<Map<String, dynamic>?>(null);
  StreamSubscription? _authSubscription;
  StreamSubscription? _profileSubscription;
  Timer? _unreadRefreshTimer;
  String? _currentUserAvatarUrl;
  bool _isTabBarVisible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _authSubscription = supabase.auth.onAuthStateChange.listen((data) {
      if (mounted) setState(() {});
      _loadBlockedUsers();
      _refreshCommunityUnread(force: true);
      _refreshDmUnread(force: true);
      _listenToProfileAvatar();
      if (!kIsWeb) {
        NotificationService.instance.updateToken();
      }
    });
    CommunityUnreadService.instance.hasAnyUnreadNotifier
        .addListener(_onUnreadChanged);
    CommunityUnreadService.instance.totalUnreadCountNotifier
        .addListener(_onUnreadChanged);
    SupportUnreadService.instance.hasAnyUnreadNotifier
        .addListener(_onUnreadChanged);
    // İlk frame anında render olsun — unread badge'ler paralel yüklenir
    Future.microtask(() => Future.wait([
      _refreshCommunityUnread(),
      _refreshSupportUnread(),
      _refreshDmUnread(),
    ]));
    // Ağır servisler daha geç başlasın (UI tam render olduktan sonra)
    Future.delayed(const Duration(milliseconds: 2000), () {
      if (!mounted) return;
      PresenceService.instance.init();
      _loadBlockedUsers();
      // In-app bildirim listener başlat
      InAppNotificationListener.instance.startListening();
    });
    // Onboarding en sonda
    Future.delayed(const Duration(milliseconds: 2500), () {
      if (!mounted) return;
      _maybeShowOnboarding();
    });
    // Bildirim tıklama → tab geçiş sinyalini dinle
    NotificationService.pendingTabIndex.addListener(_onPendingTabNav);
    _listenToProfileAvatar();
  }

  void _listenToProfileAvatar() {
    _profileSubscription?.cancel();
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) {
      if (mounted) {
        if (_currentUserAvatarUrl != null) {
          setState(() => _currentUserAvatarUrl = null);
        }
      }
      return;
    }
    _profileSubscription = supabase
        .from('profiles')
        .stream(primaryKey: ['id'])
        .eq('id', userId)
        .listen((data) {
      if (data.isNotEmpty && mounted) {
        final newAvatar = data.first['avatar_url']?.toString();
        if (_currentUserAvatarUrl != newAvatar) {
          setState(() {
            _currentUserAvatarUrl = newAvatar;
          });
        }
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription?.cancel();
    _profileSubscription?.cancel();
    _unreadRefreshTimer?.cancel();
    CommunityUnreadService.instance.hasAnyUnreadNotifier
        .removeListener(_onUnreadChanged);
    CommunityUnreadService.instance.totalUnreadCountNotifier
        .removeListener(_onUnreadChanged);
    SupportUnreadService.instance.hasAnyUnreadNotifier
        .removeListener(_onUnreadChanged);
    NotificationService.pendingTabIndex.removeListener(_onPendingTabNav);
    InAppNotificationListener.instance.stopListening();
    _profileNeedsRefresh.dispose();
    _feedNeedsRefresh.dispose();
    _feedTabTappedWhileVisible.dispose();
    _postCreatedCounter.dispose();
    _feedFilterRequest.dispose();
    PresenceService.instance.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshCommunityUnread(force: true);
      _refreshSupportUnread(force: true);
      _refreshDmUnread(force: true);
    }
  }

  void _onUnreadChanged() {
    if (!mounted) return;
    setState(() {});
  }

  /// Bildirime tıklanınca doğru tab'a geç.
  void _onPendingTabNav() {
    final idx = NotificationService.pendingTabIndex.value;
    if (idx == null || !mounted) return;
    NotificationService.pendingTabIndex.value = null; // Sinyali sıfırla
    setState(() => _currentIndex = idx);
  }

  Future<void> _refreshCommunityUnread({bool force = false}) async {
    await CommunityUnreadService.instance.refreshHasAnyUnread(force: force);
  }

  Future<void> _refreshSupportUnread({bool force = false}) async {
    await SupportUnreadService.instance.refreshHasAnyUnread(force: force);
  }

  Future<void> _refreshDmUnread({bool force = false}) async {
    await DmUnreadService.instance.refreshHasAnyUnread(force: force);
  }

  Future<void> _openPostCreation() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CreatePostPage(
          onPostCreated: () {
            if (!mounted) return;
            setState(() {
              _currentIndex = 0;
              _profileRefreshTrigger++;
            });
            _feedTabTappedWhileVisible.value++;
            _postCreatedCounter.value++;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Tartışma yayınlandı.')),
            );
          },
        ),
      ),
    );
  }

  Future<void> _loadBlockedUsers() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      UserService.instance.clearBlocked();
      return;
    }
    await UserService.instance.loadBlockedUsers(user.id);
  }

  Future<void> _maybeShowOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    final forceShow = prefs.getBool(_onboardingForceKey) ?? false;
    final hasSeenOnboarding = prefs.getBool(_onboardingSeenKey) ?? false;
    if ((!forceShow && hasSeenOnboarding) || !mounted) return;

    // Mark as seen immediately to prevent duplicate dialogs when MainScaffold
    // gets rebuilt/recreated during the same startup cycle.
    await prefs.setBool(_onboardingSeenKey, true);
    if (forceShow) {
      await prefs.setBool(_onboardingForceKey, false);
    }

    final selectedTab = await showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _FeatureOnboardingDialog(),
    );
    if (!mounted || selectedTab == null) return;

    if (selectedTab == 2) {
      setState(() => _currentIndex = 0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openPostCreation();
      });
      return;
    }
    setState(() => _currentIndex = selectedTab);
  }

  Widget build(BuildContext context) {
    final hasCommunityUnread = CommunityUnreadService.instance.hasAnyUnread;
    final hasSupportUnread = SupportUnreadService.instance.hasAnyUnread;
    final pages = [
      FeedPage(
        refreshTrigger: _feedRefreshTrigger,
        onLikeChanged: () => _profileNeedsRefresh.value = true,
        feedTabTappedWhileVisible: _feedTabTappedWhileVisible,
        postCreatedCounter: _postCreatedCounter,
        onCreateTopicTap: _openPostCreation,
        filterRequest: _feedFilterRequest,
      ),
      const NewsPage(),
      const ShowcasePage(),
      const CommunitiesPage(),
      ProfilePage(
        refreshTrigger: _profileRefreshTrigger,
        onLikeChanged: () => _feedNeedsRefresh.value = true,
        onGoToGarageFeed: (vehicle) {
          // Önce Akış sekmesine geç
          setState(() => _currentIndex = 0);
          // Hafif bir gecikme ile filtreyi gönder ki sayfa oluşsun/hazır olsun
          Future.delayed(const Duration(milliseconds: 50), () {
            if (mounted) _feedFilterRequest.value = vehicle;
          });
        },
      ),
    ];
    return Scaffold(
      backgroundColor: FluxColors.background,
      extendBody: true,
      extendBodyBehindAppBar: true,
      body: NotificationListener<UserScrollNotification>(
        onNotification: (notification) {
          // Tab bar yalnızca Ana Sayfa (Feed) sekmesinde gizlenir
          if (_currentIndex != 0) {
            if (!_isTabBarVisible) setState(() => _isTabBarVisible = true);
            return false;
          }
          if (notification.direction == ScrollDirection.reverse) {
            if (_isTabBarVisible) setState(() => _isTabBarVisible = false);
          } else if (notification.direction == ScrollDirection.forward) {
            if (!_isTabBarVisible) setState(() => _isTabBarVisible = true);
          }
          return false;
        },
        child: Stack(
          children: [
            FluxBackground(
              child: IndexedStack(
                index: _currentIndex,
                children: pages,
              ),
            ),
            const InAppNotificationOverlay(),
          ],
        ),
      ),
      floatingActionButton: _currentIndex == 0
          ? AnimatedSlide(
              duration: const Duration(milliseconds: 300),
              offset: _isTabBarVisible ? Offset.zero : const Offset(0, 2),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 300),
                opacity: _isTabBarVisible ? 1.0 : 0.0,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: FloatingActionButton(
                    onPressed: _openPostCreation,
                    backgroundColor: const Color(0xFF224A90),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    child: const Icon(Icons.add_rounded, size: 26),
                  ),
                ),
              ),
            )
          : null,
      bottomNavigationBar: AnimatedSlide(
        duration: const Duration(milliseconds: 300),
        offset: _isTabBarVisible ? Offset.zero : const Offset(0, 1.5),
        child: _AnimatedTabBar(
          currentIndex: _currentIndex,
          hasCommunityUnread: hasCommunityUnread,
          communityUnreadCount: CommunityUnreadService.instance.totalUnreadCount,
          hasSupportUnread: hasSupportUnread,
          avatarUrl: _currentUserAvatarUrl,
          onTap: (index) {
          HapticService.instance.selectionClick();
          if (index == 0 && _currentIndex == 0) {
            _feedTabTappedWhileVisible.value++;
            return;
          }
          final feedNeeds = _feedNeedsRefresh.value;
          final profileNeeds = _profileNeedsRefresh.value;
          if (index == 0 && feedNeeds) {
            _feedRefreshTrigger++;
            _feedNeedsRefresh.value = false;
          } else if (index == 4 && profileNeeds) {
            _profileRefreshTrigger++;
            _profileNeedsRefresh.value = false;
          }
          if (index == 3) {
            _refreshSupportUnread(force: true);
          }
          setState(() => _currentIndex = index);
        },
      ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Custom Floating Animated Tab Bar
// ─────────────────────────────────────────────────────────────────────────────

class _AnimatedTabBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final bool hasCommunityUnread;
  final int communityUnreadCount;
  final bool hasSupportUnread;
  final String? avatarUrl;

  // Bar arka planı: uygulama bg (#0F141C) ile belirgin kontrast saglar
  static const _tabBarBg = Color(0xFF1E2D45);        // acık lacivert — ayirt edilebilir
  static const _activeColor = Color(0xFF5BA3F5);     // parlak royal blue
  static const _activePill = Color(0x2E5BA3F5);      // %18 opacity pill
  static const _inactiveColor = Color(0xFF6B7A99);   // daha aydınlık muted mavi-gri

  const _AnimatedTabBar({
    required this.currentIndex,
    required this.onTap,
    required this.hasCommunityUnread,
    required this.communityUnreadCount,
    required this.hasSupportUnread,
    this.avatarUrl,
  });

  @override
  Widget build(BuildContext context) {
    final items = [
      const _TabItem(
        label: 'Akış',
        inactiveIcon: CupertinoIcons.house,
        activeIcon: CupertinoIcons.house_fill,
      ),
      const _TabItem(
        label: 'Haberler',
        inactiveIcon: CupertinoIcons.news_solid,
        activeIcon: CupertinoIcons.news_solid,
      ),
      const _TabItem(
        label: 'Vitrin',
        inactiveIcon: CupertinoIcons.cart,
        activeIcon: CupertinoIcons.cart_fill,
      ),
      _TabItem(
        label: 'Topluluk',
        inactiveIcon: CupertinoIcons.chat_bubble_2,
        activeIcon: CupertinoIcons.chat_bubble_2_fill,
        hasBadge: hasCommunityUnread || hasSupportUnread,
        unreadCount: communityUnreadCount,
        badgeColors: hasSupportUnread
            ? const [Color(0xFFFFB75E), Color(0xFFED8F03)]
            : const [Color(0xFF5EE6FF), Color(0xFF00B2FF)],
      ),
      _TabItem(
        label: 'Profil',
        inactiveIcon: CupertinoIcons.person_crop_circle,
        activeIcon: CupertinoIcons.person_crop_circle_fill,
        avatarUrl: avatarUrl,
      ),
    ];

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
        child: Container(
          height: 60,
          decoration: BoxDecoration(
            color: _tabBarBg,
            borderRadius: const BorderRadius.all(Radius.circular(30)),
            // İnce beyaz border: bar'ı arka plandan görselce ayırır
            border: Border.all(
              color: const Color(0x1AFFFFFF), // %10 beyaz
              width: 1.0,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x70000000),   // daha güçlü gölge
                blurRadius: 24,
                offset: Offset(0, 8),
              ),
              BoxShadow(
                color: Color(0x145BA3F5),   // hafif mavi parıltı
                blurRadius: 12,
                offset: Offset(0, 2),
              ),
            ],
          ),
          // spaceEvenly: tabın kendi doğal boyutu; aktif pill büyükük,
          // pasifler küçük — aralarında eşit boşluk oluşur.
          // Bu doğrudan referans görseldeki düzen.
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List.generate(items.length, (i) {
              final isActive = i == currentIndex;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTap(i),
                child: _TabCell(
                  item: items[i],
                  isActive: isActive,
                  activeColor: _activeColor,
                  activePill: _activePill,
                  inactiveColor: _inactiveColor,
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _TabItem {
  final String label;
  final IconData inactiveIcon;
  final IconData activeIcon;
  final String? avatarUrl;
  final bool hasBadge;
  final List<Color>? badgeColors;
  final int unreadCount;

  const _TabItem({
    required this.label,
    required this.inactiveIcon,
    required this.activeIcon,
    this.avatarUrl,
    this.hasBadge = false,
    this.badgeColors,
    this.unreadCount = 0,
  });
}

/// Her tab hücresi — referans görseli tam kopyalar.
/// Aktif → doğal genişliğinde pill (ikon + label)  [AnimatedContainer]
/// Pasif → sadece ikon, küçük yuvarlak kutu
/// Row(spaceEvenly) aralarındaki boşluğu dengeler — hicbir zaman taşmaz.
class _TabCell extends StatelessWidget {
  final _TabItem item;
  final bool isActive;
  final Color activeColor;
  final Color activePill;
  final Color inactiveColor;

  const _TabCell({
    required this.item,
    required this.isActive,
    required this.activeColor,
    required this.activePill,
    required this.inactiveColor,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      padding: isActive
          ? const EdgeInsets.symmetric(horizontal: 14, vertical: 9)
          : const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isActive ? activePill : Colors.transparent,
        borderRadius: BorderRadius.circular(24),
      ),
      // Row — içerik kadar genişlik (mainAxisSize.min)
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (child, anim) =>
                    FadeTransition(opacity: anim, child: child),
                child: (item.avatarUrl != null && item.avatarUrl!.isNotEmpty)
                    ? Container(
                        key: ValueKey('avatar_${isActive}'),
                        width: 25,
                        height: 25,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: isActive
                              ? Border.all(color: activeColor, width: 1.5)
                              : Border.all(color: inactiveColor.withOpacity(0.5), width: 1),
                          image: DecorationImage(
                            image: CachedNetworkImageProvider(item.avatarUrl!),
                            fit: BoxFit.cover,
                          ),
                        ),
                      )
                    : Icon(
                        isActive ? item.activeIcon : item.inactiveIcon,
                        key: ValueKey(isActive),
                        size: 23,
                        color: isActive ? activeColor : inactiveColor,
                      ),
              ),
              if (item.hasBadge && item.badgeColors != null)
                Positioned(
                  right: item.unreadCount > 0 ? -10 : -4,
                  top: item.unreadCount > 0 ? -8 : -3,
                  child: item.unreadCount > 0
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            gradient: LinearGradient(
                              colors: item.badgeColors!,
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: item.badgeColors![0].withOpacity(0.5),
                                blurRadius: 8,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          constraints: const BoxConstraints(minWidth: 16),
                          child: Text(
                            item.unreadCount > 99 ? '99+' : '${item.unreadCount}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        )
                      : Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: item.badgeColors!,
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: item.badgeColors![0].withOpacity(0.7),
                                blurRadius: 5,
                                spreadRadius: 0.5,
                              ),
                            ],
                          ),
                        ),
                ),
            ],
          ),
          // Label — sadece aktif tabda, AnimatedSize ile kayar
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
            child: isActive
                ? Padding(
                    padding: const EdgeInsets.only(left: 7),
                    child: Text(
                      item.label,
                      maxLines: 1,
                      style: TextStyle(
                        color: activeColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.1,
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _FeatureOnboardingStep {
  final String title;
  final String body;
  final IconData icon;
  final int targetTab;

  const _FeatureOnboardingStep({
    required this.title,
    required this.body,
    required this.icon,
    required this.targetTab,
  });
}

class _FeatureOnboardingDialog extends StatefulWidget {
  const _FeatureOnboardingDialog();

  @override
  State<_FeatureOnboardingDialog> createState() =>
      _FeatureOnboardingDialogState();
}

class _FeatureOnboardingDialogState extends State<_FeatureOnboardingDialog> {
  final _controller = PageController();
  int _page = 0;

  final _steps = const [
    _FeatureOnboardingStep(
      title: 'Ana Sayfa · Forum',
      body:
          'Topluluğun aktif tartışmalarını burada görürsün. Takibe al, yorum yap ve gündemi yakala.',
      icon: CupertinoIcons.house_fill,
      targetTab: 0,
    ),
    _FeatureOnboardingStep(
      title: 'Haberler',
      body:
          'EV dünyasındaki yeni gelişmeleri kısa ve net şekilde takip et. Önemli duyurular burada.',
      icon: CupertinoIcons.news_solid,
      targetTab: 1,
    ),
    _FeatureOnboardingStep(
      title: 'Tartışma Başlat',
      body:
          'Sorunu, deneyimini veya fikrini başlık açarak paylaş. Her kullanıcı günlük sınırlı sayıda tartışma başlatır.',
      icon: Icons.add_rounded,
      targetTab: 2,
    ),
    _FeatureOnboardingStep(
      title: 'Topluluklar',
      body:
          'Marka ve modele göre topluluklara katıl. Kendi aracına uygun içerik ve sohbetleri bul.',
      icon: CupertinoIcons.chat_bubble_2_fill,
      targetTab: 3,
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_page == _steps.length - 1) {
      Navigator.of(context).pop(0);
      return;
    }
    _controller.nextPage(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final step = _steps[_page];
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: Container(
        decoration: BoxDecoration(
          color: FluxColors.surface.withOpacity(0.96),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'FLUX Hızlı Tur',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: FluxColors.textPrimary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(0),
                  child: const Text('Geç'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 220,
              child: PageView.builder(
                controller: _controller,
                itemCount: _steps.length,
                onPageChanged: (idx) => setState(() => _page = idx),
                itemBuilder: (_, idx) {
                  final s = _steps[idx];
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: FluxColors.chatAccent.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Icon(s.icon,
                            color: FluxColors.chatAccent, size: 34),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        s.title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: FluxColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        s.body,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.35,
                          color: FluxColors.textSecondary,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(_steps.length, (i) {
                final active = i == _page;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: active ? 18 : 8,
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: active
                        ? FluxColors.chatAccent
                        : FluxColors.textSecondary.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                );
              }),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(step.targetTab),
                    child: const Text('Bölümü Aç'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _next,
                    child: Text(_page == _steps.length - 1 ? 'Başla' : 'İleri'),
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
