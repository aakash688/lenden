import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:async';
import '../../../../shared/models/chat_message_model.dart';
import '../../data/chat_repository.dart';
import '../../data/online_status_service.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../notifications/data/enhanced_notification_service.dart';
import '../widgets/message_bubble.dart';
import '../widgets/message_bubbles/image_message_bubble.dart';
import '../widgets/message_selection_wrapper.dart';
import '../widgets/selection_app_bar.dart';
import '../widgets/connection_banner.dart';
import '../dialogs/delete_message_dialog.dart';
import '../screens/browse_catalog_screen.dart';
import '../../../../shared/providers/chat_providers.dart';
import '../../../contacts/presentation/screens/contact_detail_screen.dart';
import 'chat_list_screen.dart';
import 'package:image_picker/image_picker.dart';
import '../../domain/services/media_upload_service.dart';

/// Provider for messages in a chat
/// Uses FutureProvider with autoDispose to ensure fresh data on each access
/// Now uses HybridChatRepository for offline support
final messagesProvider = FutureProvider.autoDispose.family<List<ChatMessageModel>, String>((ref, chatId) async {
  final hybridRepo = ref.read(hybridChatRepositoryProvider);
  final messages = await hybridRepo.getMessages(chatId);
  print('📨 Provider fetched ${messages.length} messages for chat: $chatId');
  
  // Initialize auto-sync
  ref.read(autoSyncProvider);
  
  // Keep the provider alive while chat is open
  ref.keepAlive();
  
  return messages;
});

/// Provider for chat state
/// Now uses HybridChatRepository for offline support
final chatStateProvider = StateNotifierProvider.family<ChatStateNotifier, ChatState, String>((ref, chatId) {
  final hybridRepo = ref.read(hybridChatRepositoryProvider);
  final userId = ref.read(authStateProvider).user?.id ?? '';
  return ChatStateNotifier(hybridRepo, chatId, userId);
});

/// Chat state
class ChatState {
  final bool isSending;
  final String? error;

  ChatState({this.isSending = false, this.error});

  ChatState copyWith({bool? isSending, String? error}) {
    return ChatState(
      isSending: isSending ?? this.isSending,
      error: error,
    );
  }
}

/// Chat state notifier
/// Now uses HybridChatRepository for offline support
class ChatStateNotifier extends StateNotifier<ChatState> {
  final dynamic _chatRepo; // Can be ChatRepository or HybridChatRepository
  final String _chatId;
  final String _userId;

  ChatStateNotifier(this._chatRepo, this._chatId, this._userId) : super(ChatState());

  Future<void> sendMessage(String content) async {
    state = state.copyWith(isSending: true, error: null);
    try {
      await _chatRepo.sendTextMessage(_chatId, _userId, content);
      state = state.copyWith(isSending: false);
    } catch (e) {
      state = state.copyWith(isSending: false, error: e.toString());
      print('❌ Error sending message: $e');
    }
  }

  Future<void> sendImageMessage({
    required Map<String, dynamic> mediaMetadata,
  }) async {
    state = state.copyWith(isSending: true, error: null);
    try {
      await _chatRepo.sendImageMessage(
        _chatId,
        _userId,
        mediaMetadata: mediaMetadata,
      );
      state = state.copyWith(isSending: false);
    } catch (e) {
      state = state.copyWith(isSending: false, error: e.toString());
      print('❌ Error sending image: $e');
      rethrow;
    }
  }

  Future<void> markAsRead() async {
    try {
      await _chatRepo.markChatAsRead(_chatId, _userId);
    } catch (e) {
      print('Error marking as read: $e');
    }
  }
}

/// Individual chat screen - WhatsApp-like interface
class ChatScreen extends ConsumerStatefulWidget {
  final String chatId;
  final String contactName;
  final String? contactPhotoUrl;

  const ChatScreen({
    super.key,
    required this.chatId,
    required this.contactName,
    this.contactPhotoUrl,
  });

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final ImagePicker _imagePicker = ImagePicker();
  final List<ChatMessageModel> _localPendingMessages = <ChatMessageModel>[];
  String? _contactId;
  bool _isVendor = false;
  bool? _isOnline;
  DateTime? _lastSeen;
  RealtimeChannel? _messageChannel;
  RealtimeChannel? _presenceChannel;
  RealtimeChannel? _typingChannel;
  bool _isTyping = false;
  bool _contactIsTyping = false;
  Timer? _stopTypingTimer;
  OnlineStatusService? _onlineStatusService;
  
  // Selection mode state
  bool _selectionMode = false;
  final Set<String> _selectedMessageIds = {};

  @override
  void initState() {
    super.initState();
    // Initialize online status service
    _onlineStatusService = OnlineStatusService(supabase);
    
    // Mark messages as read when entering chat
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        // Suppress notifications for this chat while it is open.
        EnhancedNotificationService.setActiveChatId(widget.chatId);

        // Set current user as online when opening chat
        final currentUser = ref.read(authStateProvider).user;
        if (currentUser != null) {
          _onlineStatusService?.setOnline(userId: currentUser.id);
        }
        
        _loadContactInfo();
        _setupRealtimeListener();
        _setupTypingListener();
        // Call feature removed - will be implemented later
        _markMessagesAsRead();
        
        // Listen to text changes for typing indicator
        _messageController.addListener(_onTextChanged);
      } catch (e) {
        print('⚠️ Error in initState: $e');
      }
    });
  }

  /// Mark all messages as read when chat is opened
  Future<void> _markMessagesAsRead() async {
    try {
      if (!mounted) return;
      final currentUser = ref.read(authStateProvider).user;
      if (currentUser != null) {
        final chatRepo = ChatRepository(supabase);
        await chatRepo.markChatAsRead(widget.chatId, currentUser.id);
        // Refresh messages to show updated read status
        if (mounted) {
          ref.invalidate(messagesProvider(widget.chatId));
        }
      }
    } catch (e) {
      print('⚠️ Error marking messages as read: $e');
    }
  }

  void _setupRealtimeListener() {
    try {
      // Unsubscribe from any existing channel first
      _messageChannel?.unsubscribe();
      
      // Subscribe to real-time updates for this chat
      _messageChannel = supabase
          .channel('chat_messages_${widget.chatId}_${DateTime.now().millisecondsSinceEpoch}')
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
              if (!mounted) return;
              print('📨 New message received via realtime: ${payload.newRecord}');
              
              final newMessage = payload.newRecord;
              final messageId = newMessage['id'] as String?;
              final senderId = newMessage['sender_id'] as String?;
              final content = newMessage['content'] as String?;
              final metadata = newMessage['metadata'];
              String? clientLocalId;
              if (metadata is Map<String, dynamic>) {
                clientLocalId = metadata['client_local_id'] as String?;
              }
              
              // Get current user ID
              final currentUser = ref.read(authStateProvider).user;
              
              if (messageId != null && senderId != null && currentUser != null) {
                // Remove optimistic local bubble when server echo arrives (for own messages)
                if (senderId == currentUser.id && mounted) {
                  bool removed = false;
                  
                  // Try to match by client_local_id first (most reliable)
                  if (clientLocalId != null && _localPendingMessages.any((m) => m.id == clientLocalId)) {
                    setState(() {
                      _localPendingMessages.removeWhere((m) => m.id == clientLocalId);
                    });
                    removed = true;
                    print('✅ Removed optimistic message by client_local_id: $clientLocalId');
                  }
                  
                  // Fallback: match by content for text messages (within last 30 seconds, using UTC)
                  if (!removed && content != null && content.isNotEmpty) {
                    final now = DateTime.now().toUtc();
                    final matchingMsgs = _localPendingMessages.where((m) => 
                      m.content == content && 
                      m.senderId == senderId &&
                      now.difference(m.createdAt.toUtc()).inSeconds < 30
                    ).toList();
                    
                    if (matchingMsgs.isNotEmpty) {
                      setState(() {
                        _localPendingMessages.remove(matchingMsgs.first);
                      });
                      removed = true;
                      print('✅ Removed optimistic message by content match');
                    }
                  }
                  
                  // CRITICAL: Refresh messages provider so the server message appears
                  // Without this, optimistic message is gone but server message not loaded yet!
                  if (removed && mounted) {
                    ref.invalidate(messagesProvider(widget.chatId));
                    print('🔄 Refreshed messages after removing optimistic bubble');
                  }
                }

                final chatRepo = ChatRepository(supabase);
                
                // If this message is TO current user (not from them), mark it as delivered and read
                if (senderId != currentUser.id) {
                  try {
                    // Mark as delivered (recipient received it)
                    await chatRepo.markMessageAsDelivered(
                      messageId,
                      currentUserId: currentUser.id,
                    );
                    // Also mark as read since user is viewing the chat
                    await chatRepo.markMessageAsRead(
                      messageId,
                      currentUserId: currentUser.id,
                    );
                    print('✅ Incoming message marked as delivered and read: $messageId');
                    
                    // CRITICAL: Refresh messages so incoming message appears immediately
                    if (mounted) {
                      ref.invalidate(messagesProvider(widget.chatId));
                      print('🔄 Refreshed messages after incoming message');
                    }
                  } catch (e) {
                    print('⚠️ Error marking incoming message: $e');
                  }
                }
                // Note: Messages FROM current user are marked as delivered by the RECIPIENT's real-time listener
                // We don't mark our own messages as delivered here
              }
              
              // Refresh messages when new message is inserted
              if (mounted) {
                // Force immediate refresh by invalidating and refetching
                ref.invalidate(messagesProvider(widget.chatId));
                
                // IMPORTANT: Only refresh chat list IMMEDIATELY if message is from OTHER user
                // This prevents showing unread count for own messages
                if (senderId != null && currentUser != null && senderId != currentUser.id) {
                  // Message from other user - update chat list immediately
                  ref.invalidate(chatListProvider);
                } else {
                  // Message from current user - delay refresh to avoid showing unread badge
                  Future.delayed(const Duration(milliseconds: 500), () {
                    if (mounted) {
                      ref.invalidate(chatListProvider);
                    }
                  });
                }
                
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
              print('📨 Message status updated, refreshing chat list');
              // Refresh messages when status is updated (delivered/read)
              if (mounted) {
                print('🔄 Refreshing messages due to status update');
                // Force immediate refresh
                ref.invalidate(messagesProvider(widget.chatId));
                // Also refresh chat list to update unread counts
                ref.invalidate(chatListProvider);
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
      // Retry after a delay
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) {
          _setupRealtimeListener();
        }
      });
    }
  }

  // Presence listener removed - not currently used
  void _setupPresenceListener() {
    // Stub - presence tracking temporarily disabled
  }

  /// Setup typing indicator listener
  void _setupTypingListener() {
    try {
      // Unsubscribe from any existing channel first
      _typingChannel?.unsubscribe();
      
      // Subscribe to typing events for this chat
      _typingChannel = supabase
          .channel('typing_${widget.chatId}_${DateTime.now().millisecondsSinceEpoch}')
          .onBroadcast(
            event: 'typing',
            callback: (payload, [ref]) {
              final data = payload as Map<String, dynamic>?;
              if (data != null && mounted) {
                final userId = data['user_id'] as String?;
                final isTyping = data['is_typing'] as bool? ?? false;
                
                // Only update if it's from the contact (not current user)
                final currentUser = ref.read(authStateProvider).user;
                if (userId != null && userId != currentUser?.id) {
                  setState(() {
                    _contactIsTyping = isTyping;
                  });
                  print('⌨️ Contact typing status: $isTyping');
                }
              }
            },
          )
          .subscribe((status, [error]) {
            if (status == RealtimeSubscribeStatus.subscribed) {
              print('✅ Typing listener subscribed for chat: ${widget.chatId}');
            } else if (status == RealtimeSubscribeStatus.timedOut) {
              print('⚠️ Typing subscription timed out, retrying...');
              Future.delayed(const Duration(seconds: 2), () {
                if (mounted) {
                  _setupTypingListener();
                }
              });
            } else if (status == RealtimeSubscribeStatus.channelError) {
              print('❌ Typing subscription error: $error');
            }
          });
      
      print('✅ Typing listener set up for chat: ${widget.chatId}');
    } catch (e) {
      print('⚠️ Error setting up typing listener: $e');
    }
  }

  /// Handle text changes to show typing indicator
  void _onTextChanged() {
    final currentUser = ref.read(authStateProvider).user;
    if (currentUser == null || _contactId == null) return;
    
    final hasText = _messageController.text.trim().isNotEmpty;
    
    // If user started typing and wasn't typing before
    if (hasText && !_isTyping) {
      _isTyping = true;
      _broadcastTyping(true);
      
      // Set timer to stop typing indicator after 3 seconds of no typing
      _stopTypingTimer?.cancel();
      _stopTypingTimer = Timer(const Duration(seconds: 3), () {
        if (_isTyping && mounted) {
          _isTyping = false;
          _broadcastTyping(false);
        }
      });
    }
    
    // Reset timer on each keystroke
    if (hasText) {
      _stopTypingTimer?.cancel();
      _stopTypingTimer = Timer(const Duration(seconds: 3), () {
        if (_isTyping && mounted) {
          _isTyping = false;
          _broadcastTyping(false);
        }
      });
    } else if (!hasText && _isTyping) {
      // User cleared text, stop typing indicator
      _isTyping = false;
      _broadcastTyping(false);
      _stopTypingTimer?.cancel();
    }
  }

  /// Broadcast typing status to the other user
  void _broadcastTyping(bool isTyping) {
    try {
      final currentUser = ref.read(authStateProvider).user;
      if (currentUser == null) return;
      
      _typingChannel?.sendBroadcastMessage(
        event: 'typing',
        payload: {
          'user_id': currentUser.id,
          'is_typing': isTyping,
          'chat_id': widget.chatId,
        },
      );
      
      print('⌨️ Broadcasted typing: $isTyping');
    } catch (e) {
      print('⚠️ Error broadcasting typing status: $e');
    }
  }

  // CALL FEATURES REMOVED - Voice and video calls have been removed from the app

  /// Enable selection mode on long press
  void _onMessageLongPress(String messageId) {
    HapticFeedback.mediumImpact();
    setState(() {
      _selectionMode = true;
      _selectedMessageIds.add(messageId);
    });
  }

  /// Toggle message selection
  void _toggleMessageSelection(String messageId) {
    setState(() {
      if (_selectedMessageIds.contains(messageId)) {
        _selectedMessageIds.remove(messageId);
        if (_selectedMessageIds.isEmpty) {
          _selectionMode = false;
        }
      } else {
        _selectedMessageIds.add(messageId);
      }
    });
  }

  /// Exit selection mode
  void _exitSelectionMode() {
    setState(() {
      _selectionMode = false;
      _selectedMessageIds.clear();
    });
  }

  /// Delete selected messages
  Future<void> _deleteSelectedMessages() async {
    final currentUser = ref.read(authStateProvider).user;
    if (currentUser == null) return;
    
    // Check if can delete for everyone (only for single message from current user)
    bool canDeleteForEveryone = false;
    if (_selectedMessageIds.length == 1) {
      final hybridRepo = ref.read(hybridChatRepositoryProvider);
      canDeleteForEveryone = await hybridRepo.canDeleteForEveryone(
        _selectedMessageIds.first, 
        currentUser.id,
      );
    }
    
    if (!mounted) return;
    
    // Show delete dialog
    await DeleteMessageDialog.show(
      context,
      messageCount: _selectedMessageIds.length,
      canDeleteForEveryone: canDeleteForEveryone,
      onDeleteForMe: () async {
        try {
          final messageCount = _selectedMessageIds.length;
          final messageIds = _selectedMessageIds.toList();
          
          print('🗑️ Deleting $messageCount messages for current user');
          print('📋 Message IDs: $messageIds');
          
          final hybridRepo = ref.read(hybridChatRepositoryProvider);
          await hybridRepo.deleteMultipleForMe(messageIds, currentUser.id);
          
          print('✅ Messages deleted successfully');
          
          if (!mounted) return;
          _exitSelectionMode();
          
          // Force refresh messages with delay to ensure server updated
          ref.invalidate(messagesProvider(widget.chatId));
          await Future.delayed(const Duration(milliseconds: 500));
          
          if (mounted) {
            // Force rebuild
            setState(() {});
            
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('$messageCount message${messageCount > 1 ? 's' : ''} deleted'),
                backgroundColor: Colors.green,
              ),
            );
          }
        } catch (e) {
          print('❌ Error deleting messages: $e');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Error: $e'),
                backgroundColor: Colors.red,
              ),
            );
          }
        }
      },
      onDeleteForEveryone: canDeleteForEveryone ? () async {
        try {
          print('🗑️ Deleting message for everyone: ${_selectedMessageIds.first}');
          
          final hybridRepo = ref.read(hybridChatRepositoryProvider);
          await hybridRepo.deleteMessageForEveryone(
            _selectedMessageIds.first,
            currentUser.id,
          );
          
          print('✅ Message deleted for everyone');
          
          if (!mounted) return;
          _exitSelectionMode();
          
          // Force refresh with delay
          ref.invalidate(messagesProvider(widget.chatId));
          await Future.delayed(const Duration(milliseconds: 500));
          
          if (mounted) {
            setState(() {});
            
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Message deleted for everyone'),
                backgroundColor: Colors.green,
              ),
            );
          }
        } catch (e) {
          print('❌ Error deleting message for everyone: $e');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Error: $e'),
                backgroundColor: Colors.red,
              ),
            );
          }
        }
      } : null,
    );
  }

  @override
  void dispose() {
    // Re-enable chat notifications when leaving this chat.
    EnhancedNotificationService.setActiveChatId(null);

    // Unsubscribe from real-time updates
    _messageChannel?.unsubscribe();
    _presenceChannel?.unsubscribe();
    _typingChannel?.unsubscribe();
    _stopTypingTimer?.cancel();
    _messageController.removeListener(_onTextChanged);
    _onlineStatusService?.dispose();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadContactInfo() async {
    try {
      final currentUser = ref.read(authStateProvider).user;
      if (currentUser == null) return;

      final chatRepo = ChatRepository(supabase);
      final details = await chatRepo.getChatDetails(widget.chatId, currentUser.id);
      
      if (!mounted) return;
      
      setState(() {
        _contactId = details['contactId'] as String?;
        _isVendor = details['isVendor'] as bool? ?? false;
        _isOnline = details['isOnline'] as bool?;
        _lastSeen = details['lastSeen'] as DateTime?;
      });
      
      print('📋 Loaded contact info: isOnline=$_isOnline, lastSeen=$_lastSeen');
      
      // Set up presence listener for online status updates
      if (_contactId != null) {
        _setupPresenceListener();
        
        // Also refresh online status immediately and periodically
        await _refreshOnlineStatus();
        
        // Set up periodic refresh every 30 seconds
        Timer.periodic(const Duration(seconds: 30), (timer) {
          if (!mounted) {
            timer.cancel();
            return;
          }
          _refreshOnlineStatus();
        });
      }
    } catch (e) {
      print('⚠️ Error loading contact info: $e');
    }
  }

  /// Refresh online status periodically
  Future<void> _refreshOnlineStatus() async {
    if (_contactId == null || !mounted) return;
    
    try {
      final response = await supabase
          .from('users')
          .select('is_online, last_seen')
          .eq('id', _contactId!)
          .maybeSingle();
      
      if (response != null && mounted) {
        final isOnline = response['is_online'] as bool? ?? false;
        final lastSeenStr = response['last_seen'] as String?;
        final lastSeen = lastSeenStr != null && lastSeenStr.isNotEmpty
            ? DateTime.tryParse(lastSeenStr)
            : null;
        
        if (mounted) {
          setState(() {
            _isOnline = isOnline;
            _lastSeen = lastSeen;
          });
          print('🔄 Refreshed online status: isOnline=$_isOnline, lastSeen=$_lastSeen');
        }
      } else {
        print('⚠️ No response when refreshing online status for user: $_contactId');
      }
    } catch (e) {
      print('⚠️ Error refreshing online status: $e');
    }
  }

  /// Get status text (online, last seen, or vendor info)
  String _getStatusText() {
    if (_isOnline == true) {
      return 'Online';
    } else if (_lastSeen != null) {
      final now = DateTime.now();
      final difference = now.difference(_lastSeen!);
      
      if (difference.inMinutes < 1) {
        return 'Last seen just now';
      } else if (difference.inMinutes < 60) {
        return 'Last seen ${difference.inMinutes} minutes ago';
      } else if (difference.inHours < 24) {
        return 'Last seen ${difference.inHours} hours ago';
      } else if (difference.inDays < 7) {
        return 'Last seen ${difference.inDays} days ago';
      } else {
        return 'Last seen ${DateFormat('MMM d').format(_lastSeen!)}';
      }
    } else if (_isVendor) {
      return 'Vendor • Tap for info';
    } else {
      return 'Tap for contact info';
    }
  }

  Future<void> _sendMessage() async {
    final content = _messageController.text.trim();
    if (content.isEmpty) return;

    // Clear input immediately for better UX
    _messageController.clear();

    try {
      final currentUser = ref.read(authStateProvider).user;
      if (currentUser == null) {
        throw Exception('User not authenticated');
      }

      // Create optimistic message immediately (WhatsApp-style)
      final localId = 'local_${DateTime.now().microsecondsSinceEpoch}';
      final optimisticMessage = ChatMessageModel(
        id: localId,
        chatId: widget.chatId,
        senderId: currentUser.id,
        type: MessageType.text,
        content: content,
        createdAt: DateTime.now(),
        messageStatus: 'sending',
        metadata: {'client_local_id': localId, 'optimistic': true},
      );

      // Add to local pending messages for immediate display
      if (mounted) {
        setState(() {
          _localPendingMessages.insert(0, optimisticMessage);
        });
      }

      // Scroll to bottom immediately
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }

      // Use HybridChatRepository for offline support
      final hybridRepo = ref.read(hybridChatRepositoryProvider);
      final sentMessage = await hybridRepo.sendTextMessage(
        widget.chatId,
        currentUser.id,
        content,
      );

      print('✅ Message sent (online or queued if offline)');

      // Update optimistic message with server response
      if (mounted) {
        setState(() {
          // Remove optimistic message
          _localPendingMessages.removeWhere((m) => m.id == localId);
          
          // If message was sent to server, it will appear via real-time subscription
          // If offline, keep it in pending with queued status
          if (sentMessage.messageStatus == 'queued' || sentMessage.messageStatus == 'pending') {
            _localPendingMessages.insert(0, sentMessage);
        }
        });
      }

      // If the message was actually sent ONLINE, refresh once so the UI
      // transitions from local `sending` -> server `sent` without requiring navigation.
      // (Realtime invalidation can happen before local DB is updated, leaving a clock icon.)
      if (mounted &&
          sentMessage.messageStatus != 'queued' &&
          sentMessage.messageStatus != 'pending') {
        ref.invalidate(messagesProvider(widget.chatId));
        }
      
      print('✅ Optimistic update complete');
    } catch (e) {
      print('❌ Error sending message: $e');
      
      // Mark the optimistic message as failed
      if (mounted) {
        setState(() {
          for (var i = 0; i < _localPendingMessages.length; i++) {
            final m = _localPendingMessages[i];
            final meta = Map<String, dynamic>.from(m.metadata ?? {});
            if (meta['optimistic'] == true) {
              meta['failed'] = true;
              meta['error'] = '$e';
              _localPendingMessages[i] = ChatMessageModel(
                id: m.id,
                chatId: m.chatId,
                senderId: m.senderId,
                type: m.type,
                content: m.content,
                createdAt: m.createdAt,
                messageStatus: 'failed',
                metadata: meta,
              );
            }
          }
        });
      }
      
      // Show error snackbar
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to send message: $e'),
            backgroundColor: Colors.red,
            action: SnackBarAction(
              label: 'Retry',
              textColor: Colors.white,
              onPressed: () {
        _messageController.text = content;
              },
            ),
          ),
        );
      }
    }
  }

  Future<void> _pickAndSendImage(ImageSource source) async {
    final currentUser = ref.read(authStateProvider).user;
    if (currentUser == null) return;

    try {
      final XFile? picked = await _imagePicker.pickImage(
        source: source,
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

      // ✅ WhatsApp-like optimistic message:
      // Show immediately with local file + uploading overlay.
      final localId = 'local_${DateTime.now().microsecondsSinceEpoch}';
      final optimistic = ChatMessageModel(
        id: localId,
        chatId: widget.chatId,
        senderId: currentUser.id,
        type: MessageType.image,
        createdAt: DateTime.now(),
        messageStatus: 'sending',
        metadata: <String, dynamic>{
          'local_path': picked.path,
          'uploading': true,
          'client_local_id': localId,
        },
      );
      if (mounted) {
        setState(() {
          _localPendingMessages.insert(0, optimistic);
        });
      }

      final mediaMetadata = await uploader.uploadImage(
        imageFile: file,
        chatId: widget.chatId,
        senderId: currentUser.id,
      );

      if (!mounted) return;

      // Ensure server message can be matched to this optimistic bubble.
      mediaMetadata['client_local_id'] = localId;
      mediaMetadata['uploading'] = false;

      await ref.read(chatStateProvider(widget.chatId).notifier).sendImageMessage(
            mediaMetadata: mediaMetadata,
          );

      // Ensure UI refreshes AFTER local DB has been updated with the server image message.
      // Otherwise the optimistic bubble can be removed by realtime before the provider
      // sees the cached server message, making the image "disappear" until navigation.
      if (mounted) {
        setState(() {
          _localPendingMessages.removeWhere((m) => m.id == localId);
        });
        ref.invalidate(messagesProvider(widget.chatId));
        ref.invalidate(chatListProvider);
      }

      Future.delayed(const Duration(milliseconds: 150), () {
        if (!mounted) return;
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (e) {
      // Mark the most recent optimistic upload as failed
      if (mounted && _localPendingMessages.isNotEmpty) {
        setState(() {
          for (var i = 0; i < _localPendingMessages.length; i++) {
            final m = _localPendingMessages[i];
            final meta = Map<String, dynamic>.from(m.metadata ?? {});
            if (meta['uploading'] == true) {
              meta['uploading'] = false;
              meta['failed'] = true;
              meta['error'] = '$e';
              _localPendingMessages[i] = ChatMessageModel(
                id: m.id,
                chatId: m.chatId,
                senderId: m.senderId,
                type: m.type,
                content: m.content,
                referenceId: m.referenceId,
                referenceType: m.referenceType,
                metadata: meta,
                isRead: m.isRead,
                createdAt: m.createdAt,
                deliveredAt: m.deliveredAt,
                readAt: m.readAt,
                messageStatus: m.messageStatus,
              );
              break;
            }
          }
        });
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to send photo: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showAttachmentMenu() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo, color: Colors.purple),
                title: const Text('Image'),
                onTap: () {
                  Navigator.pop(context);
                  _showImageSourceMenu();
                },
              ),
              if (_isVendor)
                ListTile(
                  leading: const Icon(Icons.inventory, color: Colors.orange),
                  title: const Text('View Catalog'),
                  onTap: () {
                    Navigator.pop(context);
                    if (_contactId != null) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => BrowseCatalogScreen(
                            vendorId: _contactId!,
                            chatId: widget.chatId,
                            vendorName: widget.contactName,
                          ),
                        ),
                      );
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Contact information not available'),
                          backgroundColor: Colors.red,
                        ),
                      );
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showImageSourceMenu() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt, color: Colors.blue),
                title: const Text('Camera'),
                onTap: () {
                  Navigator.pop(context);
                  _pickAndSendImage(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library, color: Colors.green),
                title: const Text('Gallery'),
                onTap: () {
                  Navigator.pop(context);
                  _pickAndSendImage(ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final messagesAsync = ref.watch(messagesProvider(widget.chatId));
    final authState = ref.watch(authStateProvider);
    final currentUser = authState.user;
    
    // Validate chatId
    if (widget.chatId.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Chat')),
        body: const Center(
          child: Text('Invalid chat ID'),
        ),
      );
    }
    
    final chatState = ref.watch(chatStateProvider(widget.chatId));

    return Scaffold(
      appBar: _selectionMode
          ? SelectionAppBar(
              selectedCount: _selectedMessageIds.length,
              onClose: _exitSelectionMode,
              onDelete: _deleteSelectedMessages,
            )
          : AppBar(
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
                      (widget.contactName.isNotEmpty 
                          ? widget.contactName.substring(0, 1) 
                          : 'U').toUpperCase(),
                      style: const TextStyle(fontSize: 16),
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: InkWell(
                onTap: () {
                  if (_contactId != null) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ContactDetailScreen(contactId: _contactId!),
                      ),
                    );
                  }
                },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            widget.contactName.isNotEmpty ? widget.contactName : 'Unknown',
                    style: const TextStyle(fontSize: 16),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (_isOnline == true) ...[
                          const SizedBox(width: 6),
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Colors.green,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                  ),
                  Text(
                      _contactIsTyping ? 'typing...' : _getStatusText(),
                    style: TextStyle(
                      fontSize: 12,
                        color: _contactIsTyping ? Colors.green : Colors.grey[600],
                        fontStyle: _contactIsTyping ? FontStyle.italic : FontStyle.normal,
                    ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                  ),
                ],
                ),
              ),
            ),
          ],
        ),
        actions: [
          // Call features removed - will be implemented later
          PopupMenuButton<String>(
            onSelected: (value) async {
              switch (value) {
                case 'view_catalog':
                  // Only available when the OTHER user is a vendor
                  if (!_isVendor) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Catalog is only available for vendor chats'),
                      ),
                    );
                    break;
                  }
                  if (_contactId != null) {
                    // Anyone can view catalog if contact has items
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => BrowseCatalogScreen(
                          vendorId: _contactId!,
                          chatId: widget.chatId,
                          vendorName: widget.contactName,
                        ),
                      ),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Contact information not available'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                  break;
                case 'view_contact':
                  if (_contactId != null) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ContactDetailScreen(contactId: _contactId!),
                      ),
                    );
                  } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Contact information not available'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                  break;
                case 'clear_chat':
                  _showClearChatDialog(context, ref);
                  break;
                case 'delete_chat':
                  _showDeleteChatDialog(context, ref);
                  break;
              }
            },
            itemBuilder: (context) => [
              if (_isVendor)
                const PopupMenuItem(
                  value: 'view_catalog',
                  child: Text('View Catalog'),
                ),
              const PopupMenuItem(
                value: 'view_contact',
                child: Text('Contact Info'),
              ),
              const PopupMenuItem(
                value: 'search',
                child: Text('Search in Chat'),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'clear_chat',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline, size: 20),
                    SizedBox(width: 8),
                    Text('Clear Chat'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'delete_chat',
                child: Row(
                  children: [
                    Icon(Icons.delete_forever, size: 20, color: Colors.red),
                    SizedBox(width: 8),
                    Text('Delete Chat', style: TextStyle(color: Colors.red)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // Connection status banner
          const ConnectionBanner(),
          
          // Messages list
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(messagesProvider(widget.chatId));
                // Wait for refresh to complete
                await ref.read(messagesProvider(widget.chatId).future);
              },
            child: messagesAsync.when(
              data: (messages) {
                // Deduplicate messages: remove server messages that match optimistic ones
                final filteredMessages = messages.where((serverMsg) {
                  // Check if this server message matches any optimistic message
                  return !_localPendingMessages.any((localMsg) {
                    // Match by content and sender (for text messages sent recently)
                    if (localMsg.content == serverMsg.content &&
                        localMsg.senderId == serverMsg.senderId &&
                        localMsg.type == serverMsg.type) {
                      // Convert both to UTC for fair comparison
                      final localUtc = localMsg.createdAt.toUtc();
                      final serverUtc = serverMsg.createdAt.toUtc();
                      
                      // If sent within 30 seconds, likely a duplicate
                      final timeDiff = serverUtc.difference(localUtc).abs();
                      return timeDiff.inSeconds < 30;
                    }
                    return false;
                  });
                }).toList();
                
                final allMessages = <ChatMessageModel>[
                  ..._localPendingMessages,
                  ...filteredMessages,
                ];

                if (allMessages.isEmpty) {
                  return _buildEmptyState();
                }

                  return Column(
                    children: [
                      // Typing indicator
                      if (_contactIsTyping)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.grey[200],
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          const _TypingDot(delay: 0),
                                          const SizedBox(width: 3),
                                          const _TypingDot(delay: 200),
                                          const SizedBox(width: 3),
                                          const _TypingDot(delay: 400),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '${widget.contactName.isNotEmpty ? widget.contactName : "Contact"} is typing...',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey[700],
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      // Messages list
                      Expanded(
                        child: ListView.builder(
                  controller: _scrollController,
                  reverse: true, // Latest messages at bottom
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  itemCount: allMessages.length,
                  itemBuilder: (context, index) {
                    final message = allMessages[index];
                    final isMe = message.senderId == currentUser?.id;
                    final showDate = _shouldShowDate(index, allMessages);

                    return Column(
                      children: [
                        if (showDate) _buildDateDivider(message.createdAt),
                        MessageSelectionWrapper(
                          message: message,
                          isMe: isMe,
                          selectionMode: _selectionMode,
                          isSelected: _selectedMessageIds.contains(message.id),
                          onLongPress: () => _onMessageLongPress(message.id),
                          onTap: () => _toggleMessageSelection(message.id),
                          child: message.type == MessageType.image
                              ? ImageMessageBubble(message: message, isMe: isMe)
                              : MessageBubble(
                                  message: message,
                                  isMe: isMe,
                                  context: context,
                                ),
                        ),
                      ],
                    );
                  },
                        ),
                      ),
                    ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline, size: 48, color: Colors.red),
                      const SizedBox(height: 16),
                      Text('Error loading messages: $error'),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () {
                          ref.invalidate(messagesProvider(widget.chatId));
                        },
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Message input
          Container(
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
                // Attachments (+): Image, Catalog (if vendor)
                IconButton(
                  icon: const Icon(Icons.add_circle_outline),
                  color: Colors.grey[700],
                  onPressed: chatState.isSending ? null : _showAttachmentMenu,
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

                const SizedBox(width: 4),

                // Quick camera (WhatsApp-like)
                IconButton(
                  icon: const Icon(Icons.camera_alt),
                  color: Colors.grey[700],
                  onPressed: chatState.isSending
                      ? null
                      : () => _pickAndSendImage(ImageSource.camera),
                ),

                // Send button
                Container(
                  decoration: BoxDecoration(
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
          ),
        ],
      ),
    );
  }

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
            'Send a message to start the conversation',
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[500],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateDivider(DateTime date) {
    final today = DateTime.now();
    final yesterday = today.subtract(const Duration(days: 1));
    final local = date.toLocal();
    final messageDate = DateTime(local.year, local.month, local.day);

    String dateText;
    if (messageDate == DateTime(today.year, today.month, today.day)) {
      dateText = 'Today';
    } else if (messageDate == DateTime(yesterday.year, yesterday.month, yesterday.day)) {
      dateText = 'Yesterday';
    } else {
      dateText = DateFormat.yMMMd().format(local);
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

  bool _shouldShowDate(int index, List<ChatMessageModel> messages) {
    if (index == messages.length - 1) return true;

    final currentMessage = messages[index];
    final previousMessage = messages[index + 1];

    final currentLocal = currentMessage.createdAt.toLocal();
    final currentDate = DateTime(currentLocal.year, currentLocal.month, currentLocal.day);

    final previousLocal = previousMessage.createdAt.toLocal();
    final previousDate = DateTime(previousLocal.year, previousLocal.month, previousLocal.day);

    return currentDate != previousDate;
  }

  void _showClearChatDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear Chat'),
        content: const Text(
          'Are you sure you want to clear all messages from this chat? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              await _clearChat(context);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.orange),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }

  void _showDeleteChatDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Chat'),
        content: const Text(
          'Are you sure you want to delete this chat? All messages will be permanently deleted. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              await _deleteChat(context);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Future<void> _clearChat(BuildContext context) async {
    try {
      if (!mounted) return;
      final currentUser = ref.read(authStateProvider).user;
      if (currentUser == null) return;
      
      final hybridRepo = ref.read(hybridChatRepositoryProvider);
      await hybridRepo.clearChatForMe(widget.chatId, currentUser.id);

      // Refresh messages
      if (!mounted) return;
      ref.invalidate(messagesProvider(widget.chatId));
      
      if (mounted && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Chat cleared for you'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error clearing chat: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _deleteChat(BuildContext context) async {
    try {
      print('🗑️ Deleting chat for current user: ${widget.chatId}');
      if (!mounted) return;
      final currentUser = ref.read(authStateProvider).user;
      if (currentUser == null) return;
      
      // Capture context helpers BEFORE any async operations
      final hybridRepo = ref.read(hybridChatRepositoryProvider);
      final navigator = Navigator.of(context);
      final messenger = ScaffoldMessenger.of(context);
      
      // Use clearChatForMe - only removes messages for current user
      // Other user will still have the chat and messages
      await hybridRepo.clearChatForMe(widget.chatId, currentUser.id);
      
      print('✅ Chat deleted for current user (other user still has it)');
      
      if (!mounted) return;

      // IMPORTANT: invalidate BEFORE popping.
      // Calling ref after pop/dispose can throw: "Cannot use ref after the widget was disposed."
      ref.invalidate(chatListProvider);
      
      navigator.pop();

      // Show snackbar via captured messenger (doesn't require ref)
      messenger.showSnackBar(
              const SnackBar(
          content: Text('Chat deleted for you'),
                backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
              ),
            );
    } catch (e) {
      print('❌ Error deleting chat: $e');
      if (mounted && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error deleting chat: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}

/// Animated typing indicator dot
class _TypingDot extends StatefulWidget {
  final int delay;

  const _TypingDot({required this.delay});

  @override
  State<_TypingDot> createState() => _TypingDotState();
}

class _TypingDotState extends State<_TypingDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _animation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
    
    // Start animation after delay
    Future.delayed(Duration(milliseconds: widget.delay), () {
      if (mounted) {
        _controller.repeat(reverse: true);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Opacity(
          opacity: 0.3 + (_animation.value * 0.7),
          child: Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: Colors.grey,
              shape: BoxShape.circle,
            ),
          ),
        );
      },
    );
  }
}
