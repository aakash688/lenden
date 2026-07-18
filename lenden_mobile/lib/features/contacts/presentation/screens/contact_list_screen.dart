import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../../../shared/widgets/empty_state_widget.dart';
import '../../../../../shared/widgets/loading_widget.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../shared/models/user_model.dart';
import '../providers/contact_provider.dart';
import 'add_contact_screen.dart';
import 'qr_scanner_screen.dart';
import '../../../chat/data/chat_repository.dart';
import '../../../chat/presentation/screens/chat_screen.dart';
import '../../../../core/config/supabase_config.dart';

/// Contact list screen
class ContactListScreen extends ConsumerWidget {
  const ContactListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contactsAsync = ref.watch(contactListProvider);
    final currentUser = ref.watch(authStateProvider).user;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Contacts'),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code),
            onPressed: () {
              _showMyQRCode(context, currentUser);
            },
          ),
        ],
      ),
      body: contactsAsync.when(
        data: (contacts) {
          if (contacts.isEmpty) {
            return const EmptyStateWidget(
              icon: Icons.contacts,
              title: 'No contacts yet',
              subtitle: 'Add contacts to start chatting',
            );
          }

          return ListView.builder(
            itemCount: contacts.length,
            itemBuilder: (context, index) {
              final contact = contacts[index];
              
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
                trailing: IconButton(
                  icon: const Icon(Icons.chat),
                  onPressed: () async {
                    await _createChatAndNavigate(context, ref, contact);
                  },
                ),
                onTap: () {
                  _showContactActions(context, ref, contact);
                },
              );
            },
          );
        },
        loading: () => const LoadingWidget(message: 'Loading contacts...'),
        error: (error, stack) => Center(child: Text('Error: $error')),
      ),
      floatingActionButton: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FloatingActionButton(
            heroTag: 'scan_qr',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const QRScannerScreen()),
              );
            },
            child: const Icon(Icons.qr_code_scanner),
          ),
          const SizedBox(height: 16),
          FloatingActionButton.extended(
            heroTag: 'add_contact',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AddContactScreen()),
              );
            },
            icon: const Icon(Icons.add),
            label: const Text('Add Contact'),
          ),
        ],
      ),
    );
  }

  void _showMyQRCode(BuildContext context, UserModel? user) {
    if (user == null) return;

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('My QR Code'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              QrImageView(
                data: user.id,
                version: QrVersions.auto,
                size: 200.0,
              ),
              const SizedBox(height: 16),
              Text(
                user.businessName ?? 'Unknown',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(user.phone),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  void _showContactActions(BuildContext context, WidgetRef ref, UserModel contact) {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.chat),
                title: const Text('Start Chat'),
                onTap: () async {
                  Navigator.pop(context);
                  await _createChatAndNavigate(context, ref, contact);
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete, color: Colors.red),
                title: const Text('Remove Contact'),
                onTap: () async {
                  Navigator.pop(context);
                  final currentUser = ref.read(authStateProvider).user;
                  if (currentUser != null) {
                    await ref
                        .read(contactStateProvider.notifier)
                        .removeContact(currentUser.id, contact.id);
                    ref.invalidate(contactListProvider);
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _createChatAndNavigate(BuildContext context, WidgetRef ref, UserModel contact) async {
    final currentUser = ref.read(authStateProvider).user;
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please log in to start a chat'),
          backgroundColor: Colors.red,
        ),
      );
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
      final chat = await chatRepo.createChat(currentUser.id, contact.id);

      if (!context.mounted) return;
      Navigator.pop(context); // Close loading

      // Get contact info
      final contactName = contact.businessName ?? contact.displayName ?? contact.phone ?? 'Unknown';
      final contactPhotoUrl = contact.profilePhotoUrl;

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
      if (!context.mounted) return;
      Navigator.pop(context); // Close loading
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error creating chat: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}
