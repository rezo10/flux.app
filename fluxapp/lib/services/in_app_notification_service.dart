import 'package:flutter/material.dart';
import 'haptic_service.dart';
import 'sound_service.dart';

enum InAppNotificationType {
  dm,
  communityReply,
  supportTicket,
}

class InAppNotification {
  final String id;
  final InAppNotificationType type;
  final String title;
  final String message;
  final String? imageUrl;
  final Map<String, dynamic> data;

  InAppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    this.imageUrl,
    this.data = const {},
  });
}

class InAppNotificationService {
  InAppNotificationService._();

  static final InAppNotificationService instance = InAppNotificationService._();

  final ValueNotifier<InAppNotification?> currentNotification =
      ValueNotifier<InAppNotification?>(null);

  void showNotification(InAppNotification notification) {
    currentNotification.value = notification;
    
    // Ses ve haptic
    HapticService.instance.success();
    SoundService.instance.playMessageSound();

    // 4 saniye sonra otomatik kapat
    Future.delayed(const Duration(seconds: 4), () {
      if (currentNotification.value?.id == notification.id) {
        currentNotification.value = null;
      }
    });
  }

  void dismissNotification() {
    currentNotification.value = null;
  }

  InAppNotification createDmNotification({
    required String senderId,
    required String senderName,
    required String roomId,
    required String messagePreview,
    String? avatarUrl,
  }) {
    return InAppNotification(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      type: InAppNotificationType.dm,
      title: senderName,
      message: messagePreview,
      imageUrl: avatarUrl,
      data: {
        'sender_id': senderId,
        'room_id': roomId,
      },
    );
  }

  InAppNotification createCommunityReplyNotification({
    required String senderName,
    required String communityId,
    required String messageId,
    required String messagePreview,
    String? avatarUrl,
  }) {
    return InAppNotification(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      type: InAppNotificationType.communityReply,
      title: '$senderName yanıtladı',
      message: messagePreview,
      imageUrl: avatarUrl,
      data: {
        'community_id': communityId,
        'message_id': messageId,
      },
    );
  }

  InAppNotification createSupportTicketNotification({
    required String communityId,
    required String ticketTitle,
    required String ticketId,
  }) {
    return InAppNotification(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      type: InAppNotificationType.supportTicket,
      title: 'Yeni Destek Talebi',
      message: ticketTitle,
      data: {
        'community_id': communityId,
        'ticket_id': ticketId,
      },
    );
  }
}
