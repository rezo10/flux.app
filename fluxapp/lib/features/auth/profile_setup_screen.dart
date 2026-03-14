import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../supabase_client.dart';
import '../../theme.dart';
import '../../widgets/flux_background.dart';
import '../../widgets/flux_default_avatar.dart';
import '../../widgets/spinning_flux_logo.dart';
import '../home/main_scaffold.dart';

class ProfileSetupScreen extends StatefulWidget {
  final String userId;

  const ProfileSetupScreen({super.key, required this.userId});

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _displayNameController = TextEditingController();
  XFile? _pickedImage;
  bool _isSaving = false;
  String? _error;

  final ImagePicker _picker = ImagePicker();

  @override
  void dispose() {
    _usernameController.dispose();
    _displayNameController.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
    );
    if (file != null) {
      setState(() => _pickedImage = file);
    }
  }

  Future<void> _completeSetup() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final username = _usernameController.text.trim();
      final displayName = _displayNameController.text.trim();

      String? avatarUrl;

      // Avatar yükleme — kullanıcı fotoğraf seçtiyse Supabase Storage'a yükle
      if (_pickedImage != null) {
        try {
          final bytes = await _pickedImage!.readAsBytes();
          final fileExt = _pickedImage!.name.split('.').last.toLowerCase();
          final fileName = '${widget.userId}/avatar.$fileExt';

          await supabase.storage.from('avatars').uploadBinary(
                fileName,
                bytes,
                fileOptions: FileOptions(
                  contentType: 'image/$fileExt',
                  upsert: true,
                ),
              );

          avatarUrl = supabase.storage.from('avatars').getPublicUrl(fileName);
        } catch (uploadErr) {
          debugPrint('Avatar yükleme hatası (atlanıyor): $uploadErr');
          // Avatar yüklenemezse devam et, profil yine de oluşturulsun
        }
      }

      await supabase.from('profiles').upsert({
        'id': widget.userId,
        'nickname': displayName,
        'username': username,
        if (avatarUrl != null) 'avatar_url': avatarUrl,
      });

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const MainScaffold()),
        (route) => false,
      );
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profilini Tamamla'),
      ),
      body: FluxBackground(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 12),
                _AvatarPicker(
                  userId: widget.userId,
                  image: _pickedImage,
                  onTap: _pickAvatar,
                ),
                const SizedBox(height: 16),
                Text(
                  'Toplulukta nasıl görünmek istersin?',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Benzersiz bir kullanıcı adı ve görünen isim belirle.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: FluxColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 24),
                Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _usernameController,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Kullanıcı Adı',
                          helperText: 'Benzersiz olmalı (ör. flux_driver)',
                        ),
                        validator: (value) {
                          final v = value?.trim() ?? '';
                          if (v.isEmpty) {
                            return 'Kullanıcı adı gerekli';
                          }
                          if (v.length < 3) {
                            return 'En az 3 karakter olmalı';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _displayNameController,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(
                          labelText: 'Görünen İsim',
                        ),
                        validator: (value) {
                          final v = value?.trim() ?? '';
                          if (v.isEmpty) {
                            return 'Görünen isim gerekli';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12.0),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontSize: 13,
                      ),
                    ),
                  ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _isSaving ? null : _completeSetup,
                    style: FilledButton.styleFrom(
                      backgroundColor: FluxColors.neonGreen,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: SpinningFluxLogo(size: 24),
                          )
                        : const Text(
                            'Kurulumu Tamamla',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.9,
                            ),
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

class _AvatarPicker extends StatelessWidget {
  final String userId;
  final XFile? image;
  final VoidCallback onTap;

  const _AvatarPicker({
    required this.userId,
    required this.image,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    ImageProvider? avatarImage;
    if (image != null) {
      if (kIsWeb) {
        avatarImage = NetworkImage(image!.path);
      } else {
        avatarImage = FileImage(File(image!.path));
      }
    }

    return GestureDetector(
      onTap: onTap,
      child: Stack(
        children: [
          image != null
              ? CircleAvatar(
                  radius: 44,
                  backgroundColor: FluxColors.surface,
                  backgroundImage: avatarImage,
                )
              : FluxDefaultAvatar(
                  radius: 44,
                  accentColor: FluxColors.accentForUserId(userId),
                ),
          Positioned(
            bottom: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: const BoxDecoration(
                color: FluxColors.surfaceElevated,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.camera_alt,
                size: 16,
                color: FluxColors.neonGreen,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

