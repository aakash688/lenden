import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/contact_sync_service.dart';
import '../../data/chat_repository.dart';
import '../../data/saved_contacts_manager.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

/// Saved Contacts Screen - View and chat with previously synced contacts
class SavedContactsScreen extends ConsumerStatefulWidget {
  const SavedContactsScreen({super.key});

  @override
  ConsumerState<SavedContactsScreen> createState() => _SavedContactsScreenState();
}

class _SavedContactsScreenState extends ConsumerState<SavedContactsScreen> {
  List<RegisteredContact> _savedContacts = [];
  bool _isLoading = true;
  
  @override
  void initState() {
    super.initState();
    _loadSavedContacts();
  }
  
  Future<void> _loadSavedContacts() async {
    setState(() => _isLoading = true);
    
    try {
      final contactsList = await SavedContactsManager.getAllContacts();
      
      setState(() {
        _savedContacts = contactsList.map((contact) {
          return RegisteredContact(
            userId: contact['userId'],
            phone: contact['phone'],
            name: contact['name'],
            photoUrl: contact['photoUrl'],
            isVendor: contact['isVendor'] ?? false,
          );
        }).toList();
      });
    } catch (e) {
      print('Error loading saved contacts: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }
  
  Future<void> _refreshContacts() async {
    try {
      final service = ContactSyncService(SupabaseConfig.client);
      final result = await service.syncContacts();
      
      // Contacts are auto-saved by the service, just reload
      await _loadSavedContacts();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ Found ${result.onLenDen.length} contacts on LenDen'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error syncing: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
  
  Future<void> _startChat(RegisteredContact contact) async {
    final currentUser = ref.read(authStateProvider).user;
    if (currentUser == null) return;

    if (contact.userId == currentUser.id) {
      _showNiceErrorDialog(
        title: 'Cannot message yourself',
        message: 'This contact is your own account. Please select another contact.',
      );
      return;
    }
    
    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(child: CircularProgressIndicator()),
      );
      
      final chatRepo = ChatRepository(SupabaseConfig.client);
      final chat = await chatRepo.getOrCreateChat(currentUser.id, contact.userId);
      
      if (!mounted) return;
      Navigator.pop(context); // Close loading
      
      Navigator.pushReplacementNamed(
        context,
        '/chat-detail',
        arguments: {
          'chatId': chat.id,
          'contactName': contact.name,
          'contactPhotoUrl': contact.photoUrl,
        },
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);

      final msg = e.toString();
      if (msg.contains('SELF_CHAT')) {
        _showNiceErrorDialog(
          title: 'Cannot message yourself',
          message: 'Please select a different contact to start a chat.',
        );
        return;
      }
      if (msg.contains('SESSION_EXPIRED')) {
        _showNiceErrorDialog(
          title: 'Session expired',
          message: 'Please log in again and retry.',
        );
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to start chat: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showNiceErrorDialog({
    required String title,
    required String message,
  }) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.info_outline, color: Colors.orange[700]),
            const SizedBox(width: 12),
            Expanded(child: Text(title)),
          ],
        ),
        content: Text(message),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
  
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Saved Contacts',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _refreshContacts,
            tooltip: 'Sync Contacts',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _savedContacts.isEmpty
              ? _buildEmptyState()
              : _buildContactsList(),
    );
  }
  
  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.contacts_outlined, size: 100, color: Colors.grey[400]),
            const SizedBox(height: 24),
            Text(
              'No Saved Contacts',
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Sync your contacts to see who\'s on LenDen',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                color: Colors.grey[600],
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: _refreshContacts,
              icon: const Icon(Icons.sync),
              label: Text(
                'Sync Contacts Now',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.blue[50],
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.blue[700], size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'We\'ll check which of your contacts are using LenDen',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: Colors.blue[900],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildContactsList() {
    return Column(
      children: [
        // Stats header
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.green[50],
            border: Border(
              bottom: BorderSide(color: Colors.green[200]!),
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.people, color: Colors.green[700]),
              const SizedBox(width: 12),
              Text(
                '${_savedContacts.length} contacts on LenDen',
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w600,
                  color: Colors.green[900],
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _refreshContacts,
                icon: const Icon(Icons.sync, size: 16),
                label: const Text('Refresh'),
              ),
            ],
          ),
        ),
        
        // Contacts list
        Expanded(
          child: ListView.builder(
            itemCount: _savedContacts.length,
            itemBuilder: (context, index) {
              final contact = _savedContacts[index];
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundImage: contact.photoUrl != null
                        ? NetworkImage(contact.photoUrl!)
                        : null,
                    backgroundColor: Colors.green[100],
                    child: contact.photoUrl == null
                        ? Text(
                            contact.name[0].toUpperCase(),
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.bold,
                              color: Colors.green[700],
                            ),
                          )
                        : null,
                  ),
                  title: Text(
                    contact.name,
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    contact.phone,
                    style: GoogleFonts.poppins(fontSize: 12),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (contact.isVendor)
                        Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.green[100],
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'Vendor',
                            style: GoogleFonts.poppins(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Colors.green[700],
                            ),
                          ),
                        ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  onTap: () => _startChat(contact),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
