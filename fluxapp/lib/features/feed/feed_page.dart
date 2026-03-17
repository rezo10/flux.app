import 'dart:convert';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../supabase_client.dart';
import '../../theme.dart';
import '../../widgets/flux_background.dart';
import '../../widgets/flux_logo.dart';
import '../../widgets/spinning_flux_logo.dart';
import '../../services/dm_unread_service.dart';
import '../../services/haptic_service.dart';
import '../../services/sound_service.dart';
import '../../services/user_service.dart';
import '../messages/conversations_page.dart';
import 'create_post_page.dart';
import 'comments_sheet.dart';
import 'post_card.dart';
import 'vehicle_selector_sheet.dart';

/// Safe int from JSON/DB (handles double, NaN, null). Prevents "double is not a subtype of int".
int _safeInt(dynamic value, {int defaultValue = 0}) {
  if (value == null) return defaultValue;
  if (value is int) return value;
  if (value is double) {
    if (value.isNaN || !value.isFinite) return defaultValue;
    return value.round();
  }
  if (value is num) return value.toInt();
  return defaultValue;
}

// _fetchFeedWithLikes moved inside FeedPage state to access filters.

/// Search posts by content (description) only. Case-insensitive. Returns same shape as feed (with _like_count, _comment_count, _is_liked).
Future<List<Map<String, dynamic>>> _searchPostsByContent(String query) async {
  final q = query.trim();
  if (q.isEmpty) return [];

  final user = supabase.auth.currentUser;
  final postsRes = await supabase
      .from('posts')
      .select('*, profiles!posts_user_id_fkey(username, avatar_url, full_name)')
      .ilike('content', '%$q%')
      .order('created_at', ascending: false)
      .limit(50); // Arama sonuçlarında sayfalama yerine sabit limit
  final posts = (postsRes as List<dynamic>).cast<Map<String, dynamic>>();
  if (posts.isEmpty) return posts;

  final postIds = posts.map((p) => p['id']?.toString() ?? '').where((id) => id.isNotEmpty).toList();

  final likesRes = await supabase
      .from('likes')
      .select('post_id')
      .inFilter('post_id', postIds);
  final likesList = (likesRes as List<dynamic>).cast<Map<String, dynamic>>();
  final likeCountByPost = <String, int>{};
  for (final row in likesList) {
    final pid = row['post_id'] as String?;
    if (pid != null) likeCountByPost[pid] = (likeCountByPost[pid] ?? 0) + 1;
  }

  final commentsRes = await supabase
      .from('comments')
      .select('post_id')
      .inFilter('post_id', postIds);
  final commentsList =
      (commentsRes as List<dynamic>).cast<Map<String, dynamic>>();
  final commentCountByPost = <String, int>{};
  for (final row in commentsList) {
    final pid = row['post_id'] as String?;
    if (pid != null)
      commentCountByPost[pid] = (commentCountByPost[pid] ?? 0) + 1;
  }

  Set<String> myLikedIds = {};
  if (user != null) {
    final myRes = await supabase
        .from('likes')
        .select('post_id')
        .eq('user_id', user.id)
        .inFilter('post_id', postIds);
    final myList = (myRes as List<dynamic>).cast<Map<String, dynamic>>();
    myLikedIds =
        myList.map((r) => r['post_id'] as String?).whereType<String>().toSet();
  }

  for (final p in posts) {
    final id = p['id'] as String? ?? '';
    p['_like_count'] = _safeInt(likeCountByPost[id]);
    p['_comment_count'] = _safeInt(commentCountByPost[id]);
    p['_is_liked'] = myLikedIds.contains(id);
  }
  return posts;
}

/// Akış tab: Instagram-style feed. Fetches from Supabase `posts`; dummy UI when empty.
class FeedPage extends StatefulWidget {
  /// Değişince akış yeniden yüklenir (örn. gönderi paylaşıldıktan sonra).
  final int refreshTrigger;

  /// Beğeni değişince çağrılır; profil/akış senkron kalır.
  final VoidCallback? onLikeChanged;

  /// Ev sekmesine basıldığında (zaten Akış'tayken) tetiklenir; scroll-to-top veya refresh.
  final ValueNotifier<int>? feedTabTappedWhileVisible;

  /// Gönderi oluşturma ekranından başarıyla dönüldüğünde artar; akış yenilenip ardından başarı sesi çalınır.
  final ValueNotifier<int>? postCreatedCounter;

  /// Ana sayfada görünen premium "+" ile tartışma açma akışı.
  final VoidCallback? onCreateTopicTap;

  /// Profil sayfasından tetiklenen filtreleme desteği.
  final ValueNotifier<Map<String, dynamic>?>? filterRequest;

  const FeedPage({
    super.key,
    this.refreshTrigger = 0,
    this.onLikeChanged,
    this.feedTabTappedWhileVisible,
    this.postCreatedCounter,
    this.onCreateTopicTap,
    this.filterRequest,
  });

  @override
  State<FeedPage> createState() => _FeedPageState();
}

class _FeedPageState extends State<FeedPage> {
  List<Map<String, dynamic>> _posts = [];
  bool _isLoading = true;
  bool _isFetchingMore = false;
  bool _hasMore = true;
  String? _error;
  static const int _pageSize = 5;

  final Map<String, ({int count, bool isLiked})> _likeOverlay = {};
  final ScrollController _scrollController = ScrollController();

  // Filtering
  Map<String, dynamic>? _myCar; // Kullanıcının profilindeki araç
  Map<String, dynamic>? _activeFilter; // Şu anki filtre (null = Tümü)
  bool _filtersLoaded = false;

  static const String _feedCacheKey = 'flux_feed_cache';

  Future<void> _loadFeedFromCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedString = prefs.getString(_feedCacheKey);
      if (cachedString != null) {
        final decoded = jsonDecode(cachedString) as List;
        final cachedPosts = decoded.map((e) => Map<String, dynamic>.from(e)).toList();
        if (cachedPosts.isNotEmpty && mounted) {
          setState(() {
            _posts = cachedPosts;
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      debugPrint('Feed cache load error: $e');
    }
  }

  Future<void> _saveFeedToCache(List<Map<String, dynamic>> postsToCache) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(postsToCache);
      await prefs.setString(_feedCacheKey, encoded);
    } catch (e) {
      debugPrint('Feed cache save error: $e');
    }
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadUserCarAndInitFeed();
    widget.feedTabTappedWhileVisible?.addListener(_onFeedTabTappedWhileVisible);
    widget.postCreatedCounter?.addListener(_onPostCreatedCounterChanged);
    widget.filterRequest?.addListener(_onFilterRequest);
    UserService.instance.blockedUserIds.addListener(_onBlockedUsersChanged);
  }

  void _onBlockedUsersChanged() {
    if (!mounted) return;
    final blocked = UserService.instance.blockedUserIds.value;
    setState(() {
      _posts.removeWhere((p) {
        final uid = p['user_id'] as String?;
        return uid != null && blocked.contains(uid);
      });
    });
  }

  void _onScroll() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200) {
      if (!_isFetchingMore && _hasMore && !_isLoading) {
        _fetchFeed(isLoadMore: true);
      }
    }
  }

  void _onFilterRequest() {
    final vehicle = widget.filterRequest?.value;
    if (vehicle != null && mounted) {
      if (_myCar == null || vehicle['model']['id'] != _myCar!['model']['id']) {
        // Eğer profil aracı değilse, geçici filtre olarak ayarla veya
        // profil aracı olsa bile aktif filtre yap.
      }
      setState(() {
        _activeFilter = vehicle;
      });
      _fetchFeed(isRefresh: true);
      // Scroll to top
      if (_scrollController.hasClients) {
        _scrollController.animateTo(0,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    }
  }

  Future<void> _loadUserCarAndInitFeed() async {
    await _loadFeedFromCache(); // Hızlıca eski önbelleği yükle

    final user = supabase.auth.currentUser;
    if (user != null) {
      // Profil ve araç modelini PARALEL çek
      try {
        final profile = await supabase
            .from('profiles')
            .select('car_model_id')
            .eq('id', user.id)
            .maybeSingle();

        final carModelId = profile?['car_model_id'];
        if (carModelId != null) {
          final modelRes = await supabase
              .from('models')
              .select('id, name, brand_id, brands(id, name, logo_url)')
              .eq('id', carModelId)
              .maybeSingle();

          if (modelRes != null && mounted) {
            final b = modelRes['brands'];
            setState(() {
              _myCar = {
                'brand': b,
                'model': {'id': modelRes['id'], 'name': modelRes['name']},
              };
              _activeFilter = _myCar;
              _filtersLoaded = true;
            });
          }
        }
      } catch (e) {
        debugPrint('Error loading user car: $e');
      }
    }

    if (mounted) {
      setState(() {
        _filtersLoaded = true;
      });
      _fetchFeed(isRefresh: true);
    }
  }

  Future<void> _fetchFeed({bool isLoadMore = false, bool isRefresh = false}) async {
    if (isLoadMore) {
      if (!mounted) return;
      setState(() { _isFetchingMore = true; });
    } else {
      if (!mounted) return;
      // Eğer elimizde zaten post varsa (cache'den gelmiş olabilir), 
      // isLoading'i true yapıp ekranı temizlemeyelim. 
      // Sadece sessizce arkada çekelim.
      if (_posts.isEmpty) {
        setState(() { _isLoading = true; _error = null; });
      }
      if (isRefresh) {
        _hasMore = true;
        // _posts.clear(); // Silmiyoruz! Twitter tipi cache için eski veriler kalsın.
      }
    }

    try {
      final user = supabase.auth.currentUser;
      var query = supabase.from('posts').select(
          '*, profiles!posts_user_id_fkey(username, avatar_url, full_name)');

      if (_activeFilter != null) {
        final modelId = _activeFilter!['model']['id'];
        query = query.filter(
          'trip_data',
          'cs',
          '{"vehicle_info":{"car_model_id":$modelId}}',
        );
      } else {
        query = query.isFilter('trip_data', null);
      }

      final offset = isLoadMore ? _posts.length : 0;
      final postsRes = await query
          .order('created_at', ascending: false)
          .range(offset, offset + _pageSize - 1);
      final newPosts = (postsRes as List<dynamic>).cast<Map<String, dynamic>>();

      if (newPosts.isEmpty) {
        if (mounted) {
          setState(() {
            _hasMore = false;
            _isLoading = false;
            _isFetchingMore = false;
          });
        }
        return;
      }

      final postIds = newPosts.map((p) => p['id']?.toString() ?? '').where((id) => id.isNotEmpty).toList();

      // Üç sorguyu PARALEL at — sıralı beklemek yerine aynı anda gönder
      final results = await Future.wait([
        supabase.from('likes').select('post_id').inFilter('post_id', postIds),
        supabase.from('comments').select('post_id').inFilter('post_id', postIds),
        if (user != null)
          supabase.from('likes').select('post_id').eq('user_id', user.id).inFilter('post_id', postIds)
        else
          Future.value(<dynamic>[]),
      ]);

      final likesList = (results[0] as List<dynamic>).cast<Map<String, dynamic>>();
      final likeCountByPost = <String, int>{};
      for (final row in likesList) {
        final pid = row['post_id'] as String?;
        if (pid != null) likeCountByPost[pid] = (likeCountByPost[pid] ?? 0) + 1;
      }

      final commentsList = (results[1] as List<dynamic>).cast<Map<String, dynamic>>();
      final commentCountByPost = <String, int>{};
      for (final row in commentsList) {
        final pid = row['post_id'] as String?;
        if (pid != null) commentCountByPost[pid] = (commentCountByPost[pid] ?? 0) + 1;
      }

      final myList = (results[2] as List<dynamic>).cast<Map<String, dynamic>>();
      final myLikedIds = myList.map((r) => r['post_id'] as String?).whereType<String>().toSet();

      for (final p in newPosts) {
        final id = p['id'] as String? ?? '';
        p['_like_count'] = _safeInt(likeCountByPost[id]);
        p['_comment_count'] = _safeInt(commentCountByPost[id]);
        p['_is_liked'] = myLikedIds.contains(id);
        final raw = p['profiles'];
        if (raw is List && raw.isNotEmpty && raw.first is Map) {
          p['profiles'] = raw.first as Map<String, dynamic>;
        }
      }

      final blocked = UserService.instance.blockedUserIds.value;
      if (blocked.isNotEmpty) {
        newPosts.removeWhere((p) {
          final uid = p['user_id'] as String?;
          return uid != null && blocked.contains(uid);
        });
      }

      if (mounted) {
        setState(() {
          if (isLoadMore) {
            _posts.addAll(newPosts);
          } else {
            _posts = newPosts;
          }
          if (newPosts.length < _pageSize) {
            _hasMore = false;
          }
          _isLoading = false;
          _isFetchingMore = false;
        });

        // Sadece ilk sayfa gelince ve filtre yokken / global akıştayken önbelleğe kaydet
        if (!isLoadMore && _activeFilter == null) {
          _saveFeedToCache(_posts);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
          _isFetchingMore = false;
        });
      }
    }
  }

  @override
  void dispose() {
    widget.feedTabTappedWhileVisible
        ?.removeListener(_onFeedTabTappedWhileVisible);
    widget.postCreatedCounter?.removeListener(_onPostCreatedCounterChanged);
    widget.filterRequest?.removeListener(_onFilterRequest);
    UserService.instance.blockedUserIds.removeListener(_onBlockedUsersChanged);
    _scrollController.dispose();
    super.dispose();
  }

  void _onFeedTabTappedWhileVisible() {
    if (!mounted) return;
    const threshold = 80.0;
    if (_scrollController.hasClients && _scrollController.offset > threshold) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    } else {
      _fetchFeed(isRefresh: true);
    }
  }

  Future<void> _onPostCreatedCounterChanged() async {
    if (!mounted) return;
    await _fetchFeed(isRefresh: true);
    try {
      if (!mounted) return;
      await SoundService.instance.playPostSuccess();
    } catch (_) {
      // Sessizce yut; ses çalmazsa uygulama bozulmasın.
    }
  }

  void _handlePostDeleted(String _) {
    if (!mounted) return;
    _fetchFeed(isRefresh: true);
    // Profile tab also needs refresh after a post deletion from feed.
    widget.onLikeChanged?.call();
  }

  Future<void> _playLikeSound() async {
    if (kIsWeb) return;
    try {
      // Ses ve haptic birlikte çalsın (premium senkronizasyon)
      await HapticService.instance.withSound(
        () => SoundService.instance.playLikeSound(),
        hapticType: HapticType.medium,
      );
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant FeedPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTrigger != widget.refreshTrigger) {
      _fetchFeed(isRefresh: true);
    }
  }

  int _likeCount(Map<String, dynamic> p) {
    final id = p['id'] as String? ?? '';
    final o = _likeOverlay[id];
    if (o != null) return o.count;
    return _safeInt(p['_like_count']);
  }

  int _commentCount(Map<String, dynamic> p) {
    return _safeInt(p['_comment_count']);
  }

  bool _isLiked(Map<String, dynamic> p) {
    final id = p['id'] as String? ?? '';
    final o = _likeOverlay[id];
    if (o != null) return o.isLiked;
    return p['_is_liked'] as bool? ?? false;
  }

  Future<void> _toggleLike(Map<String, dynamic> post) async {
    final postId = post['id'] as String?;
    if (postId == null) return;
    final user = supabase.auth.currentUser;
    if (user == null) return;

    final count = _likeCount(post);
    final isLiked = _isLiked(post);
    setState(() {
      _likeOverlay[postId] = (
        count: isLiked ? count - 1 : count + 1,
        isLiked: !isLiked,
      );
    });

    try {
      if (isLiked) {
        await supabase
            .from('likes')
            .delete()
            .eq('post_id', postId)
            .eq('user_id', user.id);
      } else {
        await supabase.from('likes').insert({
          'post_id': postId,
          'profile_id': user.id,
        });
        _playLikeSound();
      }
      if (mounted) widget.onLikeChanged?.call();
    } catch (_) {
      if (mounted) setState(() => _likeOverlay.remove(postId));
    }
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
        centerTitle: false,
        titleSpacing: 16,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 44,
              height: 44,
              child: FluxLogo(size: 44),
            ),
            const SizedBox(width: 8),
            Text(
              'Flux • Forum',
              style: const TextStyle(
                fontFamily: null,
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: FluxColors.textPrimary,
              ),
            ),
          ],
        ),
        actions: [
          // Büyüteç (pill) — mesaj ile aynı boyut
          Padding(
            padding: const EdgeInsets.only(right: 8, top: 6, bottom: 6),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  showSearch<void>(
                    context: context,
                    delegate: PostSearchDelegate(),
                  );
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: FluxColors.textSecondary.withOpacity(0.35),
                      width: 1.5,
                    ),
                  ),
                  child: const Icon(
                    Icons.search_rounded,
                    size: 18,
                  ),
                ),
              ),
            ),
          ),
          // Mesaj (pill) — sağda, logo/yazıya göre oranlı biraz küçük
          Padding(
            padding: const EdgeInsets.only(right: 12, top: 6, bottom: 6),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () async {
                  DmUnreadService.instance.refreshHasAnyUnread(force: true);
                  if (!mounted) return;
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const ConversationsPage(),
                    ),
                  );
                  await DmUnreadService.instance
                      .refreshHasAnyUnread(force: true);
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: FluxColors.textSecondary.withOpacity(0.35),
                      width: 1.5,
                    ),
                  ),
                  child: ValueListenableBuilder<bool>(
                    valueListenable:
                        DmUnreadService.instance.hasAnyUnreadNotifier,
                    builder: (context, hasUnread, _) {
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          const Icon(
                            CupertinoIcons.paperplane_fill,
                            size: 18,
                          ),
                          if (hasUnread)
                            Positioned(
                              right: -2,
                              top: -3,
                              child: Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0xFF5EE6FF),
                                      Color(0xFF00B2FF),
                                    ],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF5EE6FF)
                                          .withOpacity(0.6),
                                      blurRadius: 8,
                                      spreadRadius: 1,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            thickness: 1,
            color: FluxColors.textSecondary.withOpacity(0.25),
          ),
        ),
      ),
      body: FluxBackground(
        child: RefreshIndicator(
          onRefresh: () async {
            HapticService.instance.lightImpact(); // Refresh başladı
            await _fetchFeed(isRefresh: true);
            HapticService.instance.selectionClick(); // Refresh bitti
          },
          color: FluxColors.primaryAction,
          backgroundColor: FluxColors.surface,
          child: (!_filtersLoaded || (_isLoading && _posts.isEmpty))
              ? ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  itemCount: 5,
                  itemBuilder: (context, index) => const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: PostSkeleton(),
                  ),
                )
              : _error != null && _posts.isEmpty
                 ? SingleChildScrollView(
                     physics: const AlwaysScrollableScrollPhysics(),
                     child: SizedBox(
                       height: MediaQuery.of(context).size.height * 0.6,
                       child: Center(
                         child: Column(
                           mainAxisAlignment: MainAxisAlignment.center,
                           children: [
                             Icon(Icons.error_outline, color: FluxColors.error, size: 48),
                             const SizedBox(height: 16),
                             Padding(
                               padding: const EdgeInsets.symmetric(horizontal: 24),
                               child: SelectableText(
                                 _error!,
                                 textAlign: TextAlign.center,
                                 style: const TextStyle(
                                   color: FluxColors.error,
                                   fontSize: 14,
                                 ),
                               ),
                             ),
                             TextButton(
                               onPressed: () => _fetchFeed(isRefresh: true),
                               child: const Text('Tekrar Dene'),
                             ),
                           ],
                         ),
                       ),
                     ),
                   )
                 : ListView.builder(
                     controller: _scrollController,
                     physics: const AlwaysScrollableScrollPhysics(),
                     padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16).copyWith(bottom: 90),
                     itemCount: _posts.length + 1 + (_hasMore && _posts.isNotEmpty ? 1 : 0),
                     itemBuilder: (context, index) {
                       if (index == 0) {
                         return _buildFilterHeader();
                       }
                       if (index == _posts.length + 1) {
                         // Loading indicator at the bottom
                         return const Padding(
                           padding: EdgeInsets.symmetric(vertical: 24),
                           child: Center(
                             child: CircularProgressIndicator(
                               color: FluxColors.primaryAction,
                               strokeWidth: 2,
                             ),
                           ),
                         );
                       }
                       final p = _posts[index - 1]; // Shift index

                       final postId = p['id'] as String?;
                       final userProfile = p['profiles'] is Map
                           ? p['profiles'] as Map<String, dynamic>?
                           : null;
                       final rawName = (userProfile?['username'] ??
                           userProfile?['full_name'] ??
                           userProfile?['nickname']) as String?;
                       final username =
                           (rawName != null && rawName.trim().isNotEmpty)
                               ? rawName.trim()
                               : 'Kullanıcı';
                       return PostCard(
                         post: p,
                         currentUserId: supabase.auth.currentUser?.id,
                         nickname: username,
                         likeCount: _likeCount(p),
                         commentCount: _commentCount(p),
                         isLiked: _isLiked(p),
                         onLikeTap: () => _toggleLike(p),
                         onSaveChanged: widget.onLikeChanged,
                         onPostDeleted: _handlePostDeleted,
                         onCommentTap: postId == null
                             ? null
                             : () => showCommentsSheet(context,
                                 postId: postId, post: p),
                       );
                     },
                   ),
        ),
      ),
    );
  }

  Widget _buildFilterHeader() {
    // Filtrele chip'inde gösterilecek label
    final isCustomFilter = _activeFilter != null &&
        (_myCar == null ||
            _activeFilter!['model']['id'] != _myCar!['model']['id']);
    final filterChipLabel = isCustomFilter
        ? '${_activeFilter!['brand']['name']} ${_activeFilter!['model']['name']}'
        : 'Filtrele...';

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _buildFilterChip(
            label: 'Tümü',
            isSelected: _activeFilter == null,
            onTap: () {
              if (_activeFilter != null) {
                setState(() {
                  _activeFilter = null;
                });
                _fetchFeed(isRefresh: true);
              }
            },
          ),
          if (_myCar != null)
            _buildFilterChip(
              label: '${_myCar!['model']['name']}',
              isSelected: _activeFilter != null &&
                  _activeFilter!['model']['id'] == _myCar!['model']['id'],
              icon: Icons.garage_rounded,
              onTap: () {
                if (_activeFilter != _myCar) {
                  setState(() {
                    _activeFilter = _myCar;
                  });
                  _fetchFeed(isRefresh: true);
                }
              },
            ),
          _buildFilterChip(
            label: filterChipLabel,
            isSelected: isCustomFilter,
            icon: isCustomFilter
                ? Icons.directions_car_rounded
                : Icons.tune_rounded,
            onTap: _showFilterSelector,
            onClear: isCustomFilter
                ? () {
                    setState(() {
                      _activeFilter = null;
                    });
                    _fetchFeed(isRefresh: true);
                  }
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    IconData? icon,
    VoidCallback? onClear,
  }) {
    return GestureDetector(
      onTap: () {
        HapticService.instance.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        margin: const EdgeInsets.only(right: 8),
        padding: EdgeInsets.only(
          left: 12,
          right: onClear != null ? 4 : 14,
          top: 0,
          bottom: 0,
        ),
        decoration: BoxDecoration(
          gradient: null,
          color: isSelected ? const Color(0xFF224A90) : const Color(0xFF1A2535),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? Colors.transparent
                : Colors.white.withOpacity(0.14),
            width: 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFF00B2FF).withOpacity(0.30),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : [],
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: Colors.white),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w500,
                fontSize: 13,
                letterSpacing: 0.1,
              ),
            ),
            if (onClear != null) ...[
              const SizedBox(width: 4),
              GestureDetector(
                onTap: () {
                  HapticService.instance.lightImpact();
                  onClear();
                },
                child: Container(
                  width: 22,
                  height: 22,
                  margin: const EdgeInsets.only(left: 2),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.20),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 13,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showFilterSelector() async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const VehicleSelectorSheet(),
    );

    if (result != null && mounted) {
      setState(() {
        _activeFilter = result;
      });
      _fetchFeed(isRefresh: true);
    }
  }
}

/// Search delegate for post content. Only searches post descriptions (content).
class PostSearchDelegate extends SearchDelegate<void> {
  @override
  String get searchFieldLabel => 'Konu içinde ara...';

  @override
  TextStyle? get searchFieldStyle => TextStyle(
        color: FluxColors.textPrimary,
        fontSize: 16,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.3,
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
        iconTheme: IconThemeData(
          color: FluxColors.textPrimary,
          size: 24,
        ),
        titleTextStyle: theme.appBarTheme.titleTextStyle?.copyWith(
          color: FluxColors.textPrimary,
          fontWeight: FontWeight.w500,
          fontSize: 18,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: FluxColors.surface.withOpacity(0.85),
        hintStyle: TextStyle(
          color: FluxColors.textSecondary.withOpacity(0.95),
          fontSize: 15,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.4,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: FluxColors.textSecondary.withOpacity(0.2),
            width: 1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: FluxColors.primaryAction,
            width: 1.5,
          ),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      ),
    );
  }

  @override
  List<Widget> buildActions(BuildContext context) {
    return [
      if (query.isNotEmpty)
        IconButton(
          icon: const Icon(Icons.clear_rounded),
          onPressed: () => query = '',
          style: IconButton.styleFrom(
            foregroundColor: FluxColors.textSecondary,
          ),
        ),
    ];
  }

  @override
  Widget buildLeading(BuildContext context) {
    return FluxPillBackButton(onPressed: () => close(context, null));
  }

  Widget _wrapWithBackground(Widget child) {
    return FluxBackground(child: child);
  }

  @override
  Widget buildResults(BuildContext context) {
    if (query.trim().isEmpty) {
      return _wrapWithBackground(
        Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              'Aramak için bir kelime yazın.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: FluxColors.textSecondary.withOpacity(0.9),
                fontSize: 15,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ),
      );
    }
    return _wrapWithBackground(_SearchResultsView(query: query));
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    if (query.trim().isEmpty) {
      return _wrapWithBackground(
        Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.search_rounded,
                  size: 48,
                  color: FluxColors.textSecondary.withOpacity(0.4),
                ),
                const SizedBox(height: 16),
                Text(
                  'Konu başlığı veya metninde aramak için yazmaya başlayın.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: FluxColors.textSecondary.withOpacity(0.9),
                    height: 1.4,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return _wrapWithBackground(_SearchResultsView(query: query));
  }
}

/// Displays search results using same PostCard as main feed. Refetches after like.
class _SearchResultsView extends StatefulWidget {
  final String query;

  const _SearchResultsView({required this.query});

  @override
  State<_SearchResultsView> createState() => _SearchResultsViewState();
}

class _SearchResultsViewState extends State<_SearchResultsView> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _searchPostsByContent(widget.query);
  }

  @override
  void didUpdateWidget(covariant _SearchResultsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) {
      _future = _searchPostsByContent(widget.query);
    }
  }

  Future<void> _toggleLike(Map<String, dynamic> post) async {
    final postId = post['id'] as String?;
    if (postId == null) return;
    final user = supabase.auth.currentUser;
    if (user == null) return;

    final isLiked = post['_is_liked'] as bool? ?? false;
    try {
      if (isLiked) {
        await supabase
            .from('likes')
            .delete()
            .eq('post_id', postId)
            .eq('user_id', user.id);
      } else {
        await supabase.from('likes').insert({
          'post_id': postId,
          'profile_id': user.id,
        });
      }
      if (mounted) {
        setState(() {
          _future = _searchPostsByContent(widget.query);
        });
      }
    } catch (_) {}
  }

  void _handlePostDeleted(String _) {
    if (!mounted) return;
    setState(() {
      _future = _searchPostsByContent(widget.query);
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: SpinningFluxLogo());
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                snapshot.error.toString(),
                textAlign: TextAlign.center,
                style: const TextStyle(color: FluxColors.error, fontSize: 14),
              ),
            ),
          );
        }
        final list = snapshot.data ?? [];
        if (list.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Bu konuda bir paylaşım bulunamadı.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: FluxColors.textSecondary,
                  fontSize: 16,
                ),
              ),
            ),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          itemCount: list.length,
          itemBuilder: (context, index) {
            final p = list[index];
            final postId = p['id'] as String?;
            final profile = p['profiles'] is Map
                ? p['profiles'] as Map<String, dynamic>?
                : null;
            final rawAuthorName = profile?['nickname'] as String? ??
                profile?['username'] as String? ??
                profile?['full_name'] as String?;
            final authorName =
                FluxColors.sanitizeDisplayName(rawAuthorName) ?? 'Kullanıcı';
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: PostCard(
                post: p,
                currentUserId: supabase.auth.currentUser?.id,
                nickname: authorName,
                likeCount: _safeInt(p['_like_count']),
                commentCount: _safeInt(p['_comment_count']),
                isLiked: p['_is_liked'] as bool? ?? false,
                onLikeTap: () => _toggleLike(p),
                onSaveChanged: () {
                  setState(() {
                    _future = _searchPostsByContent(widget.query);
                  });
                },
                onPostDeleted: _handlePostDeleted,
                onCommentTap: postId == null
                    ? null
                    : () => showCommentsSheet(context, postId: postId, post: p),
              ),
            );
          },
        );
      },
    );
  }
}

/// Skeleton placeholder for a post card while feed is loading. Dark theme shimmer.
class PostSkeleton extends StatelessWidget {
  const PostSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final baseColor = Colors.grey[900]!;
    final highlightColor = Colors.grey[800]!;
    final placeholderColor = Colors.grey[850]!;
    return Shimmer.fromColors(
      baseColor: baseColor,
      highlightColor: highlightColor,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: placeholderColor,
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 14,
                        width: 120,
                        decoration: BoxDecoration(
                          color: placeholderColor,
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        height: 12,
                        width: 80,
                        decoration: BoxDecoration(
                          color: placeholderColor,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              height: 14,
              width: double.infinity,
              decoration: BoxDecoration(
                color: placeholderColor,
                borderRadius: BorderRadius.circular(7),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              height: 14,
              width: 200,
              decoration: BoxDecoration(
                color: placeholderColor,
                borderRadius: BorderRadius.circular(7),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              height: 180,
              width: double.infinity,
              decoration: BoxDecoration(
                color: placeholderColor,
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  height: 24,
                  width: 64,
                  decoration: BoxDecoration(
                    color: placeholderColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                const SizedBox(width: 16),
                Container(
                  height: 24,
                  width: 64,
                  decoration: BoxDecoration(
                    color: placeholderColor,
                    borderRadius: BorderRadius.circular(12),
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
