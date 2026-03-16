import 'dart:async';
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../supabase_client.dart';
import '../../theme.dart';
import '../../widgets/car_silhouette.dart';
import '../../services/community_unread_service.dart';
import '../../services/support_unread_service.dart';
import '../../services/haptic_service.dart';
import '../../widgets/flux_background.dart';
import '../../widgets/spinning_flux_logo.dart';
import 'community_chat_page.dart';

/// Returns a community row for (brand, model). Creates one if it doesn't exist.
/// Tüm modeller için dinamik: Genel, Teknik, Destek sekmeleri her modelde çalışır.
Future<Map<String, dynamic>?> getOrCreateCommunity({
  required String brandName,
  required String modelName,
  String? imageUrl,
}) async {
  try {
    final brandTrim = brandName.trim();
    final modelTrim = modelName.trim();
    if (brandTrim.isEmpty || modelTrim.isEmpty) return null;

    final existing = await supabase
        .from('communities')
        .select()
        .eq('brand', brandTrim)
        .eq('model', modelTrim)
        .maybeSingle();
    if (existing != null) {
      final existingMap = Map<String, dynamic>.from(existing as Map);
      final incomingImage = imageUrl?.trim();
      final currentImage = existingMap['image_url']?.toString().trim();
      if (incomingImage != null &&
          incomingImage.isNotEmpty &&
          incomingImage != currentImage) {
        final updated = await supabase
            .from('communities')
            .update({'image_url': incomingImage})
            .eq('id', existingMap['id'])
            .select()
            .maybeSingle();
        if (updated != null) {
          return Map<String, dynamic>.from(updated as Map);
        }
      }
      return existingMap;
    }
    final name = '$brandTrim $modelTrim Topluluğu';
    final inserted = await supabase
        .from('communities')
        .insert({
          'name': name,
          'brand': brandTrim,
          'model': modelTrim,
          if (imageUrl != null && imageUrl.trim().isNotEmpty)
            'image_url': imageUrl.trim(),
        })
        .select()
        .single();
    return Map<String, dynamic>.from(inserted as Map);
  } catch (e) {
    debugPrint('getOrCreateCommunity error: $e');
    return null;
  }
}

/// Second view: models of the selected brand. Tap a model -> getOrCreateCommunity -> ChatPage.
class BrandModelsPage extends StatefulWidget {
  final Map<String, dynamic> brand;

  const BrandModelsPage({super.key, required this.brand});

  @override
  State<BrandModelsPage> createState() => _BrandModelsPageState();
}

class _BrandModelsPageState extends State<BrandModelsPage> {
  late final Future<List<dynamic>> _modelsFuture;
  Map<String, int> _modelUnreadMap = {};
  Map<String, bool> _modelReplyMap = {};
  Map<String, bool> _modelSupportMap = {}; // turuncu: okunmamış destek talebi

  String get _brandName => widget.brand['name']?.toString() ?? '';

  @override
  void initState() {
    super.initState();
    final brandId = widget.brand['id']?.toString();
    if (brandId == null || brandId.isEmpty) {
      _modelsFuture = Future.value(<dynamic>[]);
    } else {
      _modelsFuture = Supabase.instance.client
          .from('models')
          .select()
          .eq('brand_id', brandId);
    }
    // Anlık: cache'den hemen göster
    _loadUnreadIndicators();
    // Arka planda Supabase'den gerçek sayıları çek ve UI'ı güncelle
    Future.microtask(() async {
      await CommunityUnreadService.instance.refreshHasAnyUnread(force: true);
      _loadUnreadIndicators();

      CommunityUnreadService.instance.updateTrigger
          .addListener(_onUnreadTrigger);
      SupportUnreadService.instance.updateTrigger.addListener(_onUnreadTrigger);
    });
  }

  void _onUnreadTrigger() {
    if (mounted) {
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

  /// Safe parse: force ALL fields to String via .toString() so int/num from DB never crash.
  static Map<String, dynamic> _safeModelRow(dynamic e) {
    final m =
        e is Map ? Map<String, dynamic>.from(e as Map) : <String, dynamic>{};
    return {
      'id': m['id']?.toString() ?? '',
      'name': m['name']?.toString() ?? '',
      'image_url': m['image_url']?.toString(),
      'brand_id': m['brand_id']?.toString() ?? '',
      'year': m['year']?.toString() ?? '',
      'range': m['range']?.toString() ?? '',
      'horsepower': m['horsepower']?.toString() ?? '',
    };
  }

  Future<void> _openChat(Map<String, dynamic> model) async {
    final modelName = model['name']?.toString() ?? '';
    if (modelName.isEmpty) return;
    // Anında yükleme ekranı aç; getOrCreateCommunity arka planda tamamlansın
    final community = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => _LoadingCommunityPage(
          brandName: _brandName,
          modelName: modelName,
          imageUrl: model['image_url']?.toString(),
        ),
      ),
    );
    if (!mounted) return;
    if (community != null) {
      // Marka logosunu community map'ine ekle → AppBar'da kullanılacak
      final enriched = Map<String, dynamic>.from(community)
        ..['brand_logo_url'] = widget.brand['logo_url']?.toString();
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => CommunityChatPage(community: enriched),
        ),
      );
      if (!mounted) return;
      final communityId = community['id']?.toString().trim();
      if (communityId != null && communityId.isNotEmpty) {
        await CommunityUnreadService.instance.markCommunityRead(
          communityId: communityId,
          seenMessageAt: DateTime.now().toUtc(),
        );
      }
      final optimisticCount = Map<String, int>.from(_modelUnreadMap);
      optimisticCount[modelName] = 0;
      final optimisticReply = Map<String, bool>.from(_modelReplyMap);
      optimisticReply[modelName] = false;
      setState(() {
        _modelUnreadMap = optimisticCount;
        _modelReplyMap = optimisticReply;
      });
      await _loadUnreadIndicators();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Topluluk açılamadı.')),
      );
    }
  }

  Future<void> _loadUnreadIndicators({bool silent = false}) async {
    try {
      final communitiesRes = await supabase
          .from('communities')
          .select('id, model')
          .eq('brand', _brandName);
      final communities =
          List<Map<String, dynamic>>.from(communitiesRes as List);
      if (communities.isEmpty) {
        if (mounted) {
          setState(() {
            _modelUnreadMap = {};
            _modelReplyMap = {};
          });
        }
        return;
      }
      final ids = communities
          .map((c) => c['id']?.toString().trim())
          .whereType<String>()
          .where((id) => id.isNotEmpty)
          .toList();
      final countMap = await CommunityUnreadService.instance
          .getUnreadCountMapForCommunityIds(ids);
      final replyMap = await CommunityUnreadService.instance
          .getUnreadReplyMapForCommunityIds(ids);
      final supportMap = await SupportUnreadService.instance
          .getUnreadSupportCountMapForCommunityIds(ids);

      final currentModelMap = <String, int>{};
      final currentReplyMap = <String, bool>{};
      final currentSupportMap = <String, bool>{};

      for (final c in communities) {
        final id = c['id']?.toString().trim();
        final model = c['model']?.toString().trim();
        if (id == null || id.isEmpty || model == null || model.isEmpty)
          continue;
        final count = countMap[id] ?? 0;
        final hasReply = replyMap[id] ?? false;
        final hasSupport = (supportMap[id] ?? 0) > 0;
        if (count > 0) {
          currentModelMap[model] = count;
        }
        if (hasReply) currentReplyMap[model] = true;
        if (hasSupport) currentSupportMap[model] = true;
      }
      if (mounted) {
        setState(() {
          _modelUnreadMap = currentModelMap;
          _modelReplyMap = currentReplyMap;
          _modelSupportMap = currentSupportMap;
        });
      }
      await CommunityUnreadService.instance.refreshHasAnyUnread(force: true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _modelUnreadMap = {};
          _modelReplyMap = {};
        });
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
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
          color: FluxColors.textPrimary,
        ),
        title: const Text(
          'Gruplar',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: FluxColors.textPrimary,
          ),
        ),
      ),
      body: FluxBackground(
        child: FutureBuilder<List<dynamic>>(
          future: _modelsFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(
                  color: FluxColors.primaryAction,
                  strokeWidth: 2,
                ),
              );
            }
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'HATA: ${snapshot.error}',
                    style: const TextStyle(
                      color: Colors.red,
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }
            if (!snapshot.hasData || snapshot.data!.isEmpty) {
              return const Center(
                child: Text(
                  'Bu markaya ait model bulunamadı.',
                  style: TextStyle(
                    fontSize: 16,
                    color: FluxColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
              );
            }
            final data = snapshot.data!;
            return GridView.builder(
              padding: EdgeInsets.only(
                top: topPadding + 12,
                left: 16,
                right: 16,
                bottom: 12,
              ),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.85,
              ),
              itemCount: data.length + 1,
              itemBuilder: (context, index) {
                if (index == data.length) {
                  return const _RequestModelCard();
                }
                final row = data[index];
                final modelMap = _safeModelRow(row);
                final mName = modelMap['name']?.toString() ?? '';
                return _ModelCard(
                  modelMap: modelMap,
                  brandName: _brandName,
                  brandLogoUrl: widget.brand['logo_url']?.toString(),
                  unreadCount: _modelUnreadMap[mName] ?? 0,
                  hasReply: _modelReplyMap[mName] ?? false,
                  hasUnreadSupport: _modelSupportMap[mName] ?? false,
                  onTap: () => _openChat(modelMap),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// Tıklanınca anında açılır; getOrCreateCommunity bitince pop(community) ile döner.
class _LoadingCommunityPage extends StatefulWidget {
  final String brandName;
  final String modelName;
  final String? imageUrl;

  const _LoadingCommunityPage({
    required this.brandName,
    required this.modelName,
    this.imageUrl,
  });

  @override
  State<_LoadingCommunityPage> createState() => _LoadingCommunityPageState();
}

class _LoadingCommunityPageState extends State<_LoadingCommunityPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final community = await getOrCreateCommunity(
      brandName: widget.brandName,
      modelName: widget.modelName,
      imageUrl: widget.imageUrl,
    );
    if (!mounted) return;
    Navigator.of(context).pop(community);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: FluxBackground(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(
                color: FluxColors.primaryAction,
                strokeWidth: 2,
              ),
              const SizedBox(height: 16),
              Text(
                'Gruba katılıyorsunuz...',
                style: TextStyle(
                  color: FluxColors.textSecondary,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Model satırı: araç fotoğrafı (models.image_url) veya marka logosu + premium tipografi.
class _ModelCard extends StatelessWidget {
  final Map<String, dynamic> modelMap;
  final String brandName;
  final String? brandLogoUrl;
  final int unreadCount;
  final bool hasReply;
  final bool hasUnreadSupport;
  final VoidCallback onTap;

  const _ModelCard({
    required this.modelMap,
    required this.brandName,
    this.brandLogoUrl,
    this.unreadCount = 0,
    this.hasReply = false,
    this.hasUnreadSupport = false,
    required this.onTap,
  });

  bool get _hasUnread => unreadCount > 0;

  /// Araç fotoğrafı: yuvarlak değil, yuvarlatılmış dikdörtgen (araba oranına uygun).
  static const _imageWidth = 92.0;
  static const _imageHeight = 60.0;
  static const _imageRadius = 10.0;

  @override
  Widget build(BuildContext context) {
    final modelName = modelMap['name']?.toString() ?? '';
    // KULLANICI İSTEĞİ: Model resmi yerine her zaman marka logosu kullanılacak.
    final imageUrl = brandLogoUrl;
    final hasImage = imageUrl != null && imageUrl.trim().isNotEmpty;
    // Premium yüzük rengi için
    final ringColor = _ringColorForModel(brandName);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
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
            borderRadius: BorderRadius.circular(20),
            highlightColor: ringColor.withOpacity(0.1),
            splashColor: ringColor.withOpacity(0.2),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _PremiumLogoRing(
                    accentColor: ringColor,
                    size: 52,
                    child: Center(
                      child: CarSilhouette(
                        style: getCarStyleForBrand(brandName),
                        color: ringColor,
                        width: 32,
                        height: 12.8,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Text(
                      modelName,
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
                  if (_hasUnread || hasUnreadSupport || hasReply) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 4,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (_hasUnread || hasReply)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (hasReply)
                                Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: Icon(
                                    Icons.alternate_email_rounded,
                                    color: FluxColors.chatAccent,
                                    size: 16,
                                  ),
                                ),
                              if (_hasUnread) _UnreadCountBadge(count: unreadCount),
                            ],
                          ),
                        if (hasUnreadSupport)
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFFFF8C00),
                              boxShadow: [
                                BoxShadow(
                                  color:
                                      const Color(0xFFFF8C00).withOpacity(0.50),
                                  blurRadius: 8,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Color _ringColorForModel(String brandName) {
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

  Widget _logoPlaceholder() {
    return const SizedBox(
      width: 48,
      height: 48,
      child: Center(
        child: Icon(
          Icons.directions_car_rounded,
          size: 24,
          color: Colors.white54,
        ),
      ),
    );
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

/// Premium sayılı badge: unread mesaj adedi (1-99), 100+ ise "99+" gösterir.
class _UnreadCountBadge extends StatelessWidget {
  final int count;

  const _UnreadCountBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    final label = count > 99 ? '99+' : '$count';
    final isWide = count > 9;
    return Container(
      width: isWide ? null : 26,
      height: 26,
      constraints: const BoxConstraints(minWidth: 26, maxHeight: 26),
      padding: EdgeInsets.symmetric(horizontal: isWide ? 8 : 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: const Color(0xFF0A1628), // Koyu lacivert
        border: Border.all(
          color: const Color(0xFF5EE6FF).withOpacity(0.7),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF5EE6FF).withOpacity(0.25),
            blurRadius: 8,
            spreadRadius: 0,
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Color(0xFF5EE6FF), // Electric cyan
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          height: 1.0,
        ),
      ),
    );
  }
}

class _RequestModelCard extends StatelessWidget {
  const _RequestModelCard();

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
                  'Model Talebi',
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
                    'request_type': 'model',
                    'model_name': controller.text.trim(),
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
                    'Model İste',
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
