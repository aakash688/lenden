import 'package:equatable/equatable.dart';

/// Chat model
class ChatModel extends Equatable {
  final String id;
  final String user1Id;
  final String user2Id;
  final String? lastMessage;
  final DateTime? lastMessageAt;
  final DateTime createdAt;

  // Derived/computed fields
  final String? contactName;
  final String? contactPhotoUrl;
  final String? contactPhone;
  final int unreadCount;
  final bool? isOnline;
  final DateTime? lastSeen;

  const ChatModel({
    required this.id,
    required this.user1Id,
    required this.user2Id,
    this.lastMessage,
    this.lastMessageAt,
    required this.createdAt,
    this.contactName,
    this.contactPhotoUrl,
    this.contactPhone,
    this.unreadCount = 0,
    this.isOnline,
    this.lastSeen,
  });

  /// Get the other user's ID in this chat
  String getOtherUserId(String currentUserId) {
    return user1Id == currentUserId ? user2Id : user1Id;
  }

  /// Create from JSON
  factory ChatModel.fromJson(Map<String, dynamic> json) {
    return ChatModel(
      id: json['id'] as String,
      user1Id: json['user1_id'] as String,
      user2Id: json['user2_id'] as String,
      lastMessage: json['last_message'] as String?,
      lastMessageAt: json['last_message_at'] != null
          ? DateTime.parse(json['last_message_at'] as String)
          : null,
      createdAt: DateTime.parse(json['created_at'] as String),
      contactName: json['contact_name'] as String?,
      contactPhotoUrl: json['contact_photo_url'] as String?,
      contactPhone: json['contact_phone'] as String?,
      unreadCount: json['unread_count'] as int? ?? 0,
      isOnline: json['is_online'] as bool?,
      lastSeen: json['last_seen'] != null
          ? DateTime.parse(json['last_seen'] as String)
          : null,
    );
  }

  /// Convert to JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user1_id': user1Id,
      'user2_id': user2Id,
      'last_message': lastMessage,
      'last_message_at': lastMessageAt?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
    };
  }

  /// Copy with
  ChatModel copyWith({
    String? id,
    String? user1Id,
    String? user2Id,
    String? lastMessage,
    DateTime? lastMessageAt,
    DateTime? createdAt,
    String? contactName,
    String? contactPhotoUrl,
    String? contactPhone,
    int? unreadCount,
    bool? isOnline,
    DateTime? lastSeen,
  }) {
    return ChatModel(
      id: id ?? this.id,
      user1Id: user1Id ?? this.user1Id,
      user2Id: user2Id ?? this.user2Id,
      lastMessage: lastMessage ?? this.lastMessage,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
      createdAt: createdAt ?? this.createdAt,
      contactName: contactName ?? this.contactName,
      contactPhotoUrl: contactPhotoUrl ?? this.contactPhotoUrl,
      contactPhone: contactPhone ?? this.contactPhone,
      unreadCount: unreadCount ?? this.unreadCount,
      isOnline: isOnline ?? this.isOnline,
      lastSeen: lastSeen ?? this.lastSeen,
    );
  }

  @override
  List<Object?> get props => [
        id,
        user1Id,
        user2Id,
        lastMessage,
        lastMessageAt,
        createdAt,
        contactName,
        contactPhotoUrl,
        contactPhone,
        unreadCount,
        isOnline,
        lastSeen,
      ];
}
