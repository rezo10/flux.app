import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

import '../../supabase_client.dart';
import '../../theme.dart';
import '../../services/haptic_service.dart';
import '../../widgets/flux_default_avatar.dart';
import '../../widgets/spinning_flux_logo.dart';

/// Supabase Storage bucket name for profile photos (must match exactly: 'profiles', lowercase).
const String _profilesBucket = 'profiles';

/// Bottom sheet to edit profile: avatar and display name (read-only). Username is read-only.
/// Returns true if saved successfully so caller can refresh.
Future<bool?> showEditProfileSheet(
  BuildContext context, {
  required String userId,
  required Map<String, dynamic>? profile,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => _EditProfileSheetContent(
      userId: userId,
      profile: profile,
    ),
  );
}

class _EditProfileSheetContent extends StatefulWidget {
  final String userId;
  final Map<String, dynamic>? profile;

  const _EditProfileSheetContent({
    required this.userId,
    required this.profile,
  });

  @override
  State<_EditProfileSheetContent> createState() =>
      _EditProfileSheetContentState();
}

class _EditProfileSheetContentState extends State<_EditProfileSheetContent> {
  late final TextEditingController _usernameDisplayController;
  late final TextEditingController _bioController;

  XFile? _pickedImage;
  Uint8List? _selectedImageBytes;
  bool _saving = false;
  String? _error;

  final ImagePicker _picker = ImagePicker();

  static String _displayUsername(Map<String, dynamic>? profile) {
    final nickname = profile?['nickname'] as String?;
    if (nickname != null && nickname.toString().trim().isNotEmpty)
      return nickname.toString().trim();
    final raw = profile?['username'] as String? ?? '';
    final username = raw.startsWith('@') ? raw.substring(1) : raw;
    if (username.trim().isNotEmpty) return username.trim();
    final fullName = profile?['full_name'] as String?;
    if (fullName != null && fullName.toString().trim().isNotEmpty)
      return fullName.toString().trim();
    return 'Kullanıcı';
  }

  @override
  void initState() {
    super.initState();
    _usernameDisplayController = TextEditingController(
      text: _displayUsername(widget.profile),
    );
    _bioController = TextEditingController(
      text: widget.profile?['bio'] as String? ?? '',
    );
  }

  @override
  void dispose() {
    _usernameDisplayController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
    );
    if (file == null || !mounted) return;

    final sourcePath = file.path;
    if (sourcePath.isEmpty) {
      final bytes = await file.readAsBytes();
      if (mounted) {
        setState(() {
          _pickedImage = file;
          _selectedImageBytes = bytes;
        });
      }
      return;
    }

    final uiSettings = <PlatformUiSettings>[
      AndroidUiSettings(
        toolbarTitle: 'Fotoğrafı Düzenle',
        toolbarColor: FluxColors.surfaceElevated,
        toolbarWidgetColor: FluxColors.amberDark,
        activeControlsWidgetColor: FluxColors.amberDark,
        backgroundColor: FluxColors.background,
        initAspectRatio: CropAspectRatioPreset.square,
        lockAspectRatio: true,
      ),
      IOSUiSettings(
        title: 'Fotoğrafı Düzenle',
        cancelButtonTitle: 'İptal',
        doneButtonTitle: 'Kırp',
        aspectRatioPresets: [CropAspectRatioPreset.square],
        aspectRatioLockEnabled: true,
      ),
      if (kIsWeb)
        WebUiSettings(
          context: context,
          presentStyle: WebPresentStyle.dialog,
          size: const CropperSize(width: 300, height: 300),
          initialAspectRatio: 1,
        ),
    ];

    final croppedFile = await ImageCropper().cropImage(
      sourcePath: sourcePath,
      maxWidth: 512,
      maxHeight: 512,
      aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
      uiSettings: uiSettings,
    );

    if (croppedFile != null && mounted) {
      final bytes = await croppedFile.readAsBytes();
      if (mounted) {
        HapticService.instance.selectionClick(); // Fotoğraf kırpıldı ve seçildi
        setState(() {
          _pickedImage = file;
          _selectedImageBytes = bytes;
        });
      }
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      String? avatarUrl = widget.profile?['avatar_url'] as String?;

      if (_selectedImageBytes != null && _pickedImage != null) {
        final bytes = _selectedImageBytes!;
        final name = _pickedImage!.name;
        final extRaw =
            name.contains('.') ? name.split('.').last.toLowerCase() : 'jpg';
        final safeExt = (extRaw == 'jpg' || extRaw == 'jpeg' || extRaw.isEmpty)
            ? 'jpg'
            : (extRaw.length > 4 ? 'jpg' : extRaw);
        final path =
            '${widget.userId}/${DateTime.now().millisecondsSinceEpoch}.$safeExt';

        await supabase.storage.from(_profilesBucket).uploadBinary(
              path,
              bytes,
            );
        avatarUrl = supabase.storage.from(_profilesBucket).getPublicUrl(path);
      }

      await supabase.from('profiles').update({
        'avatar_url': avatarUrl,
        'bio': _bioController.text.trim().isEmpty
            ? null
            : _bioController.text.trim(),
      }).eq('id', widget.userId);

      if (!mounted) return;
      HapticService.instance.success(); // Profil güncellendi
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        HapticService.instance.error(); // Profil güncelleme hatası
        setState(() {
          _error = e.toString();
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUrl = widget.profile?['avatar_url'] as String?;
    final hasNewImage = _selectedImageBytes != null;
    final url = hasNewImage ? null : currentUrl;
    final hasValidUrl = url != null && url.isNotEmpty;

    return Container(
      decoration: const BoxDecoration(
        color: FluxColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).padding.bottom + 20,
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
              'Profili Düzenle',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: FluxColors.textPrimary,
              ),
            ),
            const SizedBox(height: 24),
            // Avatar + Change photo
            Center(
              child: GestureDetector(
                onTap: _saving ? null : _pickPhoto,
                child: Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    hasNewImage
                        ? CircleAvatar(
                            radius: 48,
                            backgroundColor: Colors.grey[800],
                            backgroundImage: MemoryImage(_selectedImageBytes!),
                            onBackgroundImageError: (_, __) {},
                          )
                        : hasValidUrl
                            ? CircleAvatar(
                                radius: 48,
                                backgroundColor: Colors.grey[800],
                                backgroundImage:
                                    CachedNetworkImageProvider(url),
                                onBackgroundImageError: (_, __) {},
                              )
                            : FluxDefaultAvatar(
                                radius: 48,
                                accentColor:
                                    FluxColors.accentForUserId(widget.userId),
                              ),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: FluxColors.primaryAction,
                        shape: BoxShape.circle,
                        border: Border.all(color: FluxColors.surface, width: 2),
                      ),
                      child: const Icon(Icons.camera_alt,
                          size: 20, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                onPressed: _saving ? null : _pickPhoto,
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                label: const Text('Profil fotoğrafını değiştir'),
                style: TextButton.styleFrom(
                  foregroundColor: FluxColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 20),
            const SizedBox(height: 20),
            // Biyografi
            Text(
              'Biyografi',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: FluxColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _bioController,
              maxLines: 3,
              maxLength: 160,
              style:
                  const TextStyle(color: FluxColors.textPrimary, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Kendinizi kısaca tanıtın...',
                hintStyle:
                    TextStyle(color: FluxColors.textSecondary.withOpacity(0.5)),
                filled: true,
                fillColor: FluxColors.surface.withOpacity(0.6),
                counterStyle: TextStyle(
                    color: FluxColors.textSecondary.withOpacity(0.5),
                    fontSize: 11),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                      color: FluxColors.textSecondary.withOpacity(0.2)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                      color: FluxColors.primaryAction.withOpacity(0.6)),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
            ),
            // Kullanıcı Adı (değiştirilemez — kilitli)
            Text(
              'Kullanıcı Adı',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: FluxColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              readOnly: true,
              controller: _usernameDisplayController,
              decoration: InputDecoration(
                prefixIcon: Icon(
                  Icons.lock_outline,
                  size: 20,
                  color: FluxColors.textSecondary,
                ),
                filled: true,
                fillColor: FluxColors.surface.withOpacity(0.6),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                      color: FluxColors.textSecondary.withOpacity(0.2)),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
              style: const TextStyle(
                color: FluxColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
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
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: FluxColors.primaryAction,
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
                  : const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }
}
