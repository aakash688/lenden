import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:share_plus/share_plus.dart';
import '../../data/contact_sync_service.dart';
import '../../data/chat_repository.dart';
import '../../data/saved_contacts_manager.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

/// Contact Sync Screen - See which contacts are on LenDen
class ContactSyncScreen extends ConsumerStatefulWidget {
  const ContactSyncScreen({super.key});

  @override
  ConsumerState<ContactSyncScreen> createState() => _ContactSyncScreenState();
}

class _ContactSyncScreenState extends ConsumerState<ContactSyncScreen> {
  ContactSyncResult? _syncResult;
  bool _isLoading = false;
  
  @override
  void initState() {
    super.initState();
    // Auto-sync on screen load
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncContacts();
    });
  }
  
  Future<void> _syncContacts() async {
    setState(() => _isLoading = true);
    
    try {
      final service = ContactSyncService(SupabaseConfig.client);
      final result = await service.syncContacts();
      
      if (mounted) {
        setState(() {
          _syncResult = result;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error syncing contacts: ${e.toString()}'),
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
      // Show loading
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(child: CircularProgressIndicator()),
      );
      
      final chatRepo = ChatRepository(SupabaseConfig.client);
      final chat = await chatRepo.getOrCreateChat(currentUser.id, contact.userId);
      
      // Auto-save contact (in case it's not from sync but from manual add)
      await SavedContactsManager.addContact(
        userId: contact.userId,
        phone: contact.phone,
        name: contact.name,
        photoUrl: contact.photoUrl,
        isVendor: contact.isVendor,
      );
      
      if (!mounted) return;
      Navigator.pop(context); // Close loading
      
      // Navigate to chat screen
      Navigator.pushNamed(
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
      Navigator.pop(context); // Close loading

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
  
  void _inviteContact(Contact contact) {
    final name = contact.displayName.isNotEmpty ? contact.displayName : 'Friend';
    
    Share.share(
      'Hey $name! Join me on LenDen - India\'s B2B marketplace. Download now: https://lenden.app',
      subject: 'Join me on LenDen',
    );
  }
  
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Find Contacts',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        actions: [
          if (_syncResult != null)
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _syncContacts,
              tooltip: 'Refresh',
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _syncResult == null
              ? _buildEmptyState()
              : _buildSyncResult(),
    );
  }
  
  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.contacts, size: 100, color: Colors.grey[400]),
            const SizedBox(height: 24),
            Text(
              'Find Your Contacts on LenDen',
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              'Sync your contacts to see who\'s using LenDen',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                color: Colors.grey[600],
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: _syncContacts,
              icon: const Icon(Icons.sync),
              label: Text(
                'Sync Contacts',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildSyncResult() {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          // Stats banner
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.green[50],
              border: Border(
                bottom: BorderSide(color: Colors.green[200]!),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStat(
                  'On LenDen',
                  _syncResult!.onLenDen.length.toString(),
                  Colors.green[700]!,
                ),
                Container(
                  height: 40,
                  width: 1,
                  color: Colors.green[200],
                ),
                _buildStat(
                  'Not on LenDen',
                  _syncResult!.notOnLenDen.length.toString(),
                  Colors.grey[600]!,
                ),
              ],
            ),
          ),
          
          // Tabs
          TabBar(
            labelStyle: GoogleFonts.poppins(fontWeight: FontWeight.w600),
            unselectedLabelStyle: GoogleFonts.poppins(),
            tabs: [
              Tab(text: 'On LenDen (${_syncResult!.onLenDen.length})'),
              Tab(text: 'Invite (${_syncResult!.notOnLenDen.length})'),
            ],
          ),
          
          // Tab views
          Expanded(
            child: TabBarView(
              children: [
                _buildOnLenDenList(),
                _buildNotOnLenDenList(),
              ],
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildStat(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: GoogleFonts.poppins(
            fontSize: 32,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(
          label,
          style: GoogleFonts.poppins(
            color: Colors.grey[600],
            fontSize: 12,
          ),
        ),
      ],
    );
  }
  
  Widget _buildOnLenDenList() {
    if (_syncResult!.onLenDen.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.group_off, size: 80, color: Colors.grey[400]),
              const SizedBox(height: 16),
              Text(
                'No contacts found on LenDen',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Invite your contacts to join!',
                style: GoogleFonts.poppins(
                  color: Colors.grey[600],
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      );
    }
    
    return ListView.builder(
      itemCount: _syncResult!.onLenDen.length,
      itemBuilder: (context, index) {
        final contact = _syncResult!.onLenDen[index];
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
            trailing: contact.isVendor
                ? Container(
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
                  )
                : const Icon(Icons.chevron_right),
            onTap: () => _startChat(contact),
          ),
        );
      },
    );
  }
  
  Widget _buildNotOnLenDenList() {
    if (_syncResult!.notOnLenDen.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.check_circle, size: 80, color: Colors.green[400]),
              const SizedBox(height: 16),
              Text(
                'All your contacts are on LenDen!',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }
    
    return ListView.builder(
      itemCount: _syncResult!.notOnLenDen.length,
      itemBuilder: (context, index) {
        final contact = _syncResult!.notOnLenDen[index];
        
        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.grey[200],
              child: Text(
                (contact.displayName.isNotEmpty ? contact.displayName[0] : '?').toUpperCase(),
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[700],
                ),
              ),
            ),
            title: Text(
              contact.displayName.isNotEmpty ? contact.displayName : 'Unknown',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              contact.phones.isNotEmpty ? contact.phones.first.number : '',
              style: GoogleFonts.poppins(fontSize: 12),
            ),
            trailing: OutlinedButton(
              onPressed: () => _inviteContact(contact),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
              child: Text(
                'Invite',
                style: GoogleFonts.poppins(fontSize: 12),
              ),
            ),
          ),
        );
      },
    );
  }
}
