import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../../shared/models/chat_message_model.dart';
import '../../data/chat_repository.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

/// Provider for chat repository
final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository(supabase);
});

/// Chat messages provider for a specific chat
final chatMessagesProvider = FutureProvider.autoDispose.family<List<ChatMessageModel>, String>((ref, chatId) async {
  final chatRepo = ref.watch(chatRepositoryProvider);
  return chatRepo.getMessages(chatId);
});

/// Chat state provider for managing sending and read status
final newChatStateProvider = StateNotifierProvider.family<NewChatStateNotifier, NewChatState, String>((ref, chatId) {
  final chatRepo = ref.read(chatRepositoryProvider);
  final userId = ref.read(authStateProvider).user?.id ?? '';
  return NewChatStateNotifier(chatRepo, chatId, userId);
});

/// New chat state
class NewChatState {
  final bool isSending;
  final String? error;

  NewChatState({
    this.isSending = false,
    this.error,
  });

  NewChatState copyWith({
    bool? isSending,
    String? error,
  }) {
    return NewChatState(
      isSending: isSending ?? this.isSending,
      error: error,
    );
  }
}

/// New chat state notifier
class NewChatStateNotifier extends StateNotifier<NewChatState> {
  final ChatRepository _chatRepo;
  final String _chatId;
  final String _userId;

  NewChatStateNotifier(this._chatRepo, this._chatId, this._userId)
      : super(NewChatState());

  /// Send text message
  Future<void> sendMessage(String content) async {
    state = state.copyWith(isSending: true, error: null);

    try {
      await _chatRepo.sendTextMessage(_chatId, _userId, content);
      state = state.copyWith(isSending: false);
    } catch (e) {
      state = state.copyWith(isSending: false, error: e.toString());
      print('❌ Error in sendMessage: $e');
      rethrow; // Re-throw so UI can handle it
    }
  }

  /// Send image message (photo only)
  Future<void> sendImageMessage({
    required Map<String, dynamic> mediaMetadata,
    String? caption,
  }) async {
    state = state.copyWith(isSending: true, error: null);

    try {
      await _chatRepo.sendImageMessage(
        _chatId,
        _userId,
        mediaMetadata: mediaMetadata,
        caption: caption,
      );
      state = state.copyWith(isSending: false);
    } catch (e) {
      state = state.copyWith(isSending: false, error: e.toString());
      print('❌ Error in sendImageMessage: $e');
      rethrow;
    }
  }

  /// Mark all messages as read
  Future<void> markAsRead() async {
    try {
      await _chatRepo.markChatAsRead(_chatId, _userId);
      
      // Also mark individual messages as read
      final messages = await _chatRepo.getMessages(_chatId);
      for (final message in messages) {
        if (message.senderId != _userId && !message.isReadStatus) {
          await _chatRepo.markMessageAsRead(
            message.id,
            currentUserId: _userId,
          );
        }
      }
    } catch (e) {
      print('Error marking as read: $e');
    }
  }
}
