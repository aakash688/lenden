import 'package:equatable/equatable.dart';

/// Message type enum for different kinds of chat messages
enum MessageType {
  text('text'),
  image('image'),
  rfq('rfq'),
  quote('quote'),
  po('po'),
  dc('dc'),
  invoice('invoice'),
  payment('payment'),
  statusUpdate('status_update'),
  system('system');

  final String value;
  const MessageType(this.value);

  static MessageType fromString(String value) {
    return MessageType.values.firstWhere(
      (type) => type.value == value,
      orElse: () => MessageType.text,
    );
  }
}

/// Chat message model for WhatsApp-style chat interface
class ChatMessageModel extends Equatable {
  final String id;
  final String chatId;
  final String senderId;
  final MessageType type;
  final String? content; // For text messages
  final String? referenceId; // Links to rfq/quote/po/etc
  final String? referenceType; // Type of referenced entity
  final Map<String, dynamic>? metadata; // Additional data for transaction messages
  final bool isRead;
  final DateTime createdAt;
  final DateTime? deliveredAt;
  final DateTime? readAt;
  final String? messageStatus; // 'sent', 'delivered', 'read'

  const ChatMessageModel({
    required this.id,
    required this.chatId,
    required this.senderId,
    required this.type,
    this.content,
    this.referenceId,
    this.referenceType,
    this.metadata,
    this.isRead = false,
    required this.createdAt,
    this.deliveredAt,
    this.readAt,
    this.messageStatus,
  });

  /// Check if this is a transaction message (not plain text)
  bool get isTransactionMessage => type != MessageType.text;

  /// Factory from JSON
  factory ChatMessageModel.fromJson(Map<String, dynamic> json) {
    return ChatMessageModel(
      id: json['id'] as String,
      chatId: json['chat_id'] as String,
      senderId: json['sender_id'] as String,
      type: MessageType.fromString(json['message_type'] as String),
      content: json['content'] as String?,
      referenceId: json['reference_id'] as String?,
      referenceType: json['reference_type'] as String?,
      metadata: json['metadata'] as Map<String, dynamic>?,
      isRead: json['is_read'] as bool? ?? false,
      createdAt: DateTime.parse(json['created_at'] as String),
      deliveredAt: json['delivered_at'] != null 
          ? DateTime.parse(json['delivered_at'] as String) 
          : null,
      readAt: json['read_at'] != null 
          ? DateTime.parse(json['read_at'] as String) 
          : null,
      messageStatus: json['message_status'] as String? ?? 'sent',
    );
  }

  /// Convert to JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'chat_id': chatId,
      'sender_id': senderId,
      'message_type': type.value,
      'content': content,
      'reference_id': referenceId,
      'reference_type': referenceType,
      'metadata': metadata,
      'is_read': isRead,
      'created_at': createdAt.toIso8601String(),
      'delivered_at': deliveredAt?.toIso8601String(),
      'read_at': readAt?.toIso8601String(),
      'message_status': messageStatus ?? 'sent',
    };
  }

  /// Get message status icon (single tick, double tick, blue tick)
  String get statusIcon {
    switch (messageStatus) {
      case 'read':
        return '✓✓'; // Blue double tick (read)
      case 'delivered':
        return '✓✓'; // Gray double tick (delivered)
      case 'sent':
      default:
        return '✓'; // Single tick (sent)
    }
  }

  /// Check if message is delivered
  bool get isDelivered => messageStatus == 'delivered' || messageStatus == 'read';

  /// Check if message is read
  bool get isReadStatus => messageStatus == 'read';

  @override
  List<Object?> get props => [
        id,
        chatId,
        senderId,
        type,
        content,
        referenceId,
        referenceType,
        metadata,
        isRead,
        createdAt,
        deliveredAt,
        readAt,
        messageStatus,
      ];
}
