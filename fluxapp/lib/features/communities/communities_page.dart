import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../supabase_client.dart';
import '../../theme.dart';
import '../../services/community_unread_service.dart';
import '../../services/support_unread_service.dart';
import '../../services/haptic_service.dart';
import 'brand_models_page.dart';
import 'community_chat_page.dart';
import 'floating_brands_view.dart';

/// Topluluk marka sıralaması (yukarıdan aşağıya).
const List<String> _turkeyBrandOrder = [
  'Togg',
  'Tesla',
  'BYD',
  'Citroen',
  'KIA',
  'MINI',
  'Hyundai',
  'BMW',
  'Mercedes-Benz',
  'Volvo',
  'Peugeot',
  'Opel',
  'Volkswagen',
  'Renault',
];

String _normalizeBrandForSort(String s) {
  return s
      .trim()
      .toLowerCase()
      .replaceAll('ë', 'e')
      .replaceAll('ö', 'o')
      .replaceAll('ü', 'u')
      .replaceAll('ï', 'i')
      .replaceAll('ñ', 'n');
}

/// Topluluk tab: Brand -> Model -> Chat.
/// Main view: fetches [brands] from Supabase and displays a list with logo and name.
/// Tap a brand -> BrandModelsPage (models for that brand).
/// Tap a model -> getOrCreateCommunity -> CommunityChatPage.
class CommunitiesPage extends StatefulWidget {
  const CommunitiesPage({super.key});

  @override
  State<CommunitiesPage> createState() => _CommunitiesPageState();
}

class _CommunitiesPageState extends State<CommunitiesPage> {
  late Future<List<Map<String, dynamic>>> _brandsFuture;
  int _cacheBustKey = 0;
  bool _isRefreshing = false;
  Map<String, bool> _brandUnreadMap = {};
  Map<String, bool> _brandReplyMap = {};
  Map<String, bool> _brandSupportMap = {}; // destek talebi okunmamış
  Map<String, bool> _favoriteUnreadMap = {};
  Map<String, int> _globalUnreadMap = {};
  Map<String, dynamic>? _firstUnreadSupportCommunity;
  String? _pinnedBrand;
  static const _pinnedBrandKey = 'flux_pinned_brand';

  @override
  void initState() {
    super.initState();
    _loadPinnedBrand();
    _brandsFuture = _fetchBrands();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Force refresh: badge update anında görünsün
      await CommunityUnreadService.instance.refreshHasAnyUnread(force: true);
      _loadUnreadIndicators();

      CommunityUnreadService.instance.updateTrigger
          .addListener(_onUnreadTrigger);
      SupportUnreadService.instance.updateTrigger.addListener(_onUnreadTrigger);
    });
  }

  void _onUnreadTrigger() {
    if (mounted && !_isRefreshing) {
      _loadUnreadIndicators(silent: true);
    }
  }

  @override
  void dispose() {
    CommunityUnreadService.instance.updateTrigger
        .removeListener(_onUnreadTrigger);
    SupportUnreadService.instance.updateTrigger
        .removeListener(_onUnreadTrigger);
    super.dispose();
  }

  Future<void> _loadPinnedBrand() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _pinnedBrand = prefs.getString(_pinnedBrandKey);
    });
  }

  Future<void> _setPinnedBrand(String brandName) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pinnedBrandKey, brandName);
    setState(() {
      _pinnedBrand = brandName;
      _brandsFuture = _fetchBrands();
    });
  }

  Future<void> _removePinnedBrand() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pinnedBrandKey);
    setState(() {
      _pinnedBrand = null;
      _brandsFuture = _fetchBrands();
    });
  }

  Future<List<Map<String, dynamic>>> _fetchBrands() async {
    final res = await supabase.from('brands').select('id, name, logo_url');
    final list = (res as List<dynamic>).cast<Map<String, dynamic>>();
    return _sortBrandsByTurkeySales(list);
  }

  List<Map<String, dynamic>> _sortBrandsByTurkeySales(
      List<Map<String, dynamic>> brands) {
    final orderNormalized =
        _turkeyBrandOrder.map(_normalizeBrandForSort).toList();
    final sorted = List<Map<String, dynamic>>.from(brands);
    sorted.sort((a, b) {
      final nameA = (a['name'] as String? ?? '').trim();
      final nameB = (b['name'] as String? ?? '').trim();

      if (_pinnedBrand != null) {
        if (nameA == _pinnedBrand && nameB != _pinnedBrand) return -1;
        if (nameB == _pinnedBrand && nameA != _pinnedBrand) return 1;
      }

      final idxA = orderNormalized.indexOf(_normalizeBrandForSort(nameA));
      final idxB = orderNormalized.indexOf(_normalizeBrandForSort(nameB));
      final sortA = idxA >= 0 ? idxA : orderNormalized.length;
      final sortB = idxB >= 0 ? idxB : orderNormalized.length;
      if (sortA != sortB) return sortA.compareTo(sortB);
      return nameA.compareTo(nameB);
    });
    return sorted;
  }

  Future<void> _refresh() async {
    HapticService.instance.lightImpact(); // Refresh başladı
    setState(() {
      _brandsFuture = _fetchBrands();
      _cacheBustKey = DateTime.now().millisecondsSinceEpoch;
    });
    await _brandsFuture;
    HapticService.instance.selectionClick(); // Refresh bitti
    await _loadUnreadIndicators();
  }

  Future<void> _loadUnreadIndicators({bool silent = false}) async {
    try {
      final brands = await _brandsFuture;
      if (brands.isEmpty || !mounted) {
        if (mounted) {
          setState(() {
            _brandUnreadMap = {};
            _brandReplyMap = {};
            _favoriteUnreadMap = {};
            _globalUnreadMap = {};
            _brandSupportMap = {};
            _firstUnreadSupportCommunity = null;
          });
        }
        return;
      }

      final brandNames = brands
          .map((b) => b['name']?.toString().trim())
          .whereType<String>()
          .where((name) => name.isNotEmpty)
          .toList();
      if (brandNames.isEmpty) {
        if (mounted) {
          setState(() {
            _brandUnreadMap = {};
            _brandReplyMap = {};
            _favoriteUnreadMap = {};
            _globalUnreadMap = {};
            _brandSupportMap = {};
            _firstUnreadSupportCommunity = null;
          });
        }
        return;
      }

      final queryBrandNames = [...brandNames, 'Genel'];
      final communitiesRes = await supabase
          .from('communities')
          .select('id, brand, model, name, image_url, brand_logo_url, banner_url, topic')
          .inFilter('brand', queryBrandNames);
      final communities =
          List<Map<String, dynamic>>.from(communitiesRes as List);
      final communityIds = communities
          .map((e) => e['id']?.toString().trim())
          .whereType<String>()
          .where((id) => id.isNotEmpty)
          .toList();

      final unreadCountMap =
          await CommunityUnreadService.instance.getUnreadCountMapForCommunityIds(
        communityIds,
      );
      final replyMap = await CommunityUnreadService.instance
          .getUnreadReplyMapForCommunityIds(
        communityIds,
      );
      final supportMap = await SupportUnreadService.instance
          .getUnreadSupportMapForCommunityIds(communityIds);

      final byBrand = <String, bool>{for (final n in brandNames) n: false};
      final byBrandReply = <String, bool>{for (final n in brandNames) n: false};
      final byFavStr = <String, bool>{};
      final byGlobal = <String, int>{};
      final byBrandSupport = <String, bool>{
        for (final n in brandNames) n: false
      };
      Map<String, dynamic>? firstSupportComm;
      
      for (final c in communities) {
        final id = c['id']?.toString().trim();
        final brand = c['brand']?.toString().trim();
        final model = c['model']?.toString().trim();
        if (id == null || id.isEmpty || brand == null || brand.isEmpty)
          continue;
        if ((unreadCountMap[id] ?? 0) > 0) {
          byBrand[brand] = true;
          if (model != null && model.isNotEmpty) {
            byFavStr['${brand}_$model'] = true;
          }
          if (brand == 'Genel' && model != null) {
            byGlobal[model] = unreadCountMap[id] ?? 0;
          }
        }
        if (replyMap[id] == true) byBrandReply[brand] = true;
        if (supportMap[id] == true) {
          byBrandSupport[brand] = true;
          firstSupportComm ??= c; // ilk karşılaşılan community'yi tutarız
        }
      }
      if (mounted) {
        setState(() {
          _brandUnreadMap = byBrand;
          _brandReplyMap = byBrandReply;
          _brandSupportMap = byBrandSupport;
          _favoriteUnreadMap = byFavStr;
          _globalUnreadMap = byGlobal;
          _firstUnreadSupportCommunity = firstSupportComm;
        });
      }
      await CommunityUnreadService.instance.refreshHasAnyUnread(force: true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _brandUnreadMap = {};
          _brandReplyMap = {};
          _favoriteUnreadMap = {};
          _globalUnreadMap = {};
          _brandSupportMap = {};
          _firstUnreadSupportCommunity = null;
        });
      }
    }
  }

  Future<void> _openBrand(Map<String, dynamic> brand) async {
    HapticService.instance.selectionClick(); // Marka seçimi
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BrandModelsPage(brand: brand),
      ),
    );
    if (!mounted) return;
    await _loadUnreadIndicators();
  }

  void _showPinActionSheet(String brandName, bool isPinned) {
    showModalBottomSheet(
      context: context,
      backgroundColor: FluxColors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: FluxColors.textSecondary.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Icon(
                  isPinned ? Icons.push_pin_outlined : Icons.push_pin,
                  color: FluxColors.primaryAction,
                ),
                title: Text(
                  isPinned ? 'Sabitlemeyi kaldır' : 'Yukarı sabitle',
                  style: const TextStyle(color: FluxColors.textPrimary),
                ),
                onTap: () {
                  Navigator.of(context).pop();
                  if (isPinned) {
                    _removePinnedBrand();
                  } else {
                    _setPinnedBrand(brandName);
                  }
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top + kToolbarHeight;
    return Scaffold(
      backgroundColor: FluxColors.chatBackground,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: const Text('Topluluk'),
      ),
      body: _buildPremiumCommunitiesBackground(
        Stack(
          children: [
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _brandsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  if (_isRefreshing) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: EdgeInsets.only(
                      top: MediaQuery.of(context).padding.top + 24,
                    ),
                    child: const Center(
                      child: CircularProgressIndicator(
                        color: FluxColors.primaryAction,
                        strokeWidth: 2,
                      ),
                    ),
                  );
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Markalar yüklenirken hata oluştu.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: FluxColors.textSecondary,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextButton(
                            onPressed: () {
                              setState(() {
                                _brandsFuture = _fetchBrands();
                              });
                            },
                            child: const Text('Tekrar dene'),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                final brands = snapshot.data ?? [];
                if (brands.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Henüz marka eklenmemiş.',
                        style: TextStyle(
                          color: FluxColors.textSecondary,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  );
                }
                // ── Floating bubbles ──────────────────────────────────────
                return Stack(
                  children: [
                    FloatingBrandsView(
                      brands: brands,
                      brandUnreadMap: _brandUnreadMap,
                      brandReplyMap: _brandReplyMap,
                      brandSupportMap: _brandSupportMap,
                      favoriteUnreadMap: _favoriteUnreadMap,
                      globalUnreadMap: _globalUnreadMap,
                      topPadding: topPadding + (_firstUnreadSupportCommunity != null ? 72 : 0),
                    ),
                    if (_firstUnreadSupportCommunity != null)
                      Positioned(
                        top: topPadding + 6,
                        left: 16,
                        right: 16,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              HapticService.instance.selectionClick();
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => CommunityChatPage(
                                    community: _firstUnreadSupportCommunity!,
                                    initialTab: 2, // Destek tabı açılır
                                  ),
                                ),
                              ).then((_) => _loadUnreadIndicators());
                            },
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFF8C00).withOpacity(0.12),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: const Color(0xFFFF8C00).withOpacity(0.4),
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFFF8C00).withOpacity(0.15),
                                    blurRadius: 8,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFF6B00).withOpacity(0.2),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.mark_email_unread_rounded,
                                      color: Color(0xFFFF8C00),
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  const Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Taleplerim',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 14,
                                          ),
                                        ),
                                        SizedBox(height: 2),
                                        Text(
                                          'Okunmamış destek mesajınız var.',
                                          style: TextStyle(
                                            color: Colors.white70,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(
                                    Icons.arrow_forward_ios_rounded,
                                    color: Color(0xFFFF8C00),
                                    size: 16,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            if (_isRefreshing)
              Positioned(
                top: MediaQuery.of(context).padding.top + 12,
                left: 0,
                right: 0,
                child: const Center(
                  child: CircularProgressIndicator(
                    color: FluxColors.primaryAction,
                    strokeWidth: 2,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPremiumCommunitiesBackground(Widget child) {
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
}

/// Marka satırı: Profil araç eklerkenki ile aynı tasarım (Container + 48x48 logo + chevron).
class _BrandTile extends StatelessWidget {
  final Map<String, dynamic> brand;
  final int cacheBustKey;
  final bool hasUnread;
  final bool hasReply;
  final bool hasUnreadSupport; // turuncu: okunmamış destek talebi yorumu
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool isPinned;

  const _BrandTile({
    required this.brand,
    this.cacheBustKey = 0,
    this.hasUnread = false,
    this.hasReply = false,
    this.hasUnreadSupport = false,
    required this.onTap,
    this.onLongPress,
    this.isPinned = false,
  });

  @override
  Widget build(BuildContext context) {
    final name = brand['name']?.toString() ?? '';
    final logoUrl = brand['logo_url']?.toString();
    final hasImage = logoUrl != null && logoUrl.trim().isNotEmpty;
    final upperName = name.toUpperCase();
    final isKia = upperName.contains('KIA');
    final isHyundai = upperName.contains('HYUNDAI');
    final logoScale = (isKia || isHyundai) ? 1.14 : 1.0;
    final ringColor = _ringColorForBrand(name);

    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              const Color(0xFF1E2838).withOpacity(0.8),
              const Color(0xFF131A26).withOpacity(0.9),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: Colors.white.withOpacity(0.08),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.3),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.circular(20),
          highlightColor: ringColor.withOpacity(0.1),
          splashColor: ringColor.withOpacity(0.2),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _PremiumLogoRing(
                      accentColor: ringColor,
                      size: 52,
                      child: Center(
                        child: Icon(
                          Icons.directions_car_rounded,
                          color: ringColor,
                          size: 24,
                        ),
                      ),
                    ),
                    if (isPinned)
                      Positioned(
                        top: -4,
                        right: -4,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: FluxColors.surfaceElevated,
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: FluxColors.primaryAction, width: 1.5),
                          ),
                          child: const Icon(Icons.push_pin,
                              size: 12, color: FluxColors.primaryAction),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(
                    name,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
                if (hasUnread || hasUnreadSupport) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      if (hasUnread) _PremiumUnreadBadge(hasReply: hasReply),
                      if (hasUnreadSupport) _SupportUnreadBadge(),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _iconBox() {
    return const SizedBox(
      width: 48,
      height: 48,
      child: Center(
        child: Icon(
          Icons.directions_car_rounded,
          color: Colors.white54,
          size: 24,
        ),
      ),
    );
  }

  Color _ringColorForBrand(String brandName) {
    final upper = brandName.toUpperCase();
    if (upper.contains('TESLA')) return const Color(0xFFFF3B30); // Neon Red
    if (upper.contains('TOGG')) return const Color(0xFF00E5FF); // Neon Cyan
    if (upper.contains('BYD')) return const Color(0xFFFF9500); // Neon Orange
    if (upper.contains('CITROEN')) return const Color(0xFFE0E0E0);
    if (upper.contains('KIA')) return const Color(0xFF8AA3B8);
    if (upper.contains('HYUNDAI')) return const Color(0xFFA8B9C8);
    if (upper.contains('MINI')) return const Color(0xFFC0C7D1);
    if (upper.contains('MERCEDES')) return const Color(0xFFFFFFFF);
    return FluxColors.primaryAction;
  }
}

class _PremiumLogoRing extends StatelessWidget {
  final Widget child;
  final Color accentColor;
  final double size;

  const _PremiumLogoRing(
      {required this.child, required this.accentColor, this.size = 52});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withOpacity(0.6),
            accentColor.withOpacity(0.8),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: accentColor.withOpacity(0.35),
            blurRadius: 12,
            spreadRadius: 2,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: Colors.black.withOpacity(0.4),
            blurRadius: 6,
            spreadRadius: -2,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Color(0xFF10141D),
        ),
        child: ClipOval(child: child),
      ),
    );
  }
}

class _PremiumUnreadBadge extends StatelessWidget {
  final bool hasReply;
  const _PremiumUnreadBadge({this.hasReply = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            FluxColors.chatAccent.withOpacity(0.22),
            FluxColors.primaryAction.withOpacity(0.14),
          ],
        ),
        border: Border.all(color: FluxColors.chatAccent.withOpacity(0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasReply)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Icon(
                Icons.alternate_email_rounded,
                color: FluxColors.chatAccent,
                size: 14,
              ),
            ),
          Text(
            hasReply ? 'Bahsetme' : 'Yeni mesaj',
            style: const TextStyle(
              color: FluxColors.textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// Turuncu okunmamış destek talebi badge'i — chat badge'inden ayrı görünür.
class _SupportUnreadBadge extends StatelessWidget {
  const _SupportUnreadBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFFFF8C00).withOpacity(0.22),
            const Color(0xFFFF6B00).withOpacity(0.14),
          ],
        ),
        border: Border.all(color: const Color(0xFFFF8C00).withOpacity(0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFFFF8C00),
            ),
          ),
          const SizedBox(width: 4),
          const Text(
            'Destek',
            style: TextStyle(
              color: Color(0xFFFF8C00),
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestBrandTile extends StatelessWidget {
  const _RequestBrandTile();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: Colors.white.withOpacity(0.08),
            width: 1.5,
          ),
        ),
        child: InkWell(
          onTap: () async {
            HapticService.instance.selectionClick();
            final controller = TextEditingController();
            final result = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                backgroundColor: const Color(0xFF1A2235),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                title: const Text(
                  'Marka Talebi',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Hangi marka ve modeli görmek istiyorsunuz?',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: controller,
                      autofocus: true,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: '',
                        filled: true,
                        fillColor: Colors.white.withOpacity(0.06),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      ),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('İptal', style: TextStyle(color: Colors.white54)),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text('Gönder', style: TextStyle(color: FluxColors.primaryAction, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            );
            if (result == true && controller.text.trim().isNotEmpty) {
              try {
                final userId = supabase.auth.currentUser?.id;
                if (userId != null) {
                  await supabase.from('community_requests').insert({
                    'user_id': userId,
                    'request_type': 'brand',
                    'brand_name': controller.text.trim(),
                  });
                }
              } catch (_) {}
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('"${controller.text.trim()}" talebiniz alındı. Teşekkürler!'),
                    duration: const Duration(seconds: 3),
                  ),
                );
              }
            }
          },
          borderRadius: BorderRadius.circular(20),
          highlightColor: FluxColors.primaryAction.withOpacity(0.1),
          splashColor: FluxColors.primaryAction.withOpacity(0.2),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _PremiumLogoRing(
                  accentColor: Colors.grey,
                  size: 52,
                  child: Container(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.question_mark_rounded,
                      color: Colors.white70,
                      size: 28,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 2),
                  child: Text(
                    'Marka İste',
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Colors.white70,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
