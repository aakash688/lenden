import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../shared/models/chat_message_model.dart';
import '../providers/new_chat_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/chat_repository.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../notifications/data/enhanced_notification_service.dart';
import '../widgets/message_bubbles/text_message_bubble.dart';
import '../widgets/message_bubbles/rfq_message_bubble.dart';
import '../widgets/message_bubbles/quote_message_bubble.dart';
import '../widgets/message_bubbles/po_message_bubble.dart';
import '../widgets/message_bubbles/dc_message_bubble.dart';
import '../widgets/message_bubbles/invoice_message_bubble.dart';
import '../widgets/message_bubbles/payment_message_bubble.dart';
import '../widgets/message_bubbles/status_update_bubble.dart';
import '../widgets/message_bubbles/system_message_bubble.dart';
import '../widgets/message_bubbles/image_message_bubble.dart';
import '../../domain/services/media_upload_service.dart';
import 'package:image_picker/image_picker.dart';

/// Chat Detail Screen - WhatsApp-style interface with transaction cards
class ChatDetailScreen extends ConsumerStatefulWidget {
  final String chatId;
  final String contactId;
  final String contactName;
  final String? contactPhotoUrl;
  final bool isVendor; // Is the contact a vendor?

  const ChatDetailScreen({
    super.key,
    required this.chatId,
    required this.contactId,
    required this.contactName,
    this.contactPhotoUrl,
    this.isVendor = false,
  });

  @override
  ConsumerState<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends ConsumerState<ChatDetailScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  RealtimeChannel? _messageChannel;
  final _imagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    // Mark messages as read when entering
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Suppress notifications for this chat while it is open.
      EnhancedNotificationService.setActiveChatId(widget.chatId);

      ref.read(newChatStateProvider(widget.chatId).notifier).markAsRead();
      // Setup real-time listeners after marking as read
      _setupRealtimeListener();
    });
  }

  @override
  void dispose() {
    // Re-enable chat notifications when leaving this chat.
    EnhancedNotificationService.setActiveChatId(null);

    // Unsubscribe from real-time channel
    _messageChannel?.unsubscribe();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _sendMessage() {
    final content = _messageController.text.trim();
    if (content.isEmpty) return;

    ref.read(newChatStateProvider(widget.chatId).notifier).sendMessage(content);
    _messageController.clear();

    // Scroll to bottom after sending
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _pickAndSendPhoto() async {
    final currentUser = ref.read(authStateProvider).user;
    if (currentUser == null) return;

    try {
      final XFile? picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (picked == null) return;

      final file = File(picked.path);
      final uploader = MediaUploadService();

      if (!uploader.validateFileSize(file, 'image')) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Image too large. Please choose an image under 10MB.'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      // Upload to ImageKit + store sender local copy
      final mediaMetadata = await uploader.uploadImage(
        imageFile: file,
        chatId: widget.chatId,
        senderId: currentUser.id,
      );

      // Send image message with metadata
      await ref.read(newChatStateProvider(widget.chatId).notifier).sendImageMessage(
            mediaMetadata: mediaMetadata,
          );

      // Scroll to bottom after sending
      Future.delayed(const Duration(milliseconds: 150), () {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to send photo: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final messagesAsync = ref.watch(chatMessagesProvider(widget.chatId));
    final currentUser = ref.watch(authStateProvider).user;
    final chatState = ref.watch(newChatStateProvider(widget.chatId));

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundImage: widget.contactPhotoUrl != null
                  ? NetworkImage(widget.contactPhotoUrl!)
                  : null,
              child: widget.contactPhotoUrl == null
                  ? Text(
                      widget.contactName.substring(0, 1).toUpperCase(),
                      style: const TextStyle(fontSize: 16),
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.contactName,
                    style: const TextStyle(fontSize: 16),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    widget.isVendor ? 'Vendor' : 'Customer',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () {
              // TODO: Show contact info
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Messages list
          Expanded(
            child: messagesAsync.when(
              data: (messages) {
                if (messages.isEmpty) {
                  return _buildEmptyState();
                }

                return RefreshIndicator(
                  onRefresh: () async {
                    // Invalidate and refetch messages
                    ref.invalidate(chatMessagesProvider(widget.chatId));
                    await ref.read(chatMessagesProvider(widget.chatId).future);
                  },
                  child: ListView.builder(
                    controller: _scrollController,
                    reverse: true,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final message = messages[index];
                      final isMe = message.senderId == currentUser?.id;
                      final showDate = _shouldShowDate(index, messages);

                      return Column(
                        children: [
                          if (showDate) _buildDateDivider(message.createdAt),
                          _buildMessageBubble(message, isMe),
                        ],
                      );
                    },
                  ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error_outline, size: 48, color: Colors.red),
                    const SizedBox(height: 16),
                    Text('Error: $error'),
                  ],
                ),
              ),
            ),
          ),

          // Quick actions bar (for vendor contacts - anyone can browse their catalog)
          if (widget.isVendor) _buildQuickActionsBar(),

          // Message input
          _buildMessageInput(chatState),
        ],
      ),
    );
  }

  /// Build message bubble based on type
  Widget _buildMessageBubble(ChatMessageModel message, bool isMe) {
    switch (message.type) {
      case MessageType.text:
        return TextMessageBubble(message: message, isMe: isMe);
      case MessageType.image:
        return ImageMessageBubble(message: message, isMe: isMe);
      case MessageType.rfq:
        return RfqMessageBubble(message: message, isMe: isMe);
      case MessageType.quote:
        return QuoteMessageBubble(message: message, isMe: isMe);
      case MessageType.po:
        return POMessageBubble(message: message, isMe: isMe);
      case MessageType.dc:
        return DCMessageBubble(message: message, isMe: isMe);
      case MessageType.invoice:
        return InvoiceMessageBubble(message: message, isMe: isMe);
      case MessageType.payment:
        return PaymentMessageBubble(message: message, isMe: isMe);
      case MessageType.statusUpdate:
        return StatusUpdateBubble(message: message);
      case MessageType.system:
        return SystemMessageBubble(message: message);
    }
  }

  /// Quick actions bar for vendor chats
  Widget _buildQuickActionsBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        border: Border(top: BorderSide(color: Colors.grey.shade300)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _quickActionButton(
            icon: Icons.inventory_2,
            label: 'Catalog',
            onTap: () {
              Navigator.pushNamed(
                context,
                '/browse-catalog',
                arguments: {
                  'vendorId': widget.contactId,
                  'chatId': widget.chatId,
                },
              );
            },
          ),
          _quickActionButton(
            icon: Icons.request_quote,
            label: 'RFQ',
            onTap: () {
              Navigator.pushNamed(
                context,
                '/create-rfq',
                arguments: {
                  'vendorId': widget.contactId,
                  'chatId': widget.chatId,
                },
              );
            },
          ),
          _quickActionButton(
            icon: Icons.receipt,
            label: 'Orders',
            onTap: () {
              Navigator.pushNamed(context, '/orders');
            },
          ),
        ],
      ),
    );
  }

  Widget _quickActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.blue.shade700),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Message input widget
  Widget _buildMessageInput(NewChatState chatState) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.2),
            blurRadius: 4,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        children: [
          // Photo button (photo-only sharing)
          IconButton(
            icon: const Icon(Icons.photo),
            onPressed: chatState.isSending ? null : _pickAndSendPhoto,
          ),
          // Text input
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(24),
              ),
              child: TextField(
                controller: _messageController,
                maxLines: null,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Type a message',
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                ),
                onSubmitted: (_) => _sendMessage(),
              ),
            ),
          ),

          const SizedBox(width: 8),

          // Send button
          Container(
            decoration: const BoxDecoration(
              color: Colors.green,
              shape: BoxShape.circle,
            ),
            child: IconButton(
              icon: const Icon(Icons.send),
              color: Colors.white,
              onPressed: chatState.isSending ? null : _sendMessage,
            ),
          ),
        ],
      ),
    );
  }

  /// Empty state widget
  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.waving_hand,
            size: 64,
            color: Colors.grey[400],
          ),
          const SizedBox(height: 16),
          Text(
            'Say hi to ${widget.contactName}!',
            style: TextStyle(
              fontSize: 18,
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Start a conversation or browse their catalog',
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[500],
            ),
          ),
        ],
      ),
    );
  }

  /// Date divider widget
  Widget _buildDateDivider(DateTime date) {
    final today = DateTime.now();
    final yesterday = today.subtract(const Duration(days: 1));
    final messageDate = DateTime(date.year, date.month, date.day);

    String dateText;
    if (messageDate == DateTime(today.year, today.month, today.day)) {
      dateText = 'Today';
    } else if (messageDate ==
        DateTime(yesterday.year, yesterday.month, yesterday.day)) {
      dateText = 'Yesterday';
    } else {
      dateText = DateFormat.yMMMd().format(date);
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.grey[200],
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            dateText,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey[700],
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  /// Check if should show date divider
  bool _shouldShowDate(int index, List<ChatMessageModel> messages) {
    if (index == messages.length - 1) return true;

    final currentMessage = messages[index];
    final previousMessage = messages[index + 1];

    final currentDate = DateTime(
      currentMessage.createdAt.year,
      currentMessage.createdAt.month,
      currentMessage.createdAt.day,
    );

    final previousDate = DateTime(
      previousMessage.createdAt.year,
      previousMessage.createdAt.month,
      previousMessage.createdAt.day,
    );

    return currentDate != previousDate;
  }

  /// Setup real-time listeners for new messages and status updates
  void _setupRealtimeListener() {
    try {
      // Unsubscribe from any existing channel first
      _messageChannel?.unsubscribe();
      
      print('🔔 Setting up real-time listeners for chat: ${widget.chatId}');
      
      // Subscribe to real-time updates for this chat
      _messageChannel = supabase
          .channel('chat_messages_${widget.chatId}_${DateTime.now().millisecondsSinceEpoch}')
          // Listen to NEW messages (INSERT)
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'chat_messages',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'chat_id',
              value: widget.chatId,
            ),
            callback: (payload) async {
              print('📨 New message received via realtime: ${payload.newRecord}');
              
              final newMessage = payload.newRecord;
              final messageId = newMessage['id'] as String?;
              final senderId = newMessage['sender_id'] as String?;
              
              // Get current user ID
              final currentUser = ref.read(authStateProvider).user;
              
              if (messageId != null && senderId != null && currentUser != null) {
                final chatRepo = ChatRepository(supabase);
                
                // If this message is TO current user (not from them), mark it as delivered and read
                if (senderId != currentUser.id) {
                  try {
                    // Mark as delivered first (this triggers UPDATE event for sender)
                    await chatRepo.markMessageAsDelivered(
                      messageId,
                      currentUserId: currentUser.id,
                    );
                    print('✅ Message marked as delivered: $messageId');
                    
                    // Small delay to ensure UPDATE event propagates
                    await Future.delayed(const Duration(milliseconds: 100));
                    
                    // Then mark as read (this also triggers UPDATE event)
                    await chatRepo.markMessageAsRead(
                      messageId,
                      currentUserId: currentUser.id,
                    );
                    print('✅ Message marked as read: $messageId');
                    
                    // Small delay to ensure UPDATE event propagates before UI refresh
                    await Future.delayed(const Duration(milliseconds: 100));
                  } catch (e) {
                    print('⚠️ Error marking incoming message: $e');
                  }
                } else {
                  // Message from current user - just refresh to show it
                  print('📤 Own message received, refreshing UI');
                }
              }
              
              // Refresh messages when new message is inserted
              if (mounted) {
                // Force immediate refresh
                ref.invalidate(chatMessagesProvider(widget.chatId));
                
                // Wait a bit and then scroll to bottom to show new message
                Future.delayed(const Duration(milliseconds: 200), () {
                  if (_scrollController.hasClients && mounted) {
                    _scrollController.animateTo(
                      0,
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOut,
                    );
                  }
                });
              }
            },
          )
          // Listen to MESSAGE STATUS UPDATES (UPDATE) - CRITICAL for real-time status!
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'chat_messages',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'chat_id',
              value: widget.chatId,
            ),
            callback: (payload) {
              final updatedMessage = payload.newRecord;
              final messageId = updatedMessage['id'] as String?;
              final messageStatus = updatedMessage['message_status'] as String?;
              
              print('✅ Message status updated via realtime: $messageId -> $messageStatus');
              
              // Refresh messages when status is updated (delivered/read)
              if (mounted) {
                print('🔄 Refreshing messages due to status update ($messageStatus)');
                // Force immediate refresh to show updated status icons (✓, ✓✓, blue ✓✓)
                ref.invalidate(chatMessagesProvider(widget.chatId));
                // Trigger a rebuild to show updated status icons
                setState(() {});
              }
            },
          )
          .subscribe((status, [error]) {
            if (status == RealtimeSubscribeStatus.subscribed) {
              print('✅ Real-time subscription active for chat: ${widget.chatId}');
            } else if (status == RealtimeSubscribeStatus.timedOut) {
              print('⚠️ Real-time subscription timed out for chat: ${widget.chatId}');
              // Retry subscription
              Future.delayed(const Duration(seconds: 2), () {
                if (mounted) {
                  _setupRealtimeListener();
                }
              });
            } else if (status == RealtimeSubscribeStatus.channelError) {
              print('❌ Real-time subscription error for chat: ${widget.chatId}, error: $error');
            }
          });

      print('✅ Real-time listener set up for chat: ${widget.chatId}');
    } catch (e) {
      print('❌ Error setting up real-time listener: $e');
    }
  }
}
