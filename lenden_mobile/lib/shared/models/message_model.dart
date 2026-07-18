import 'package:equatable/equatable.dart';

/// Message type enum
enum MessageType {
  text('text'),
  image('image'),
  document('document'),
  rfq('rfq'),
  quote('quote'),
  po('po'),
  dc('dc'),
  invoice('invoice');

  final String value;
  const MessageType(this.value);

  static MessageType fromString(String value) {
    return MessageType.values.firstWhere(
      (type) => type.value == value,
      orElse: () => MessageType.text,
    );
  }
}

/// Message model
class MessageModel extends Equatable {
  final String id;
  final String chatId;
  final String senderId;
  final String content;
  final MessageType messageType;
  final Map<String, dynamic>? metadata;
  final DateTime? readAt;
  final DateTime createdAt;

  const MessageModel({
    required this.id,
    required this.chatId,
    required this.senderId,
    required this.content,
    required this.messageType,
    this.metadata,
    this.readAt,
    required this.createdAt,
  });

  /// Check if message is read
  bool get isRead => readAt != null;

  /// Check if message is sent by current user
  bool isSentBy(String userId) => senderId == userId;

  /// Create from JSON
  factory MessageModel.fromJson(Map<String, dynamic> json) {
    return MessageModel(
      id: json['id'] as String,
      chatId: json['chat_id'] as String,
      senderId: json['sender_id'] as String,
      content: json['content'] as String? ?? '',
      messageType: MessageType.fromString(json['message_type'] as String? ?? 'text'),
      metadata: json['metadata'] as Map<String, dynamic>?,
      readAt: json['read_at'] != null ? DateTime.parse(json['read_at'] as String) : null,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  /// Convert to JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'chat_id': chatId,
      'sender_id': senderId,
      'content': content,
      'message_type': messageType.value,
      'metadata': metadata,
      'read_at': readAt?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
    };
  }

  /// Copy with
  MessageModel copyWith({
    String? id,
    String? chatId,
    String? senderId,
    String? content,
    MessageType? messageType,
    Map<String, dynamic>? metadata,
    DateTime? readAt,
    DateTime? createdAt,
  }) {
    return MessageModel(
      id: id ?? this.id,
      chatId: chatId ?? this.chatId,
      senderId: senderId ?? this.senderId,
      content: content ?? this.content,
      messageType: messageType ?? this.messageType,
      metadata: metadata ?? this.metadata,
      readAt: readAt ?? this.readAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        chatId,
        senderId,
        content,
        messageType,
        metadata,
        readAt,
        createdAt,
      ];
}
