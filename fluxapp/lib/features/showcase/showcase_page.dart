import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../theme.dart';

import '../../supabase_client.dart';

class ShowcaseItem {
  final String id;
  final String title;
  final String seller;
  final String imageUrl;
  final String productUrl;
  final String discountBadgeText;
  final String actionButtonText;
  final String clipboardCode;

  final String category; // 'aksesuar', 'enerji', 'sigorta' vs...

  const ShowcaseItem({
    required this.id,
    required this.title,
    required this.seller,
    required this.imageUrl,
    required this.productUrl,
    required this.discountBadgeText,
    required this.actionButtonText,
    required this.clipboardCode,
    required this.category,
  });

  factory ShowcaseItem.fromJson(Map<String, dynamic> json) {
    return ShowcaseItem(
      id: json['id'] as String,
      title: json['title'] as String,
      seller: json['seller_name'] as String,
      imageUrl: json['image_url'] as String,
      productUrl: json['product_url'] as String,
      discountBadgeText: json['discount_badge_text'] as String? ??
          'Flux Üyelerine Özel %10 İndirim',
      actionButtonText:
          json['action_button_text'] as String? ?? 'Kodu Al ve Mağazaya Git',
      clipboardCode: json['clipboard_code'] as String? ?? 'FLUX10',
      category: json['category'] as String? ?? 'tümü',
    );
  }
}

class ShowcasePage extends StatefulWidget {
  const ShowcasePage({super.key});

  @override
  State<ShowcasePage> createState() => _ShowcasePageState();
}

class _ShowcasePageState extends State<ShowcasePage> {
  List<ShowcaseItem> _allItems = [];
  bool _isLoading = true;
  String? _error;

  String _selectedCategory = 'Tümü';
  final List<String> _categories = [
    'Tümü',
    'Aksesuar',
    'Enerji & Şarj',
    'Sigorta & Finans'
  ];

  @override
  void initState() {
    super.initState();
    _fetchItems();
  }

  Future<void> _fetchItems() async {
    if (mounted) setState(() { _isLoading = true; _error = null; });
    try {
      final response = await supabase
          .from('showcase_items')
          .select()
          .eq('is_active', true)
          .order('order_index', ascending: true);

      final items = (response as List)
          .map((json) => ShowcaseItem.fromJson(Map<String, dynamic>.from(json as Map)))
          .toList();

      if (mounted) {
        setState(() {
          _allItems = items;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Fırsatlar yüklenemedi. Lütfen tekrar dene.';
          _isLoading = false;
        });
      }
    }
  }

  void _onActionTapped(BuildContext context, ShowcaseItem item) async {
    // 1. Pano Kopyalaması
    await Clipboard.setData(ClipboardData(text: item.clipboardCode));

    // 2. Bildirim
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              '${item.clipboardCode} kodu kopyalandı! Ödeme ekranında yapıştırmayı unutmayın.'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );
    }

    // 3. Yönlendirme
    final url = Uri.parse(item.productUrl);
    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      // ignore
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FluxColors.background,
      body: SafeArea(
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
          child: CircularProgressIndicator(color: FluxColors.textPrimary));
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.wifi_off_rounded, size: 48, color: FluxColors.textSecondary),
            const SizedBox(height: 16),
            Text(_error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: FluxColors.textSecondary)),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _fetchItems,
              child: const Text('Tekrar Dene'),
            ),
          ],
        ),
      );
    }

    final List<ShowcaseItem> displayItems = _selectedCategory == 'Tümü'
        ? _allItems
        : _allItems.where((i) => i.category == _selectedCategory).toList();

    if (_allItems.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: const Color(0xFFD4AF37).withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.electric_bolt_rounded,
                size: 48,
                color: Color(0xFFD4AF37),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Fırsatlar yakında burada!',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: FluxColors.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Sana özel kampanyalar hazırlanıyor.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: FluxColors.textSecondary,
                fontSize: 14,
              ),
            ),
          ],
        ),
      );
    }

    if (displayItems.isEmpty) {
      return Column(
        children: [
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            child: Row(
              children: [
                const Text(
                  'Size Özel Fırsatlar',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w600,
                    color: FluxColors.textPrimary,
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _buildFilterChips(),
          const Expanded(
            child: Center(
              child: Text(
                'Bu kategoride fırsat bulunamadı.',
                style: TextStyle(color: FluxColors.textSecondary),
              ),
            ),
          ),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchItems,
      color: FluxColors.textPrimary,
      backgroundColor: FluxColors.surface,
      child: ListView.separated(
        padding: const EdgeInsets.only(left: 0, right: 0, top: 16, bottom: 90),
        itemCount: displayItems.length + 2,
        separatorBuilder: (context, index) {
          if (index == 0) return const SizedBox(height: 16);
          if (index == displayItems.length) return const SizedBox(height: 48);
          return const SizedBox(height: 32);
        },
        itemBuilder: (context, index) {
          if (index == 0) {
            // Header Content
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                  child: Text(
                    'Size Özel Fırsatlar',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w600,
                      color: FluxColors.textPrimary,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _buildFilterChips(),
              ],
            );
          }

          if (index == displayItems.length + 1) {
            // Footer Content
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'Şimdilik bu kadar. Yeni fırsatlar yolda!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: FluxColors.textSecondary,
                ),
              ),
            );
          }

          final item = displayItems[index - 1];
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _buildShowcaseCard(context, item),
          );
        },
      ),
    );
  }

  Widget _buildFilterChips() {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: _categories.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final cat = _categories[index];
          final isSelected = _selectedCategory == cat;

          return GestureDetector(
            onTap: () {
              setState(() {
                _selectedCategory = cat;
              });
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected
                    ? const Color(0xFFD4AF37).withValues(alpha: 0.15)
                    : FluxColors.surfaceElevated,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected
                      ? const Color(0xFFD4AF37).withValues(alpha: 0.5)
                      : Colors.transparent,
                  width: 1.5,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                cat,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: isSelected
                      ? const Color(0xFFD4AF37)
                      : FluxColors.textSecondary,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildShowcaseCard(BuildContext context, ShowcaseItem item) {
    return Container(
      decoration: BoxDecoration(
        color: FluxColors
            .surface, // Ya da çok açık gri/beyaz, temanın tasarımına göre.
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 24,
            offset: const Offset(0, 10),
            spreadRadius: -4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Hero Image
          ClipRRect(
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(24),
              topRight: Radius.circular(24),
            ),
            child: Image.network(
              item.imageUrl,
              height: 240,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Container(
                height: 240,
                color: Colors.grey.withValues(alpha: 0.1),
                child: const Center(child: Icon(Icons.broken_image, size: 40)),
              ),
            ),
          ),

          // Content
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Seller Name
                Text(
                  item.seller.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Colors.grey,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 6),

                // Product Title
                Text(
                  item.title,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: FluxColors.textPrimary,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 14),

                // Badge
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD4AF37)
                        .withValues(alpha: 0.15), // Elegant Gold
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: const Color(0xFFD4AF37).withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    item.discountBadgeText,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFD4AF37),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Action Button
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: () => _onActionTapped(context, item),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: FluxColors
                          .textPrimary, // Karanlık mode için tok kapalı ton veya beyaz.
                      foregroundColor: FluxColors.background,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      item.actionButtonText,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
