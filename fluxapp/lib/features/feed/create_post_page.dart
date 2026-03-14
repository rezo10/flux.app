import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import '../../supabase_client.dart';
import '../../services/haptic_service.dart';
import '../../theme.dart';
import '../../widgets/flux_background.dart';
import '../../widgets/spinning_flux_logo.dart';
// Web'de Image.file patlamasın diye koşullu import kullan.
import 'create_post_image_preview_stub.dart'
    if (dart.library.io) 'create_post_image_preview_io.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'vehicle_selector_sheet.dart';

/// Max raw file size allowed before compression (bytes). 10 MB.
const int _maxRawFileSizeBytes = 10 * 1024 * 1024;

/// After compression target: max width/height in pixels.
const int _maxImageDimension = 1200;

/// JPEG quality after compression (0-100).
const int _jpegQuality = 75;

/// Compresses [rawBytes] to JPEG, scaling down to [_maxImageDimension].
/// Returns compressed bytes. Runs on an isolate via [compute] for UI smoothness.
Future<Uint8List> _compressImage(Uint8List rawBytes) async {
  return compute(_compressImageIsolate, rawBytes);
}

Uint8List _compressImageIsolate(Uint8List rawBytes) {
  final decoded = img.decodeImage(rawBytes);
  if (decoded == null) return rawBytes;

  img.Image resized;
  if (decoded.width > _maxImageDimension || decoded.height > _maxImageDimension) {
    resized = img.copyResize(
      decoded,
      width: decoded.width > decoded.height ? _maxImageDimension : -1,
      height: decoded.height >= decoded.width ? _maxImageDimension : -1,
    );
  } else {
    resized = decoded;
  }

  return Uint8List.fromList(img.encodeJpg(resized, quality: _jpegQuality));
}

const String _postImagesBucket = 'post_images';
const int _dailyTopicLimit = 3;

/// Create post: text only. [onClose] ve [onPostCreated] verilirse sekme içinde açılır; yoksa Navigator.push ile açılır.
class CreatePostPage extends StatefulWidget {
  final VoidCallback? onClose;
  final VoidCallback? onPostCreated;

  const CreatePostPage({super.key, this.onClose, this.onPostCreated});

  @override
  State<CreatePostPage> createState() => _CreatePostPageState();
}

class _CreatePostPageState extends State<CreatePostPage> {
  final _titleController = TextEditingController();
  final _captionController = TextEditingController();
  bool _isSharing = false;
  final ImagePicker _imagePicker = ImagePicker();
  XFile? _pickedImage;
  Map<String, dynamic>? _selectedVehicle;
  int _remainingTopics = _dailyTopicLimit;
  bool _isQuotaLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDailyQuota();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _captionController.dispose();
    super.dispose();
  }

  ({DateTime startUtc, DateTime endUtc}) _todayBoundsUtc() {
    final nowLocal = DateTime.now();
    final startLocal = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);
    final endLocal = startLocal.add(const Duration(days: 1));
    return (startUtc: startLocal.toUtc(), endUtc: endLocal.toUtc());
  }

  Future<int> _countTodayTopics(String userId) async {
    final bounds = _todayBoundsUtc();
    final res = await supabase
        .from('posts')
        .select('id')
        .eq('user_id', userId)
        .gte('created_at', bounds.startUtc.toIso8601String())
        .lt('created_at', bounds.endUtc.toIso8601String());
    return (res as List).length;
  }

  Future<void> _loadDailyQuota() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (!mounted) return;
      setState(() {
        _remainingTopics = _dailyTopicLimit;
        _isQuotaLoading = false;
      });
      return;
    }
    try {
      final count = await _countTodayTopics(user.id);
      if (!mounted) return;
      setState(() {
        _remainingTopics = (_dailyTopicLimit - count).clamp(0, _dailyTopicLimit);
        _isQuotaLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isQuotaLoading = false);
    }
  }

  Future<void> _pickImage() async {
    // Seçerken ön sıkıştırma yok — ham dosyayı al, yükleme sırasında sıkıştır.
    final file = await _imagePicker.pickImage(
      source: ImageSource.gallery,
    );
    if (!mounted) return;
    if (file != null) {
      // Dosya boyutu kontrolü: _maxRawFileSizeBytes'tan büyük görseller reddedilir.
      final bytes = await file.readAsBytes();
      if (bytes.length > _maxRawFileSizeBytes) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Fotoğraf 10 MB\'dan büyük olamaz. Lütfen başka bir fotoğraf seç.'),
            duration: Duration(seconds: 3),
          ),
        );
        return;
      }
      HapticService.instance.selectionClick();
      setState(() => _pickedImage = file);
    }
  }

  Future<void> _pickVehicle() async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const VehicleSelectorSheet(),
    );
    if (result != null && mounted) {
      setState(() => _selectedVehicle = result);
    }
  }

  Future<void> _share() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Paylaşmak için giriş yapmalısın.')),
      );
      return;
    }

    final body = _captionController.text.trim();
    final hasText = body.isNotEmpty;
    final hasImage = _pickedImage != null;
    if (!hasText && !hasImage) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bir metin yaz veya bir fotoğraf ekle.')),
      );
      return;
    }
    // Auto-generate title from caption (first 80 chars)
    final title = body.isEmpty 
        ? (hasImage ? 'Fotoğraf' : 'Tartışma') 
        : (body.length > 80 ? '${body.substring(0, 77)}...' : body);

    try {
      final count = await _countTodayTopics(user.id);
      final remaining = (_dailyTopicLimit - count).clamp(0, _dailyTopicLimit);
      if (mounted) {
        setState(() => _remainingTopics = remaining);
      }
      if (remaining <= 0) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Bugünkü tartışma hakkın doldu. Yarın tekrar deneyebilirsin.'),
          ),
        );
        return;
      }
    } catch (_) {
      // Quota check fails closed: allow flow to continue for better UX.
    }

    setState(() => _isSharing = true);

    try {
      String? imageUrl;
      if (_pickedImage != null) {
        final rawBytes = await _pickedImage!.readAsBytes();
        if (rawBytes.isNotEmpty) {
          // Client-side sıkıştırma — isolate'te çalışır, UI donmaz.
          final compressedBytes = await _compressImage(rawBytes);
          // Her zaman JPEG olarak kaydet (sıkıştırma sonrası).
          const storageExt = 'jpg';
          final storagePath =
              '${user.id}/${DateTime.now().millisecondsSinceEpoch}.$storageExt';
          await supabase.storage
              .from(_postImagesBucket)
              .uploadBinary(storagePath, compressedBytes);
          imageUrl =
              supabase.storage.from(_postImagesBucket).getPublicUrl(storagePath);
        }
      }

      // RPC create_forum_topic returns the new post's UUID
      final rpcResult = await supabase.rpc(
        'create_forum_topic',
        params: {
          'p_title': title,
          'p_body': body.isEmpty ? null : body,
          'p_image_url': imageUrl,
          'p_daily_limit': _dailyTopicLimit,
        },
      );

      debugPrint('🔵 RPC result type: ${rpcResult.runtimeType}');
      debugPrint('🔵 RPC result value: $rpcResult');

      // RPC UUID'yi direkt kullan — "son post" aramak güvensiz
      final newPostId = rpcResult?.toString();
      debugPrint('🔵 newPostId: $newPostId');
      debugPrint('🔵 selectedVehicle: $_selectedVehicle');

      if (_selectedVehicle != null && newPostId != null && newPostId.isNotEmpty) {
        try {
          final vehicleData = {
            'trip_data': {
              'vehicle_info': {
                'brand_name': _selectedVehicle!['brand']['name'],
                'model_name': _selectedVehicle!['model']['name'],
                'car_model_id': _selectedVehicle!['model']['id'],
                'brand_id': _selectedVehicle!['brand']['id'],
                'logo_url': _selectedVehicle!['brand']['logo_url'],
              }
            }
          };
          debugPrint('🔵 Updating trip_data for post $newPostId: $vehicleData');
          final updateRes = await supabase
              .from('posts')
              .update(vehicleData)
              .eq('id', newPostId)
              .select('id, trip_data');
          debugPrint('✅ trip_data update result: $updateRes');
        } catch (e) {
          debugPrint('❌ Vehicle info save error: $e');
        }
      } else {
        debugPrint('⚠️ Skipping trip_data update — vehicle=$_selectedVehicle, postId=$newPostId');
      }

      if (!mounted) return;
      _titleController.clear();
      _captionController.clear();
      setState(() {
        _pickedImage = null;
      });
      await _loadDailyQuota();
      if (!mounted) return;
      HapticService.instance.success(); // Başarıyla paylaşıldı!
      widget.onPostCreated?.call();
      if (widget.onClose != null) {
        // Paylaşım sonrası sekme geçişini MainScaffold (onPostCreated) yapar.
      } else {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString();
      if (raw.contains('DAILY_TOPIC_LIMIT_REACHED')) {
        HapticService.instance.error(); // Quota doldu hatası
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Bugünkü tartışma hakkın doldu. Yarın tekrar deneyebilirsin.'),
          ),
        );
        return;
      }
      if (raw.contains('TITLE_REQUIRED')) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tartışma için başlık zorunlu.')),
        );
        return;
      }
      if (raw.contains('SocketException') ||
          raw.contains('Network is unreachable') ||
          raw.contains('Failed host lookup') ||
          raw.contains('Connection refused')) {
        HapticService.instance.error();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('İnternet bağlantısı yok. Lütfen kontrol edin.')),
        );
        return;
      }
      HapticService.instance.error(); // Paylaşım hatası
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tartışma yayınlanamadı: $e')),
      );
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () {
            if (widget.onClose != null) {
              widget.onClose!();
            } else {
              Navigator.of(context).pop();
            }
          },
        ),
        title: const Text('Yeni Tartışma'),
      ),
      body: FluxBackground(
        child: SafeArea(
            child: Padding(
            padding: const EdgeInsets.only(top: kToolbarHeight),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildForumHeaderCard(),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _captionController,
                    maxLength: 1500,
                    buildCounter: (_, {required currentLength, required isFocused, maxLength}) =>
                        const SizedBox.shrink(),
                    maxLines: null,
                    minLines: 4,
                    keyboardType: TextInputType.multiline,
                    style: const TextStyle(
                      color: FluxColors.textPrimary,
                      fontSize: 16,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Detayları yaz... Sorun, deneyim veya çözüm önerin nedir?',
                      hintStyle: TextStyle(
                        color: FluxColors.textSecondary.withOpacity(0.85),
                        fontWeight: FontWeight.w400,
                        letterSpacing: 0.2,
                      ),
                      filled: true,
                      fillColor: FluxColors.surface.withOpacity(0.8),
                      border: InputBorder.none,
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Üstte premium görünen fotoğraf kutusu
                  _buildImageCard(context),
                  const SizedBox(height: 12),
                  // Araç Seçimi
                  _buildVehicleCard(),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _isSharing ? null : _share,
                    style: FilledButton.styleFrom(
                      backgroundColor: FluxColors.primaryAction,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _isSharing
                        ? const SizedBox(
                            height: 24,
                            width: 24,
                            child: SpinningFluxLogo(size: 24),
                          )
                        : const Text('Tartışmayı Yayınla'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildImageCard(BuildContext context) {
    final hasImage = _pickedImage != null;
    return GestureDetector(
      onTap: _isSharing ? null : _pickImage,
      child: SizedBox(
        height: 130, // Reduced from aspect ratio 1.0 to a fixed small height
        child: Container(
          decoration: BoxDecoration(
            // Metin kutusuyla aynı renk ve hissiyat
            color: FluxColors.surface.withOpacity(0.8),
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: hasImage
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    buildPostImagePreview(_pickedImage!.path),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: GestureDetector(
                        onTap: _isSharing
                            ? null
                            : () {
                                HapticService.instance.lightImpact();
                                setState(() => _pickedImage = null);
                              },
                        child: Container(
                          decoration: const BoxDecoration(
                            color: Colors.black54,
                            shape: BoxShape.circle,
                          ),
                          padding: const EdgeInsets.all(4),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(
                        Icons.add_photo_alternate_rounded,
                        size: 36,
                        color: Colors.white70,
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Fotoğraf Ekle (Opsiyonel)',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }



  Widget _buildVehicleCard() {
    final hasVehicle = _selectedVehicle != null;
    final brandName = hasVehicle ? _selectedVehicle!['brand']['name'] as String? : null;
    final modelName = hasVehicle ? _selectedVehicle!['model']['name'] as String? : null;
    final logoUrl = hasVehicle ? _selectedVehicle!['brand']['logo_url'] as String? : null;

    return GestureDetector(
      onTap: _isSharing ? null : _pickVehicle,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: FluxColors.surface.withOpacity(0.8),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: hasVehicle
                ? FluxColors.primaryAction.withOpacity(0.35)
                : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            // ── Premium yuvarlak marka logosu ────────────────────────────────
            _buildVehicleLogo(logoUrl: logoUrl, hasVehicle: hasVehicle, brandName: brandName ?? ''),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hasVehicle ? '${brandName ?? ''} ${modelName ?? ''}' : 'İlgili Araç Ekle',
                    style: TextStyle(
                      color: hasVehicle ? FluxColors.textPrimary : FluxColors.textSecondary,
                      fontWeight: hasVehicle ? FontWeight.w500 : FontWeight.w500,
                      fontSize: 15,
                    ),
                  ),
                  if (!hasVehicle)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        'Bu tartışma hangi araçla ilgili?',
                        style: TextStyle(
                          color: FluxColors.textSecondary.withOpacity(0.7),
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (hasVehicle)
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 20, color: FluxColors.textSecondary),
                onPressed: () => setState(() => _selectedVehicle = null),
              )
            else
              const Icon(Icons.add_circle_outline_rounded, color: FluxColors.primaryAction),
          ],
        ),
      ),
    );
  }

  /// Marka logosu — topluluk sohbet AppBar'ı ile aynı stil: sade koyu daire
  Widget _buildVehicleLogo({
    required String? logoUrl,
    required bool hasVehicle,
    required String brandName,
  }) {
    const size = 44.0;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: FluxColors.background,
        border: Border.all(
          color: Colors.white.withOpacity(0.12),
          width: 1,
        ),
      ),
      child: ClipOval(
        child: hasVehicle && logoUrl != null && logoUrl.isNotEmpty
            ? CachedNetworkImage(
                imageUrl: logoUrl,
                fit: BoxFit.cover,
                placeholder: (_, __) => const Center(child: SpinningFluxLogo(size: 16)),
                errorWidget: (_, __, ___) => const Icon(
                  Icons.directions_car_rounded,
                  size: 22,
                  color: FluxColors.textSecondary,
                ),
              )
            : const Icon(
                Icons.directions_car_filled_rounded,
                size: 22,
                color: FluxColors.textSecondary,
              ),
      ),
    );
  }

  Widget _buildForumHeaderCard() {
    final remainingText = _isQuotaLoading
        ? 'Kalan hak hesaplanıyor...'
        : 'Bugün kalan tartışma hakkın: $_remainingTopics/$_dailyTopicLimit';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            FluxColors.chatAccent.withOpacity(0.16),
            FluxColors.primaryAction.withOpacity(0.08),
          ],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withOpacity(0.08),
            ),
            child: const Icon(Icons.forum_rounded, size: 18, color: Colors.white),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Forum Modu',
                  style: TextStyle(
                    color: FluxColors.textPrimary,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  remainingText,
                  style: TextStyle(
                    color: FluxColors.textSecondary.withOpacity(0.95),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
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
