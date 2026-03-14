import 'package:flutter/material.dart';
import '../supabase_client.dart';
import '../theme.dart';

/// App Store UGC compliance: Shared dialog for reporting objectionable content.
class UgcReportDialog extends StatefulWidget {
  final String? postId;
  final String? messageId;
  final String reportedUserId;
  final String? contentPreview;

  const UgcReportDialog({
    super.key,
    this.postId,
    this.messageId,
    required this.reportedUserId,
    this.contentPreview,
  });

  @override
  State<UgcReportDialog> createState() => _UgcReportDialogState();
}

class _UgcReportDialogState extends State<UgcReportDialog> {
  final List<String> _reasons = [
    'Spam veya Gereksiz',
    'Çıplaklık veya Cinsellik',
    'Nefret Söylemi veya Sembolleri',
    'Şiddet veya Tehlikeli Örgütler',
    'Zorbalık veya Taciz',
    'Dolandırıcılık veya Sahtekarlık',
    'Fikri Mülkiyet İhlali',
    'Diğer',
  ];

  String? _selectedReason;
  bool _sending = false;

  Future<void> _submit() async {
    if (_selectedReason == null) return;
    
    final me = supabase.auth.currentUser;
    if (me == null) return;

    setState(() => _sending = true);
    try {
      // reports tablosuna veya user_reports tablosuna ekle. 
      // Proje her ikisini de kullanıyor gibi görünüyor, rapor tipine göre seçelim.
      final isPost = widget.postId != null;
      final table = isPost ? 'user_reports' : 'reports';
      
      await supabase.from(table).insert({
        'reporter_id': me.id,
        'reported_user_id': widget.reportedUserId,
        if (isPost) 'reported_post_id': widget.postId,
        if (!isPost) 'message_id': widget.messageId,
        'description': _selectedReason,
        if (widget.contentPreview != null) 'content_preview': widget.contentPreview,
      });

      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bildiriminiz alındı. 24 saat içerisinde incelenecektir.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Bir hata oluştu: $e')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: FluxColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text(
        'İçeriği Şikayet Et',
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Neden bu içeriği şikayet ediyorsunuz?',
              style: TextStyle(color: FluxColors.textSecondary, fontSize: 14),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: _reasons.map((r) {
                    final isSelected = _selectedReason == r;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        r,
                        style: TextStyle(
                          color: isSelected ? FluxColors.primaryAction : Colors.white,
                          fontSize: 15,
                        ),
                      ),
                      trailing: isSelected 
                        ? const Icon(Icons.check_circle, color: FluxColors.primaryAction, size: 20)
                        : null,
                      onTap: () => setState(() => _selectedReason = r),
                    );
                  }).toList(),
                ),
              ),
            ),
            const Divider(color: Colors.white10),
            const Text(
              'Geliştiriciler bu bildirimi 24 saat içerisinde inceleyecek ve uygunsuz içeriği kaldıracaktır.',
              style: TextStyle(color: Colors.white54, fontSize: 11),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Vazgeç', style: TextStyle(color: FluxColors.textSecondary)),
        ),
        ElevatedButton(
          onPressed: _selectedReason == null || _sending ? null : _submit,
          style: ElevatedButton.styleFrom(backgroundColor: FluxColors.primaryAction, foregroundColor: Colors.white),
          child: _sending 
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : const Text('Gönder'),
        ),
      ],
    );
  }
}
