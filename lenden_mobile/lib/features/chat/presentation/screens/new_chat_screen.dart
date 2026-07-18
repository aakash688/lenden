import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/chat_repository.dart';
import '../screens/chat_screen.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../contacts/presentation/providers/contact_provider.dart';

/// New chat screen - Select contact and create chat
class NewChatScreen extends ConsumerStatefulWidget {
  const NewChatScreen({super.key});

  @override
  ConsumerState<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends ConsumerState<NewChatScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final contactsAsync = ref.watch(contactListProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('New Chat'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              decoration: const InputDecoration(
                hintText: 'Search contacts',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) {
                setState(() {});
              },
            ),
          ),
          Expanded(
            child: contactsAsync.when(
              data: (contacts) {
                if (contacts.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.contacts, size: 64, color: Colors.grey),
                        SizedBox(height: 16),
                        Text('No contacts yet'),
                        SizedBox(height: 8),
                        Text('Add contacts to start chatting'),
                      ],
                    ),
                  );
                }

                // Filter contacts based on search
                final filteredContacts = _searchController.text.isEmpty
                    ? contacts
                    : contacts.where((c) =>
                        (c.businessName ?? '').toLowerCase().contains(
                          _searchController.text.toLowerCase(),
                        ) ||
                        c.phone.contains(_searchController.text)).toList();

                if (filteredContacts.isEmpty) {
                  return const Center(child: Text('No contacts found'));
                }

                return ListView.builder(
                  itemCount: filteredContacts.length,
                  itemBuilder: (context, index) {
                    final contact = filteredContacts[index];
                    
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundImage: contact.profilePhotoUrl != null
                            ? NetworkImage(contact.profilePhotoUrl!)
                            : null,
                        child: contact.profilePhotoUrl == null
                            ? Text((contact.businessName ?? 'U')[0].toUpperCase())
                            : null,
                      ),
                      title: Text(contact.businessName ?? 'Unknown'),
                      subtitle: Text(contact.phone),
                      onTap: () async {
                        await _createChatAndNavigate(context, ref, contact.id);
                      },
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => Center(child: Text('Error: $error')),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _createChatAndNavigate(
    BuildContext context,
    WidgetRef ref,
    String contactUserId,
  ) async {
    final currentUser = ref.read(authStateProvider).user;
    if (currentUser == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please log in to start a chat'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    try {
      // Show loading
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: CircularProgressIndicator(),
        ),
      );

      // Create chat using ChatRepository
      final chatRepo = ChatRepository(supabase);
      final chat = await chatRepo.createChat(currentUser.id, contactUserId);

      if (!mounted) return;
      Navigator.pop(context); // Close loading

      // Get contact info - use proper column names
      String contactName = 'Unknown';
      String? contactPhotoUrl;

      try {
        final contactResponse = await supabase
            .from('users')
            .select('business_name, owner_name, phone, profile_photo_url, role')
            .eq('id', contactUserId)
            .single();

        // Use displayName logic: business_name > owner_name > phone
        contactName = contactResponse['business_name'] as String? ??
            contactResponse['owner_name'] as String? ??
            contactResponse['phone'] as String? ??
            'Unknown';
        contactPhotoUrl = contactResponse['profile_photo_url'] as String?;
      } catch (e) {
        print('⚠️ Warning: Failed to fetch contact info: $e');
        // Continue with default values
      }

      if (!mounted) return;
      Navigator.pop(context); // Close new chat screen

      // Navigate to chat screen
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
      print('❌ Error creating chat: $e');
      if (!mounted) return;
      
      // Close any open dialogs
      Navigator.popUntil(context, (route) => route.isFirst || !route.willHandlePopInternally);
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error creating chat: ${e.toString()}'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }
}
