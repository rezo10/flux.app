import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../supabase_client.dart';
import '../../theme.dart';
import '../../widgets/flux_background.dart';
import '../../widgets/spinning_flux_logo.dart';

/// Bugün / Dün / dd.MM.yyyy (saat gösterme).
String formatNewsDate(String? dateString) {
  if (dateString == null || dateString.trim().isEmpty) return '';
  try {
    final date = DateTime.parse(dateString).toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final aDate = DateTime(date.year, date.month, date.day);
    final yesterday = today.subtract(const Duration(days: 1));
    if (aDate == today) return 'Bugün';
    if (aDate == yesterday) return 'Dün';
    return '${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}.${date.year}';
  } catch (_) {
    return dateString;
  }
}

/// Haberler tab: Supabase `news` listesi, kart tıklanınca detay sayfası.
class NewsPage extends StatefulWidget {
  const NewsPage({super.key});

  @override
  State<NewsPage> createState() => _NewsPageState();
}

class _NewsPageState extends State<NewsPage> {
  Future<List<Map<String, dynamic>>>? _newsFuture;

  Future<List<Map<String, dynamic>>> _fetchNews() async {
    try {
      final res = await supabase
          .from('news')
          .select('id, title, content, image_url, created_at')
          .eq('is_active', true)
          .order('created_at', ascending: false);
      return (res as List<dynamic>).cast<Map<String, dynamic>>();
    } catch (_) {
      final res = await supabase
          .from('news')
          .select('id, title, content, image_url, created_at')
          .order('created_at', ascending: false);
      return (res as List<dynamic>).cast<Map<String, dynamic>>();
    }
  }

  @override
  void initState() {
    super.initState();
    _newsFuture = _fetchNews();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Haberler',
          style: TextStyle(
            color: FluxColors.textPrimary,
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
        ),
      ),
      body: FluxBackground(
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _newsFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: SpinningFluxLogo(size: 40));
            }
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 48,
                        color: FluxColors.textSecondary.withOpacity(0.7),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Haberler yüklenemedi.',
                        style: TextStyle(
                          color: FluxColors.textSecondary,
                          fontSize: 16,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              );
            }
            final list = snapshot.data ?? [];
            if (list.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.article_outlined,
                        size: 64,
                        color: FluxColors.textSecondary.withOpacity(0.5),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Henüz haber yok',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w500,
                          color: FluxColors.textPrimary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Yeni haberler burada listelenecek.',
                        style: TextStyle(
                          fontSize: 15,
                          color: FluxColors.textSecondary.withOpacity(0.9),
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              );
            }
            return RefreshIndicator(
              onRefresh: () async {
                setState(() => _newsFuture = _fetchNews());
              },
              color: FluxColors.primaryAction,
              backgroundColor: FluxColors.surface,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final news = list[index];
                  return _NewsListCard(
                    news: news,
                    index: index,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (context) => NewsDetailPage(news: news, index: index),
                        ),
                      );
                    },
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Liste kartı: Hero görsel (180px), başlık + tarih. InkWell ile tıklanabilir.
class _NewsListCard extends StatelessWidget {
  final Map<String, dynamic> news;
  final int index;
  final VoidCallback onTap;

  const _NewsListCard({required this.news, required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final title = news['title'] as String? ?? '';
    final imageUrl = news['image_url'] as String?;
    final hasImage = imageUrl != null && imageUrl.toString().trim().isNotEmpty;
    final formattedDate = formatNewsDate(news['created_at'] as String?);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              color: FluxColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: FluxColors.textSecondary.withOpacity(0.12),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.2),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 180,
                  width: double.infinity,
                  child: hasImage
                      ? CachedNetworkImage(
                          imageUrl: imageUrl!,
                          fit: BoxFit.cover,
                          placeholder: (_, __) => Container(
                            color: FluxColors.surfaceElevated,
                            child: const Center(
                              child: SpinningFluxLogo(size: 32),
                            ),
                          ),
                          errorWidget: (_, __, ___) => _placeholderImage(),
                        )
                      : _placeholderImage(),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: FluxColors.textPrimary,
                          height: 1.3,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (formattedDate.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          formattedDate,
                          style: TextStyle(
                            fontSize: 12,
                            color: FluxColors.textSecondary.withOpacity(0.9),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _placeholderImage() {
    return Container(
      color: FluxColors.surfaceElevated,
      child: Center(
        child: Icon(
          Icons.article_outlined,
          size: 48,
          color: FluxColors.textSecondary.withOpacity(0.4),
        ),
      ),
    );
  }
}

/// Haber detay: üstte büyük görsel (300px), overlay geri butonu, altta tarih / başlık / divider / içerik.
class NewsDetailPage extends StatelessWidget {
  final Map<String, dynamic> news;
  final int index;

  const NewsDetailPage({super.key, required this.news, required this.index});

  @override
  Widget build(BuildContext context) {
    final title = news['title'] as String? ?? '';
    final content = news['content'] as String? ?? '';
    final imageUrl = news['image_url'] as String?;
    final hasImage = imageUrl != null && imageUrl.toString().trim().isNotEmpty;
    final formattedDate = formatNewsDate(news['created_at'] as String?);

    return Scaffold(
      backgroundColor: FluxColors.background,
      body: FluxBackground(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Stack(
                alignment: Alignment.topLeft,
                children: [
                  SizedBox(
                    height: 300,
                    width: double.infinity,
                    child: hasImage
                        ? CachedNetworkImage(
                            imageUrl: imageUrl!,
                            fit: BoxFit.cover,
                            placeholder: (_, __) => Container(
                              color: FluxColors.surfaceElevated,
                              child: const Center(
                                child: SpinningFluxLogo(size: 40),
                              ),
                            ),
                            errorWidget: (_, __, ___) => _heroPlaceholder(),
                          )
                        : _heroPlaceholder(),
                  ),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Material(
                        color: Colors.black.withOpacity(0.4),
                        borderRadius: BorderRadius.circular(24),
                        child: InkWell(
                          onTap: () => Navigator.of(context).pop(),
                          borderRadius: BorderRadius.circular(24),
                          child: const Padding(
                            padding: EdgeInsets.all(10),
                            child: Icon(
                              Icons.arrow_back_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (formattedDate.isNotEmpty) ...[
                      Text(
                        formattedDate,
                        style: TextStyle(
                          fontSize: 13,
                          color: FluxColors.textSecondary.withOpacity(0.95),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        color: FluxColors.textPrimary,
                        height: 1.25,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: FluxColors.textSecondary.withOpacity(0.2),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      content,
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.55,
                        color: FluxColors.textPrimary,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heroPlaceholder() {
    return Container(
      height: 300,
      width: double.infinity,
      color: FluxColors.surfaceElevated,
      child: Center(
        child: Icon(
          Icons.article_outlined,
          size: 72,
          color: FluxColors.textSecondary.withOpacity(0.35),
        ),
      ),
    );
  }
}
