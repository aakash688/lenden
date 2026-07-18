import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../shared/models/chat_model.dart';
import '../../data/chat_repository.dart';
import '../../data/saved_contacts_manager.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../contacts/presentation/providers/contact_provider.dart';
import '../../../../shared/models/user_model.dart';
import 'chat_screen.dart';
import 'contact_sync_screen.dart';
import 'direct_dial_screen.dart';
import 'saved_contacts_screen.dart';
import '../../../contacts/presentation/screens/qr_scanner_screen.dart';

/// Saved contacts stored locally (same list used by Saved Contacts screen)
final savedContactsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  return SavedContactsManager.getAllContacts();
});

/// Provider for chat list
final chatListProvider = FutureProvider.autoDispose<List<ChatModel>>((ref) async {
  final user = ref.watch(authStateProvider).user;
  if (user == null) return [];
  
  final chatRepo = ChatRepository(supabase);
  return chatRepo.getUserChats(user.id);
});

/// Chat list screen - WhatsApp-like interface
class ChatListScreen extends ConsumerStatefulWidget {
  const ChatListScreen({super.key});

  @override
  ConsumerState<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends ConsumerState<ChatListScreen> {
  RealtimeChannel? _chatListChannel;
  final Set<String> _knownChatIds = <String>{};
  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim().toLowerCase();
      });
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _setupRealtimeListener();
    });
  }

  void _setupRealtimeListener() {
    try {
      final user = ref.read(authStateProvider).user;
      if (user == null) return;

      // Unsubscribe from any existing channel first
      _chatListChannel?.unsubscribe();
      
      // Subscribe to real-time updates for chat_messages
      // This will refresh the chat list when new messages arrive
      _chatListChannel = supabase
          .channel('chat_list_updates_${user.id}_${DateTime.now().millisecondsSinceEpoch}')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'chat_messages',
            callback: (payload) async {
              print('📨 New message detected, checking if should refresh chat list');
              
              // Get sender ID from the new message
              final senderId = payload.newRecord['sender_id'] as String?;
              final messageId = payload.newRecord['id'] as String?;
              final chatId = payload.newRecord['chat_id'] as String?;
              final currentUserId = user.id;
              
              // Only refresh chat list if message is from OTHER user (not from current user)
              // This prevents showing notification count for sender
              if (senderId != null && senderId != currentUserId) {
                // ✅ Delivered (double tick) support:
                // If the receiver's app is open (even on chat list), we mark incoming
                // messages as delivered. We do NOT mark as read here.
                if (messageId != null && chatId != null && _knownChatIds.contains(chatId)) {
                  try {
                    final chatRepo = ChatRepository(supabase);
                    await chatRepo.markMessageAsDelivered(
                      messageId,
                      currentUserId: currentUserId,
                    );
                    print('✅ Marked message as delivered from chat list: $messageId');
                  } catch (e) {
                    print('⚠️ Failed to mark delivered from chat list: $e');
                  }
                }

                print('✅ Message from other user, refreshing chat list');
                if (mounted) {
                  ref.invalidate(chatListProvider);
                }
              } else {
                print('⚠️ Message from current user, NOT refreshing chat list (prevents false notification)');
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'chats',
            callback: (payload) {
              print('💬 Chat updated, refreshing chat list');
              // Refresh chat list when chat is updated (last_message, etc.)
              if (mounted) {
                ref.invalidate(chatListProvider);
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'chat_messages',
            callback: (payload) {
              print('📨 Message status updated, refreshing chat list');
              // Refresh when message status changes (read/delivered)
              if (mounted) {
                ref.invalidate(chatListProvider);
              }
            },
          )
          .subscribe((status, [error]) {
            if (status == RealtimeSubscribeStatus.subscribed) {
              print('✅ Real-time subscription active for chat list');
            } else if (status == RealtimeSubscribeStatus.timedOut) {
              print('⚠️ Real-time subscription timed out for chat list');
              // Retry subscription
              Future.delayed(const Duration(seconds: 2), () {
                if (mounted) {
                  _setupRealtimeListener();
                }
              });
            } else if (status == RealtimeSubscribeStatus.channelError) {
              print('❌ Real-time subscription error for chat list: $error');
            }
          });

      print('✅ Real-time listener set up for chat list');
    } catch (e) {
      print('⚠️ Error setting up real-time listener: $e');
    }
  }

  @override
  void dispose() {
    _chatListChannel?.unsubscribe();
    _searchController.dispose();
    super.dispose();
  }

  bool _matchesContact(UserModel contact, String queryLower) {
    final name = contact.displayName.toLowerCase();
    if (name.contains(queryLower)) return true;

    final qDigits = _digitsOnly(queryLower);
    if (qDigits.isEmpty) return false;
    return _phoneDigitsMatch(contact.phone, qDigits);
  }

  String _digitsOnly(String input) => input.replaceAll(RegExp(r'[^0-9]'), '');

  bool _phoneDigitsMatch(String phone, String queryDigits) {
    final phoneDigits = _digitsOnly(phone);
    if (phoneDigits.isEmpty || queryDigits.isEmpty) return false;

    // match anywhere (handles +91, spaces, etc.)
    if (phoneDigits.contains(queryDigits)) return true;

    // Also match last-10 digits (common for Indian numbers)
    final phoneLast10 =
        phoneDigits.length > 10 ? phoneDigits.substring(phoneDigits.length - 10) : phoneDigits;
    final queryLast10 = queryDigits.length > 10
        ? queryDigits.substring(queryDigits.length - 10)
        : queryDigits;
    return phoneLast10.contains(queryLast10);
  }

  Future<void> _startChatWithUser({
    required String otherUserId,
    required String contactName,
    String? contactPhotoUrl,
  }) async {
    final currentUser = ref.read(authStateProvider).user;
    if (currentUser == null) return;

    try {
      // Show loading
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(child: CircularProgressIndicator()),
      );

      final chatRepo = ChatRepository(supabase);
      final chat = await chatRepo.createChat(currentUser.id, otherUserId);

      if (!mounted) return;
      Navigator.pop(context); // Close loading dialog

      // Exit search so the user doesn't see stale results when coming back
      setState(() {
        _isSearching = false;
        _searchController.clear();
      });

      // Ensure chat list updates (e.g., new chat row appears)
      ref.invalidate(chatListProvider);

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            chatId: chat['id'] as String,
            contactName: contactName,
            contactPhotoUrl: contactPhotoUrl,
          ),
        ),
      );
    } catch (e) {
      // Close loading dialog if still open
      if (mounted) {
        try {
          if (Navigator.of(context, rootNavigator: true).canPop()) {
            Navigator.of(context, rootNavigator: true).pop();
          }
        } catch (_) {
          // ignore
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error starting chat: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showNewChatOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Start New Chat',
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 24),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.blue[100],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.contacts, color: Colors.blue[700]),
              ),
              title: Text(
                'Saved Contacts',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Chat with synced contacts',
                style: GoogleFonts.poppins(fontSize: 12),
              ),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SavedContactsScreen()),
                );
              },
            ),
            const Divider(),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.green[100],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.dialpad, color: Colors.green[700]),
              ),
              title: Text(
                'Enter Phone Number',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Start chat with any number',
                style: GoogleFonts.poppins(fontSize: 12),
              ),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const DirectDialScreen()),
                );
              },
            ),
            const Divider(),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.orange[100],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.sync, color: Colors.orange[700]),
              ),
              title: Text(
                'Sync Contacts',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Find who\'s on LenDen',
                style: GoogleFonts.poppins(fontSize: 12),
              ),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ContactSyncScreen()),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  List<ChatModel> _filterChats(List<ChatModel> chats) {
    if (_searchQuery.isEmpty) {
      return chats;
    }
    
    final qDigits = _digitsOnly(_searchQuery);
    return chats.where((chat) {
      final contactName = (chat.contactName ?? '').toLowerCase();
      if (contactName.contains(_searchQuery)) return true;

      // Phone matching: allow searching by digits (handles +91/spaces/etc.)
      if (qDigits.isNotEmpty) {
        return _phoneDigitsMatch(chat.contactPhone ?? '', qDigits);
      }
      return false;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final chatsAsync = ref.watch(chatListProvider);
    final contactsAsync = ref.watch(contactListProvider);
    final savedContactsAsync = ref.watch(savedContactsProvider);
    final currentUser = ref.watch(authStateProvider).user;

    return Scaffold(
      appBar: _isSearching
          ? AppBar(
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () {
                  setState(() {
                    _isSearching = false;
                    _searchController.clear();
                  });
                },
              ),
              title: TextField(
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Search by name...',
                  border: InputBorder.none,
                  hintStyle: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                cursorColor: Theme.of(context).colorScheme.primary,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 18,
                ),
              ),
              actions: [
                if (_searchController.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _searchController.clear();
                    },
                  ),
              ],
            )
          : AppBar(
              title: const Text('Chats'),
              actions: [
                IconButton(
                  icon: const Icon(Icons.qr_code_scanner),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const QRScannerScreen()),
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: () {
                    setState(() {
                      _isSearching = true;
                    });
                    // Refresh both sources once when starting search.
                    ref.invalidate(contactListProvider);
                    ref.invalidate(savedContactsProvider);
                  },
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showNewChatOptions(context),
        child: const Icon(Icons.message),
      ),
      body: chatsAsync.when(
        data: (chats) {
          // Keep a local cache of chat IDs
          _knownChatIds
            ..clear()
            ..addAll(chats.map((c) => c.id));

          // Filter chats based on search query
          final filteredChats = _filterChats(chats);

          final isSearchActive = _isSearching && _searchQuery.isNotEmpty;
          if (!isSearchActive && chats.isEmpty) {
            return _buildEmptyState(context);
          }

          // Searching: show results from BOTH existing chats + saved contacts (without chat yet)
          if (isSearchActive) {
            final uid = currentUser?.id;
            final existingContactIds = <String>{};
            if (uid != null) {
              for (final chat in chats) {
                existingContactIds.add(chat.getOtherUserId(uid));
              }
            }

            return contactsAsync.when(
              data: (contacts) {
                return savedContactsAsync.when(
                  data: (saved) {
                    final queryLower = _searchQuery;
                    final qDigits = _digitsOnly(queryLower);

                    // 1) Server contacts (contacts table)
                    final serverContactMatches = contacts
                        .where((c) => c.id.isNotEmpty)
                        .where((c) => uid == null || c.id != uid)
                        .where((c) => _matchesContact(c, queryLower))
                        .where((c) => !existingContactIds.contains(c.id))
                        .toList();

                    // 2) Saved Contacts (local, from SavedContactsManager)
                    // This is what users see in "Saved Contacts" screen.
                    final savedMatches = saved.where((raw) {
                      final userId = (raw['userId'] as String?) ?? '';
                      if (userId.isEmpty) return false;
                      if (uid != null && userId == uid) return false;
                      if (existingContactIds.contains(userId)) return false;

                      final name = ((raw['name'] as String?) ?? '').toLowerCase();
                      final phone = (raw['phone'] as String?) ?? '';

                      if (name.contains(queryLower)) return true;
                      if (qDigits.isNotEmpty && _phoneDigitsMatch(phone, qDigits)) return true;
                      return false;
                    }).toList();

                    // Dedupe contacts by userId across sources (prefer SavedContacts data for display)
                    final byUserId = <String, Map<String, dynamic>>{};
                    for (final m in savedMatches) {
                      final id = (m['userId'] as String?) ?? '';
                      if (id.isNotEmpty) byUserId[id] = m;
                    }
                    for (final c in serverContactMatches) {
                      if (!byUserId.containsKey(c.id)) {
                        byUserId[c.id] = {
                          'userId': c.id,
                          'name': c.displayName,
                          'phone': c.phone,
                          'photoUrl': c.profilePhotoUrl,
                        };
                      }
                    }

                    final mergedContacts = byUserId.values.toList()
                      ..sort((a, b) {
                        final an = ((a['name'] as String?) ?? '').toLowerCase();
                        final bn = ((b['name'] as String?) ?? '').toLowerCase();
                        return an.compareTo(bn);
                      });

                    if (filteredChats.isEmpty && mergedContacts.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.search_off, size: 64, color: Colors.grey[400]),
                            const SizedBox(height: 16),
                            Text(
                              'No results found',
                              style: TextStyle(
                                fontSize: 18,
                                color: Colors.grey[600],
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Try searching with a different name or phone',
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey[500],
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    final widgets = <Widget>[];

                    if (filteredChats.isNotEmpty) {
                      widgets.add(
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                          child: Text(
                            'Chats',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.grey[700],
                            ),
                          ),
                        ),
                      );
                      widgets.addAll(filteredChats.map((c) => _ChatListTile(chat: c)));
                    }

                    if (mergedContacts.isNotEmpty) {
                      widgets.add(
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                          child: Text(
                            'Contacts',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.grey[700],
                            ),
                          ),
                        ),
                      );
                      widgets.addAll(
                        mergedContacts.map((raw) {
                          final userId = (raw['userId'] as String?) ?? '';
                          final name = (raw['name'] as String?) ?? 'Unknown';
                          final phone = (raw['phone'] as String?) ?? '';
                          final photoUrl = raw['photoUrl'] as String?;

                          return ListTile(
                            leading: CircleAvatar(
                              radius: 22,
                              backgroundImage:
                                  photoUrl != null ? NetworkImage(photoUrl) : null,
                              child: photoUrl == null
                                  ? Text(
                                      name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'U',
                                      style: const TextStyle(fontWeight: FontWeight.bold),
                                    )
                                  : null,
                            ),
                            title: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              phone,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: const Icon(Icons.chat_bubble_outline),
                            onTap: () => _startChatWithUser(
                              otherUserId: userId,
                              contactName: name,
                              contactPhotoUrl: photoUrl,
                            ),
                          );
                        }),
                      );
                    }

                    return ListView(children: widgets);
                  },
                  loading: () => ListView.builder(
                    itemCount: filteredChats.length,
                    itemBuilder: (context, index) => _ChatListTile(chat: filteredChats[index]),
                  ),
                  error: (error, stack) => Center(child: Text('Error loading saved contacts: $error')),
                );
              },
              loading: () => ListView.builder(
                itemCount: filteredChats.length,
                itemBuilder: (context, index) => _ChatListTile(chat: filteredChats[index]),
              ),
              error: (error, stack) => Center(child: Text('Error loading contacts: $error')),
            );
          }

          // Not searching: show only chats (current behavior)
          return ListView.builder(
            itemCount: filteredChats.length,
            itemBuilder: (context, index) {
              final chat = filteredChats[index];
              return _ChatListTile(chat: chat);
            },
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
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => ref.refresh(chatListProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.chat_bubble_outline,
            size: 80,
            color: Colors.grey[400],
          ),
          const SizedBox(height: 16),
          Text(
            'No chats yet',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: Colors.grey[600],
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'Scan a vendor QR code or search\nto start a conversation',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.grey[500],
                ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// Individual chat list tile
class _ChatListTile extends StatelessWidget {
  final ChatModel chat;

  const _ChatListTile({required this.chat});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: CircleAvatar(
        radius: 25,
        backgroundImage: chat.contactPhotoUrl != null
            ? NetworkImage(chat.contactPhotoUrl!)
            : null,
        child: chat.contactPhotoUrl == null
            ? Text(
                _getInitials(chat.contactName ?? 'U'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              )
            : null,
      ),
      title: Text(
        chat.contactName ?? chat.contactPhone ?? 'Unknown',
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 16,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Row(
        children: [
          if (chat.lastMessage?.isNotEmpty == true)
            Expanded(
              child: Text(
                chat.lastMessage!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: chat.unreadCount > 0 ? Colors.black87 : Colors.grey[600],
                  fontWeight: chat.unreadCount > 0 ? FontWeight.w500 : FontWeight.normal,
                ),
              ),
            ),
        ],
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            _formatTime(chat.lastMessageAt),
            style: TextStyle(
              fontSize: 12,
              color: chat.unreadCount > 0 ? Colors.green : Colors.grey[600],
              fontWeight: chat.unreadCount > 0 ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          const SizedBox(height: 4),
          if (chat.unreadCount > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: const BoxDecoration(
                color: Colors.green,
                shape: BoxShape.circle,
              ),
              constraints: const BoxConstraints(
                minWidth: 20,
                minHeight: 20,
              ),
              child: Text(
                chat.unreadCount > 99 ? '99+' : '${chat.unreadCount}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
      onTap: () {
        // Validate chat ID before navigation
        if (chat.id.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Invalid chat ID'),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }

        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChatScreen(
              chatId: chat.id,
              contactName: chat.contactName ?? chat.contactPhone ?? 'Unknown',
              contactPhotoUrl: chat.contactPhotoUrl,
            ),
          ),
        );
      },
    );
  }

  String _getInitials(String name) {
    final parts = name.trim().split(' ');
    if (parts.isEmpty) return 'U';
    if (parts.length == 1) return parts[0].substring(0, 1).toUpperCase();
    return (parts[0].substring(0, 1) + parts[1].substring(0, 1)).toUpperCase();
  }

  String _formatTime(DateTime? time) {
    if (time == null) return '';

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final messageDate = DateTime(time.year, time.month, time.day);

    if (messageDate == today) {
      // Today: show time
      return DateFormat.jm().format(time);
    } else if (messageDate == yesterday) {
      // Yesterday
      return 'Yesterday';
    } else if (now.difference(time).inDays < 7) {
      // This week: show day name
      return DateFormat.E().format(time);
    } else {
      // Older: show date
      return DateFormat.MMMd().format(time);
    }
  }
}
