import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../supabase_client.dart';
import '../../theme.dart';

/// Categories for app feedback.
const List<String> _feedbackCategories = ['Öneri', 'Hata Bildirimi', 'Diğer'];

const String _feedbackImagesBucket = 'feedback_images';

/// Dialog for sending feedback/suggestions to the team. Inserts into Supabase `app_feedback`.
class FeedbackDialog extends StatefulWidget {
  const FeedbackDialog({super.key});

  @override
  State<FeedbackDialog> createState() => _FeedbackDialogState();
}

class _FeedbackDialogState extends State<FeedbackDialog> {
  String _category = _feedbackCategories.first;
  final TextEditingController _messageController = TextEditingController();
  Uint8List? _imageBytes;
  bool _sending = false;
  final ImagePicker _imagePicker = ImagePicker();

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final xFile = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (xFile == null || !mounted) return;
      final bytes = await xFile.readAsBytes();
      if (mounted) setState(() => _imageBytes = bytes);
    } catch (_) {}
  }

  void _clearImage() {
    setState(() => _imageBytes = null);
  }

  Future<void> _send() async {
    final message = _messageController.text.trim();
    if (message.isEmpty) return;

    final user = supabase.auth.currentUser;
    if (user == null) return;

    setState(() => _sending = true);
    try {
      String? imageUrl;
      if (_imageBytes != null && _imageBytes!.isNotEmpty) {
        final path = '${user.id}/${DateTime.now().millisecondsSinceEpoch}.jpg';
        await supabase.storage
            .from(_feedbackImagesBucket)
            .uploadBinary(path, _imageBytes!);
        imageUrl = supabase.storage.from(_feedbackImagesBucket).getPublicUrl(path);
      }
      await supabase.from('app_feedback').insert({
        'profile_id': user.id,
        'message': message,
        'category': _category,
        if (imageUrl != null) 'image_url': imageUrl,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Teşekkürler! Mesajınız iletildi')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gönderilemedi: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: FluxColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        'Görüşleriniz Bizim İçin Değerli',
        style: TextStyle(
          color: FluxColors.textPrimary,
          fontWeight: FontWeight.w500,
          fontSize: 18,
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Kategori',
              style: TextStyle(
                color: FluxColors.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: FluxColors.surfaceElevated.withOpacity(0.6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: FluxColors.textSecondary.withOpacity(0.3)),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _category,
                  isExpanded: true,
                  dropdownColor: FluxColors.surfaceElevated,
                  style: const TextStyle(color: FluxColors.textPrimary, fontSize: 15),
                  items: _feedbackCategories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) => setState(() => _category = v ?? _category),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Mesajınız',
              style: TextStyle(
                color: FluxColors.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _messageController,
              maxLines: 4,
              style: const TextStyle(color: FluxColors.textPrimary, fontSize: 15),
              decoration: InputDecoration(
                hintText: 'Görüş veya önerinizi yazın...',
                hintStyle: TextStyle(color: FluxColors.textSecondary.withOpacity(0.7)),
                filled: true,
                fillColor: FluxColors.surfaceElevated.withOpacity(0.6),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: FluxColors.textSecondary.withOpacity(0.3)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: FluxColors.textSecondary.withOpacity(0.3)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: FluxColors.primaryAction, width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                IconButton(
                  onPressed: _sending ? null : _pickImage,
                  icon: Icon(
                    Icons.add_photo_alternate,
                    color: _sending ? FluxColors.textSecondary.withOpacity(0.5) : FluxColors.primaryAction,
                    size: 28,
                  ),
                  tooltip: 'Fotoğraf ekle',
                ),
                if (_imageBytes != null && _imageBytes!.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(
                      _imageBytes!,
                      width: 56,
                      height: 56,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: _sending ? null : _clearImage,
                    icon: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: FluxColors.surfaceElevated,
                        shape: BoxShape.circle,
                        border: Border.all(color: FluxColors.textSecondary.withOpacity(0.5)),
                      ),
                      child: const Text('✕', style: TextStyle(color: FluxColors.textPrimary, fontSize: 14)),
                    ),
                    tooltip: 'Kaldır',
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: Text('İptal', style: TextStyle(color: FluxColors.textSecondary)),
        ),
        FilledButton(
          onPressed: _sending ? null : _send,
          style: FilledButton.styleFrom(
            backgroundColor: FluxColors.primaryAction,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: _sending
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Text('Gönder'),
        ),
      ],
    );
  }
}
