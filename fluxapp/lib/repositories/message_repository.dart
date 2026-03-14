import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/message_model.dart';
import '../supabase_client.dart';

class MessageRepository {
  final SupabaseClient _client = supabase;

  /// KURAL 1: DM (Özel Sohbet)
  /// `room_id` dolu, `community_id` NULL, `category` NULL.
  Future<void> insertDirectMessage(MessageModel message) async {
    final payload = message.toJson();
    // DM kurallarını veritabanına gitmeden önce kod tarafında kesin olarak zorluyoruz:
    payload['community_id'] = null; 
    payload['category'] = null;

    if (payload['room_id'] == null) {
      throw Exception('DM gönderilirken room_id boş olamaz!');
    }

    await _client.from('messages').insert(payload);
  }

  /// KURAL 2: Topluluk (Community) Sohbeti
  /// `community_id` dolu, `category` dinamik, `room_id` NULL.
  Future<void> insertCommunityMessage(MessageModel message) async {
    final payload = message.toJson();
    // Topluluk kurallarını zorluyoruz:
    payload['room_id'] = null;

    if (payload['community_id'] == null) {
      throw Exception('Topluluk mesajı gönderilirken community_id boş olamaz!');
    }
    if (payload['category'] == null || payload['category'].toString().isEmpty) {
      throw Exception('Topluluk mesajı gönderilirken kategori (Genel/Teknik) olmak zorundadır!');
    }

    await _client.from('messages').insert(payload);
  }
}
