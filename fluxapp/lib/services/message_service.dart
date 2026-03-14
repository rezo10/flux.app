import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../repositories/message_repository.dart';
import '../models/message_model.dart';

class MessageService {
  final MessageRepository _repository = MessageRepository();

  /// DM gönderir (Hata kontrolü yapılmış)
  Future<bool> sendDM({
    required String profileId,
    required String roomId,
    required String content,
    String messageType = 'text',
    String? replyToMessageId,
  }) async {
    if (content.trim().isEmpty && messageType != 'image') return false;

    try {
      final msg = MessageModel(
        profileId: profileId,
        roomId: roomId,
        content: content,
        messageType: messageType,
        replyToMessageId: replyToMessageId,
      );

      await _repository.insertDirectMessage(msg);
      return true; // Başarılı
    } on PostgrestException catch (e) {
      debugPrint('Supabase Veritabanı Hatası (DM): ${e.message}');
      rethrow; 
    } catch (e) {
      debugPrint('Beklenmeyen Hata (DM): $e');
      rethrow;
    }
  }

  /// Topluluk Mesajı Gönderir (Gelen category - sekme bilgisi harfiyen aktarılır)
  Future<bool> sendCommunityMessage({
    required String profileId,
    required String communityId,
    required String category, // "Genel", "Teknik" vs dinamik olarak buradan gelecek
    required String content,
    String messageType = 'text',
    String? replyToMessageId,
  }) async {
    if (content.trim().isEmpty && messageType != 'image') return false;

    try {
      final msg = MessageModel(
        profileId: profileId,
        communityId: communityId,
        category: category, 
        content: content,
        messageType: messageType,
        replyToMessageId: replyToMessageId,
      );

      await _repository.insertCommunityMessage(msg);
      return true; // Başarılı
    } on PostgrestException catch (e) {
      debugPrint('Supabase Veritabanı Hatası (Community): ${e.message}');
      rethrow;
    } catch (e) {
      debugPrint('Beklenmeyen Hata (Community): $e');
      rethrow;
    }
  }
}
