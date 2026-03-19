import 'dart:math';
import 'dart:async';
import 'dart:ui';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../supabase_client.dart';
import '../../theme.dart';
import '../../services/haptic_service.dart';
import '../../services/community_unread_service.dart';
import '../../services/community_membership_service.dart';
import 'brand_models_page.dart';
import 'community_chat_page.dart';

// ─── Brand neon colour ────────────────────────────────────────────────────────
Color brandNeonColor(String name) {
  // Tab bar ile uyumlu tek bir premium mavi (FluxColors.chatAccent / neonGreen ile aynı)
  return const Color(0xFF4A90E2);
}

// ─── Floating positions now handled by Wrap ─────────────────────────

// ─── FloatingBrandsView ───────────────────────────────────────────────────────

class FloatingBrandsView extends StatefulWidget {
  final List<Map<String, dynamic>> brands;
  final Map<String, bool> brandUnreadMap;
  final Map<String, bool> brandReplyMap;
  final Map<String, int> brandSupportMap;
  final Map<String, bool> favoriteUnreadMap;
  final Map<String, bool> favoriteReplyMap;
  final Map<String, int> favoriteSupportUnreadMap;
  final Map<String, int> globalUnreadMap;
  final Map<String, bool> globalReplyMap;
  final double topPadding;
  final int? genelMemberCount;
  final int? genelOnlineCount;
  final int? populerMemberCount;
  final int? populerOnlineCount;
  final Map<String, int> favoriteMemberCountMap;

  const FloatingBrandsView({
    super.key,
    required this.brands,
    required this.brandUnreadMap,
    required this.brandReplyMap,
    required this.brandSupportMap,
    required this.favoriteUnreadMap,
    required this.favoriteReplyMap,
    required this.favoriteSupportUnreadMap,
    required this.globalUnreadMap,
    required this.globalReplyMap,
    required this.topPadding,
    this.genelMemberCount,
    this.genelOnlineCount,
    this.populerMemberCount,
    this.populerOnlineCount,
    this.favoriteMemberCountMap = const {},
  });

  @override
  State<FloatingBrandsView> createState() => _FloatingBrandsViewState();
}

class _FloatingBrandsViewState extends State<FloatingBrandsView>
    with SingleTickerProviderStateMixin {
  // Which brand is currently selected (null = brand overview)
  Map<String, dynamic>? _selectedBrand;
  // Model list for selected brand
  List<Map<String, dynamic>>? _models;
  bool _modelsLoading = false;

  // Favorites
  List<Map<String, dynamic>> _favorites = [];

  // Brand selector collapsed / expanded state
  bool _brandsExpanded = false;

  String _favKey(String brand, String model) {
    final b = brand.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    final m = model.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    return '${b}_$m';
  }

  // Animation for the model overlay entrance
  late AnimationController _overlayController;
  late Animation<double> _overlayFade;
  late Animation<Offset> _overlaySlide;

  @override
  void initState() {
    super.initState();
    _loadFavorites();
    _overlayController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _overlayFade = CurvedAnimation(
      parent: _overlayController,
      curve: Curves.easeOut,
    );
    _overlaySlide = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _overlayController,
      curve: Curves.easeOutCubic,
    ));
  }

  Future<void> _loadFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    final favListStr = prefs.getStringList('fav_models') ?? [];
    if (mounted) {
      setState(() {
        _favorites = favListStr
            .map((e) => jsonDecode(e) as Map<String, dynamic>)
            .toList();
      });
    }
  }

  Future<void> _toggleFavorite(Map<String, dynamic> model, Map<String, dynamic> brand) async {
    HapticService.instance.selectionClick();
    final prefs = await SharedPreferences.getInstance();
    final modelId = model['id'].toString();
    final index = _favorites.indexWhere((m) => m['model']['id'].toString() == modelId);
    
    if (index >= 0) {
      _favorites.removeAt(index);
    } else {
      _favorites.add({
        'model': model,
        'brand': brand,
      });
    }
    await prefs.setStringList('fav_models', _favorites.map((e) => jsonEncode(e)).toList());
    if (mounted) setState(() {});
  }

  bool _isFavorite(Map<String, dynamic> model) {
    if (model['id'] == null) return false;
    final modelId = model['id'].toString();
    return _favorites.any((m) => m['model']['id']?.toString() == modelId);
  }

  Future<void> _openGlobalChat(String title) async {
    HapticService.instance.selectionClick();
    final community = await getOrCreateCommunity(
      brandName: 'Genel',
      modelName: title,
      imageUrl: null,
    );
    if (!mounted || community == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => CommunityChatPage(community: community)),
    );
  }

  Future<void> _openFavoriteModel(Map<String, dynamic> fav) async {
    HapticService.instance.selectionClick();
    final model = fav['model'] as Map<String, dynamic>? ?? {};
    final brand = fav['brand'] as Map<String, dynamic>? ?? {};
    final brandName = brand['name']?.toString() ?? '';
    final modelName = model['name']?.toString() ?? '';
    final imageUrl = model['image_url']?.toString();
    
    if (modelName.isEmpty) return;

    final community = await getOrCreateCommunity(
      brandName: brandName,
      modelName: modelName,
      imageUrl: imageUrl,
    );
    if (!mounted || community == null) return;
    final enriched = Map<String, dynamic>.from(community)
        ..['brand_logo_url'] = brand['logo_url']?.toString();
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => CommunityChatPage(community: enriched)),
    );
  }

  Future<void> _ensureFavorite(
    Map<String, dynamic> model,
    Map<String, dynamic> brand,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final modelId = model['id']?.toString();
    if (modelId == null) return;

    final index = _favorites.indexWhere(
      (m) => m['model']['id']?.toString() == modelId,
    );
    if (index == -1) {
      _favorites.add({
        'model': model,
        'brand': brand,
      });
      await prefs.setStringList(
        'fav_models',
        _favorites.map((e) => jsonEncode(e)).toList(),
      );
      if (mounted) {
        setState(() {});
      }
    }
  }

  @override
  void dispose() {
    _overlayController.dispose();
    super.dispose();
  }

  Future<void> _onBrandTapped(Map<String, dynamic> brand) async {
    HapticService.instance.selectionClick();
    setState(() {
      _selectedBrand = brand;
      _models = null;
      _modelsLoading = true;
    });
    _overlayController.forward(from: 0);

    try {
      final brandId = brand['id']?.toString();
      if (brandId == null || brandId.isEmpty) {
        setState(() => _modelsLoading = false);
        return;
      }
      final res = await supabase
          .from('models')
          .select()
          .eq('brand_id', brandId);
      final models = (res as List<dynamic>)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (mounted) {
        setState(() {
          _models = models;
          _modelsLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _modelsLoading = false);
    }
  }

  void _clearSelection() {
    _overlayController.reverse().then((_) {
      if (mounted) {
        setState(() {
          _selectedBrand = null;
          _models = null;
        });
      }
    });
    HapticService.instance.selectionClick();
  }

  Future<void> _openModel(Map<String, dynamic> model) async {
    HapticService.instance.selectionClick();
    final brand = _selectedBrand ?? <String, dynamic>{};
    final brandName = brand['name']?.toString() ?? '';
    final modelName = model['name']?.toString() ?? '';
    final imageUrl = model['image_url']?.toString();
    if (modelName.isEmpty || !mounted) return;

    final community = await getOrCreateCommunity(
      brandName: brandName,
      modelName: modelName,
      imageUrl: imageUrl,
    );
    if (!mounted || community == null) return;

    final enriched = Map<String, dynamic>.from(community)
      ..['brand_logo_url'] = brand['logo_url']?.toString();

    // Otomatik favori: yıldız sarı olsun ve Favoriler listesine düşsün.
    await _ensureFavorite(model, brand);

    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => CommunityChatPage(community: enriched)),
    );
    if (!mounted) return;
    final communityId = community['id']?.toString().trim();
    if (communityId != null && communityId.isNotEmpty) {
      await CommunityUnreadService.instance.markCommunityRead(
        communityId: communityId,
        seenMessageAt: DateTime.now().toUtc(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // ── Scrollable Content ─────────────────────────────────────────────────
        SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Brands selector (collapsed / expanded)
              Padding(
                padding:
                    EdgeInsets.fromLTRB(20, widget.topPadding + 24, 20, 0),
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  child: _brandsExpanded
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 12.0,
                              runSpacing: 16.0,
                              children: [
                                for (final brand in widget.brands)
                                  Builder(
                                    builder: (context) {
                                      final name =
                                          brand['name']?.toString() ?? '';
                                      return _FloatingBubble(
                                        brand: brand,
                                        isSelected: _selectedBrand != null &&
                                            _selectedBrand!['id'] ==
                                                brand['id'],
                                        anySelected: _selectedBrand != null,
                                        hasUnread:
                                            widget.brandUnreadMap[name] ==
                                                true,
                                        hasReply:
                                            widget.brandReplyMap[name] ==
                                                true,
                                        hasSupportUnread:
                                            widget.brandSupportMap[name] ??
                                                0,
                                        onTap: () => _onBrandTapped(brand),
                                      );
                                    },
                                  ),
                                // ── "Request brand" bubble ───────────────────────────
                                _RequestBubble(
                                  anySelected: _selectedBrand != null,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _brandsExpanded = false;
                                  });
                                },
                                icon: const Icon(
                                  Icons.expand_less_rounded,
                                  size: 18,
                                  color: Colors.white70,
                                ),
                                label: const Text(
                                  'Kapat',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        )
                      : _CollapsedBrandRow(
                          brands: widget.brands,
                          selectedBrand: _selectedBrand,
                          brandUnreadMap: widget.brandUnreadMap,
                          brandReplyMap: widget.brandReplyMap,
                          brandSupportMap: widget.brandSupportMap,
                          onBrandTap: _onBrandTapped,
                          onExpand: () {
                            setState(() {
                              _brandsExpanded = true;
                            });
                          },
                        ),
                ),
              ),

              const SizedBox(height: 36),
              
              // ── Extra Chat Options ───────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    _GlobalActionRow(
                      icon: '⚡',
                      title: 'Genel Sohbet',
                      onTap: () => _openGlobalChat('Genel Sohbet'),
                      unreadCount: widget.globalUnreadMap['Genel Sohbet'] ?? 0,
                      hasReply: widget.globalReplyMap['Genel Sohbet'] == true,
                  memberCount: widget.genelMemberCount,
                  onlineCount: widget.genelOnlineCount,
                    ),
                    const SizedBox(height: 12),
                    _GlobalActionRow(
                      icon: '🔥',
                      title: 'Popüler Tartışma',
                      onTap: () => _openGlobalChat('Popüler Tartışma'),
                      unreadCount: widget.globalUnreadMap['Popüler Tartışma'] ?? 0,
                      hasReply: widget.globalReplyMap['Popüler Tartışma'] == true,
                  memberCount: widget.populerMemberCount,
                  onlineCount: widget.populerOnlineCount,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),
              
              // ── Favorilerim ───────────────
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    Expanded(child: Divider(color: Colors.white10)),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        'Favorilerim',
                        style: TextStyle(
                          color: Colors.white54,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    Expanded(child: Divider(color: Colors.white10)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (_favorites.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 36),
                  child: Text(
                    'İlgilendiğin sohbete en hızlı şekilde ulaşmak için sohbeti yıldızla.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.4),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w400,
                      height: 1.4,
                    ),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    children: _favorites.map((fav) {
                      final title =
                          (fav['brand']?['name']?.toString() ?? '') +
                              ' ' +
                              (fav['model']?['name']?.toString() ?? '');
                      final brandName =
                          fav['brand']?['name']?.toString() ?? '';
                      final modelName =
                          fav['model']?['name']?.toString() ?? '';
                      final favKey = _favKey(brandName, modelName);
                      final hasFavUnread =
                          widget.favoriteUnreadMap[favKey] == true;
                      final memberCount =
                          widget.favoriteMemberCountMap[favKey];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _GlobalActionRow(
                          icon: '🚘',
                          title: title.trim(),
                          onTap: () => _openFavoriteModel(fav),
                          isFavoriteStyle: true,
                          hasUnread: hasFavUnread,
                          hasReply:
                              widget.favoriteReplyMap[favKey] == true,
                          hasSupportUnread:
                              widget.favoriteSupportUnreadMap[favKey] ?? 0,
                          memberCount: memberCount,
                        ),
                      );
                    }).toList(),
                  ),
                ),

              const SizedBox(height: 28),

              // Alt: topluluk iletişim çağrısı (arkadaki ana sayfada)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Topluluğunuzun Flux\'ta yer alması için bizimle iletişime geçin!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.82),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 10),
                    GestureDetector(
                      onTap: () async {
                        final uri = Uri(
                          scheme: 'mailto',
                          path: 'fluxplatforms@gmail.com',
                          query:
                              'subject=Flux Topluluk Talebi&body=Merhaba Flux ekibi,%0D%0A%0D%0ATopluluğumuzu Flux\'ta görmek istiyoruz.',
                        );
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(uri);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: Colors.white.withOpacity(0.04),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.18),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.mail_outline_rounded,
                              size: 18,
                              color: Colors.white.withOpacity(0.78),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Bize yazın',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.78),
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 40),
            ],
          ),
        ),

        // ── Model selection overlay ───────────────────────────────────────────
        if (_selectedBrand != null) ...[
          // Tap-to-dismiss backdrop
          GestureDetector(
            onTap: _clearSelection,
            child: AnimatedBuilder(
              animation: _overlayFade,
              builder: (_, __) => BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: 4 * _overlayFade.value,
                  sigmaY: 4 * _overlayFade.value,
                ),
                child: Container(color: Colors.black.withOpacity(0.35 * _overlayFade.value)),
              ),
            ),
          ),

          // Actual overlay panel
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SlideTransition(
              position: _overlaySlide,
              child: FadeTransition(
                opacity: _overlayFade,
                child: _ModelSelectionPanel(
                  brand: _selectedBrand!,
                  models: _models,
                  loading: _modelsLoading,
                  isFavorite: _isFavorite,
                  onToggleFavorite: (m) => _toggleFavorite(m, _selectedBrand!),
                  onClose: _clearSelection,
                  onModelTap: _openModel,
                  favoriteUnreadMap: widget.favoriteUnreadMap,
                  favoriteReplyMap: widget.favoriteReplyMap,
                  favoriteSupportUnreadMap: widget.favoriteSupportUnreadMap,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Collapsed brand row shown at the top of communities:
/// - shows first 3 brands as compact pills
/// - shows "+X daha" button to expand.
class _CollapsedBrandRow extends StatelessWidget {
  final List<Map<String, dynamic>> brands;
  final Map<String, dynamic>? selectedBrand;
  final Map<String, bool> brandUnreadMap;
  final Map<String, bool> brandReplyMap;
  final Map<String, int> brandSupportMap;
  final void Function(Map<String, dynamic> brand) onBrandTap;
  final VoidCallback onExpand;

  const _CollapsedBrandRow({
    required this.brands,
    required this.selectedBrand,
    required this.brandUnreadMap,
    required this.brandReplyMap,
    required this.brandSupportMap,
    required this.onBrandTap,
    required this.onExpand,
  });

  @override
  Widget build(BuildContext context) {
    if (brands.isEmpty) return const SizedBox.shrink();
    final visible = brands.take(3).toList();
    final remaining = brands.length - visible.length;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final brand in visible) ...[
            _buildBrandChip(brand),
            const SizedBox(width: 8),
          ],
          if (remaining > 0)
            TextButton(
              onPressed: onExpand,
              style: TextButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                '+$remaining daha',
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBrandChip(Map<String, dynamic> brand) {
    final name = brand['name']?.toString() ?? '';
    final isSelected =
        selectedBrand != null && selectedBrand?['id'] == brand['id'];
    final hasUnread = brandUnreadMap[name] == true;
    final hasReply = brandReplyMap[name] == true;
    final hasSupport = brandSupportMap[name] ?? 0;
    final color = brandNeonColor(name);

    return _BubblePill(
      label: name,
      color: color,
      isSelected: isSelected,
      hasUnread: hasUnread,
      hasReply: hasReply,
      hasSupportUnread: hasSupport,
      onTap: () => onBrandTap(brand),
    );
  }
}

// ─── Single floating bubble ───────────────────────────────────────────────────

class _FloatingBubble extends StatelessWidget {
  final Map<String, dynamic> brand;
  final bool isSelected;
  final bool anySelected;
  final bool hasUnread;
  final bool hasReply;
  final int hasSupportUnread;
  final VoidCallback onTap;

  const _FloatingBubble({
    required this.brand,
    required this.isSelected,
    required this.anySelected,
    this.hasUnread = false,
    this.hasReply = false,
    this.hasSupportUnread = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final name = brand['name']?.toString() ?? '';
    final color = brandNeonColor(name);

    final targetOpacity = (anySelected && !isSelected) ? 0.35 : 1.0;
    final targetScale = isSelected ? 1.08 : 1.0;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 350),
      opacity: targetOpacity,
      child: AnimatedScale(
        scale: targetScale,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutBack,
        child: _BubblePill(
          label: name,
          color: color,
          isSelected: isSelected,
          hasUnread: hasUnread,
          hasReply: hasReply,
          hasSupportUnread: hasSupportUnread,
          onTap: onTap,
        ),
      ),
    );
  }
}

// ─── Pill / badge shape ────────────────────────────────────────────────────────
class _BubblePill extends StatelessWidget {
  final String label;
  final Color color;
  final bool isSelected;
  final bool hasUnread;
  final bool hasReply;
  final int hasSupportUnread;
  final VoidCallback onTap;

  const _BubblePill({
    required this.label,
    required this.color,
    required this.isSelected,
    this.hasUnread = false,
    this.hasReply = false,
    this.hasSupportUnread = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(50),
          color: const Color(0xFF0D1520).withOpacity(0.88),
          border: Border.all(
            color: color.withOpacity(isSelected ? 0.95 : 0.65),
            width: isSelected ? 2.0 : 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(isSelected ? 0.55 : 0.25),
              blurRadius: isSelected ? 18 : 10,
              spreadRadius: isSelected ? 2 : 0,
            ),
            BoxShadow(
              color: Colors.black.withOpacity(0.4),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withOpacity(isSelected ? 1.0 : 0.9),
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            
            // Notification Dots
            if (hasReply) ...[
              const SizedBox(width: 8),
              const Icon(
                Icons.alternate_email_rounded,
                color: Color(0xFF4A90E2),
                size: 14,
              ),
            ],
            if (hasUnread && !hasReply) ...[
              const SizedBox(width: 8),
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Color(0xFF4A90E2),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: Color(0xFF4A90E2), blurRadius: 4),
                  ],
                ),
              ),
            ],
            if (hasSupportUnread > 0) ...[
              const SizedBox(width: 6),
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Color(0xFFFF8C00),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: Color(0xFFFF8C00), blurRadius: 4),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── Request brand bubble ────────────────────────────────────────────────────

class _RequestBubble extends StatelessWidget {
  final bool anySelected;

  const _RequestBubble({
    required this.anySelected,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 350),
      opacity: anySelected ? 0.25 : 0.85,
      child: GestureDetector(
        onTap: () async {
          HapticService.instance.selectionClick();
          final controller = TextEditingController();
          final result = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              backgroundColor: const Color(0xFF1A2235),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: const Text('Marka Talebi',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Hangi markayı görmek istiyorsunuz?',
                      style: TextStyle(color: Colors.white70, fontSize: 13)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    autofocus: true,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: Colors.white.withOpacity(0.06),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('İptal',
                        style: TextStyle(color: Colors.white54))),
                TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Gönder',
                        style: TextStyle(
                            color: FluxColors.primaryAction,
                            fontWeight: FontWeight.w600))),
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
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content:
                    Text('"${controller.text.trim()}" talebiniz alındı. Teşekkürler!'),
                duration: const Duration(seconds: 3),
              ));
            }
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(50),
            color: const Color(0xFF0D1520).withOpacity(0.7),
            border: Border.all(
              color: Colors.white.withOpacity(0.2),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.white.withOpacity(0.06),
                blurRadius: 8,
              ),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_rounded, color: Colors.white54, size: 14),
              SizedBox(width: 6),
              Text(
                'Marka İste',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Global Action Row ────────────────────────────────────────────────────────
class _GlobalActionRow extends StatelessWidget {
  final String icon;
  final String title;
  final VoidCallback onTap;
  final bool isFavoriteStyle;
  final String? infoText;
  final int unreadCount;
  final bool hasUnread; // Mavi: yeni mesaj
  final bool hasReply; // Mention (@)
  final int hasSupportUnread; // Turuncu: destek yanıtı sayısı
  final int? memberCount;
  final int? onlineCount;

  const _GlobalActionRow({
    required this.icon,
    required this.title,
    required this.onTap,
    this.isFavoriteStyle = false,
    this.infoText,
    this.unreadCount = 0,
    this.hasUnread = false,
    this.hasReply = false,
    this.hasSupportUnread = 0,
    this.memberCount,
    this.onlineCount,
  });

  @override
  Widget build(BuildContext context) {
    final mainColor = isFavoriteStyle ? const Color(0xFF00E5FF) : const Color(0xFF25D366);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        highlightColor: mainColor.withOpacity(0.1),
        splashColor: mainColor.withOpacity(0.2),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: const Color(0xFF0D1520).withOpacity(0.88),
            border: Border.all(
              color: mainColor.withOpacity(0.4),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: mainColor.withOpacity(0.1),
                blurRadius: 10,
              )
            ],
          ),
          child: Row(
            children: [
              Text(icon, style: const TextStyle(fontSize: 18)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (unreadCount > 0)
                _UnreadBadge(count: unreadCount, isFavorite: isFavoriteStyle),
              if (unreadCount > 0) const SizedBox(width: 8),
              
              // Mavi Nokta veya @ İkonu
              if (unreadCount <= 0 && (hasUnread || hasReply))
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: hasReply 
                      ? const Icon(Icons.alternate_email_rounded, color: Color(0xFF4A90E2), size: 18)
                      : Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF4A90E2),
                            boxShadow: [
                              BoxShadow(color: const Color(0xFF4A90E2).withOpacity(0.5), blurRadius: 6, spreadRadius: 1),
                            ],
                          ),
                        ),
                ),
              
              // Turuncu Nokta (Destek Yanıtı)
              if (hasSupportUnread > 0)
                _SupportUnreadBadge(count: hasSupportUnread),
              if (memberCount != null || isFavoriteStyle)
                Padding(
                  padding: const EdgeInsets.only(right: 8.0, left: 4.0),
                  child: Text(
                    '👥 ${memberCount ?? 0}',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.65),
                      fontSize: 11,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white30),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Model selection bottom panel ─────────────────────────────────────────────

class _ModelSelectionPanel extends StatelessWidget {
  final Map<String, dynamic> brand;
  final List<Map<String, dynamic>>? models;
  final bool loading;
  final bool Function(Map<String, dynamic>) isFavorite;
  final void Function(Map<String, dynamic>) onToggleFavorite;
  final VoidCallback onClose;
   final Future<void> Function(Map<String, dynamic>) onModelTap;
  final Map<String, bool> favoriteUnreadMap;
  final Map<String, bool> favoriteReplyMap;
  final Map<String, int> favoriteSupportUnreadMap;

  const _ModelSelectionPanel({
    required this.brand,
    required this.models,
    required this.loading,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.onClose,
    required this.onModelTap,
    required this.favoriteUnreadMap,
    required this.favoriteReplyMap,
    required this.favoriteSupportUnreadMap,
  });

  @override
  Widget build(BuildContext context) {
    final brandName = brand['name']?.toString() ?? '';
    final color = brandNeonColor(brandName);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.62,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF0C1422).withOpacity(0.97),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(
          color: color.withOpacity(0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.18),
            blurRadius: 28,
            spreadRadius: -4,
          ),
          BoxShadow(
            color: Colors.black.withOpacity(0.55),
            blurRadius: 20,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(2),
                color: Colors.white.withOpacity(0.2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Header row
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                // Neon dot accent
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    boxShadow: [
                      BoxShadow(color: color.withOpacity(0.7), blurRadius: 8)
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    brandName,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: onClose,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withOpacity(0.07),
                    ),
                    child: Icon(Icons.close_rounded,
                        color: Colors.white60, size: 18),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'Model seçin',
              style: TextStyle(
                color: Colors.white.withOpacity(0.45),
                fontSize: 12.5,
                fontWeight: FontWeight.w400,
                letterSpacing: 0.3,
              ),
            ),
          ),
          const SizedBox(height: 16),

          Divider(
            height: 1,
            thickness: 1,
            color: Colors.white.withOpacity(0.06),
          ),

          // Model list
          if (loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: FluxColors.primaryAction,
              ),
            )
          else if (models == null || models!.isEmpty)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Text(
                'Bu markaya ait model bulunamadı.',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.45),
                  fontSize: 14,
                ),
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                itemCount: models!.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final m = models![i];
                  final mName = m['name']?.toString() ?? '';
                  final favKey = '${brandName}_$mName';
                  return _ModelRow(
                    modelName: mName,
                    accentColor: color,
                    isFavorite: isFavorite(m),
                    hasUnread: isFavorite(m)
                        ? false
                        : (favoriteUnreadMap[favKey] == true),
                    hasReply: favoriteReplyMap[favKey] == true,
                    hasSupportUnread: favoriteSupportUnreadMap[favKey] ?? 0,
                    onTap: () => onModelTap(m),
                    onFavoriteToggle: () => onToggleFavorite(m),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _ModelRow extends StatelessWidget {
  final String modelName;
  final Color accentColor;
  final bool isFavorite;
  final bool hasUnread;
  final bool hasReply;
  final int hasSupportUnread;
  final VoidCallback onTap;
  final VoidCallback onFavoriteToggle;

  const _ModelRow({
    required this.modelName,
    required this.accentColor,
    required this.isFavorite,
    this.hasUnread = false,
    this.hasReply = false,
    this.hasSupportUnread = 0,
    required this.onTap,
    required this.onFavoriteToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        highlightColor: accentColor.withOpacity(0.07),
        splashColor: accentColor.withOpacity(0.12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: const Color(0xFF141E30).withOpacity(0.92),
            border: Border.all(
              color: Colors.white.withOpacity(0.07),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              // Tiny neon dot
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accentColor.withOpacity(0.85),
                  boxShadow: [
                    BoxShadow(
                        color: accentColor.withOpacity(0.5), blurRadius: 6),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  modelName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              
              // Indicators
              if (hasReply)
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: Icon(Icons.alternate_email_rounded, color: Color(0xFF4A90E2), size: 16),
                )
              else if (hasUnread)
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: const BoxDecoration(
                    color: Color(0xFF4A90E2),
                    shape: BoxShape.circle,
                  ),
                ),
              
              if (hasSupportUnread > 0)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF8C00).withOpacity(0.15),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFFFF8C00).withOpacity(0.4)),
                  ),
                  child: Text(
                    hasSupportUnread.toString(),
                    style: const TextStyle(color: Color(0xFFFF8C00), fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
              GestureDetector(
                onTap: onFavoriteToggle,
                child: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Icon(
                    isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                    color: isFavorite ? const Color(0xFFFFD60A) : Colors.white24,
                    size: 24,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: Colors.white.withOpacity(0.35),
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UnreadBadge extends StatelessWidget {
  final int count;
  final bool isFavorite;

  const _UnreadBadge({required this.count, this.isFavorite = false});

  @override
  Widget build(BuildContext context) {
    final label = count > 99 ? '99+' : '$count';
    final mainColor = isFavorite ? const Color(0xFF00E5FF) : const Color(0xFF25D366);
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: mainColor.withOpacity(0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: mainColor.withOpacity(0.4), width: 1),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: mainColor,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
class _SupportUnreadBadge extends StatelessWidget {
  final int count;
  const _SupportUnreadBadge({this.count = 0});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: const BoxDecoration(
        color: Color(0xFFFF8C00), // Orange
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0xFFFF8C00),
            blurRadius: 4,
            spreadRadius: 1,
          )
        ],
      ),
      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
      child: Center(
        child: Text(
          count > 99 ? '99+' : count.toString(),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 9,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
