
class MessageModel {
  final String? id;
  final String profileId;
  final String content;
  final String messageType;
  final String? roomId;
  final String? communityId;
  final String? category;
  final String? replyToMessageId;
  final DateTime? createdAt;

  MessageModel({
    this.id,
    required this.profileId,
    required this.content,
    this.messageType = 'text',
    this.roomId,
    this.communityId,
    this.category,
    this.replyToMessageId,
    this.createdAt,
  });

  Map<String, dynamic> toJson() {
    return {
      'profile_id': profileId,
      'content': content,
      'message_type': messageType,
      'room_id': roomId,
      'community_id': communityId,
      'category': category,
      if (replyToMessageId != null) 'reply_to_message_id': replyToMessageId,
    };
  }

  factory MessageModel.fromJson(Map<String, dynamic> json) {
    return MessageModel(
      id: json['id'] as String?,
      profileId: json['profile_id'] as String,
      content: json['content'] as String,
      messageType: json['message_type'] as String? ?? 'text',
      roomId: json['room_id'] as String?,
      communityId: json['community_id'] as String?,
      category: json['category'] as String?,
      replyToMessageId: json['reply_to_message_id'] as String?,
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at']) : null,
    );
  }
}
