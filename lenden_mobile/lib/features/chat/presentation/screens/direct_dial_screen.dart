import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';
import '../../data/chat_repository.dart';
import '../../data/saved_contacts_manager.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

/// Direct Dial Screen - Start chat with any phone number
class DirectDialScreen extends ConsumerStatefulWidget {
  const DirectDialScreen({super.key});

  @override
  ConsumerState<DirectDialScreen> createState() => _DirectDialScreenState();
}

class _DirectDialScreenState extends ConsumerState<DirectDialScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  bool _isSearching = false;
  String _selectedCountryCode = '+91'; // Default to India
  
  // Common country codes
  final List<Map<String, String>> _countryCodes = [
    {'code': '+91', 'name': 'India', 'flag': '🇮🇳'},
    {'code': '+1', 'name': 'USA/Canada', 'flag': '🇺🇸'},
    {'code': '+44', 'name': 'UK', 'flag': '🇬🇧'},
    {'code': '+61', 'name': 'Australia', 'flag': '🇦🇺'},
    {'code': '+971', 'name': 'UAE', 'flag': '🇦🇪'},
    {'code': '+65', 'name': 'Singapore', 'flag': '🇸🇬'},
    {'code': '+60', 'name': 'Malaysia', 'flag': '🇲🇾'},
    {'code': '+92', 'name': 'Pakistan', 'flag': '🇵🇰'},
    {'code': '+880', 'name': 'Bangladesh', 'flag': '🇧🇩'},
    {'code': '+94', 'name': 'Sri Lanka', 'flag': '🇱🇰'},
  ];
  
  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }
  
  String _normalizePhoneNumber(String phone) {
    // Remove all non-digit characters
    final normalized = phone.replaceAll(RegExp(r'[^\d]'), '');
    
    // Add selected country code
    return '$_selectedCountryCode$normalized';
  }
  
  Future<void> _searchAndStartChat() async {
    if (!_formKey.currentState!.validate()) return;
    
    final currentUser = ref.read(authStateProvider).user;
    if (currentUser == null) return;
    
    setState(() => _isSearching = true);
    
    try {
      final phoneNumber = _normalizePhoneNumber(_phoneController.text.trim());
      
      // Check if user exists
      final chatRepo = ChatRepository(SupabaseConfig.client);
      final contact = await chatRepo.findUserByPhone(phoneNumber);
      
      if (!mounted) return;
      
      if (contact == null) {
        // User not found
        _showUserNotFoundDialog(phoneNumber);
      } else {
        // Prevent starting chat with self (common when user enters own number)
        if (contact.id == currentUser.id) {
          if (!mounted) return;
          _showNiceErrorDialog(
            title: 'Cannot message yourself',
            message:
                'This number belongs to your account. Please enter a different number to start a chat.',
          );
          return;
        }

        // User found - create/open chat
        final chat = await chatRepo.getOrCreateChat(currentUser.id, contact.id);
        
        // Auto-save contact to saved contacts
        await SavedContactsManager.addContact(
          userId: contact.id,
          phone: phoneNumber,
          name: contact.displayName,
          photoUrl: contact.profilePhotoUrl,
          isVendor: contact.isVendor,
        );
        
        if (!mounted) return;
        
        // Navigate to chat screen
        Navigator.pushReplacementNamed(
          context,
          '/chat-detail',
          arguments: {
            'chatId': chat.id,
            'contactName': contact.displayName,
            'contactPhotoUrl': contact.profilePhotoUrl,
          },
        );
      }
    } catch (e) {
      if (!mounted) return;

      final msg = e.toString();
      if (msg.contains('SELF_CHAT')) {
        _showNiceErrorDialog(
          title: 'Cannot message yourself',
          message: 'Please choose a different contact to start a chat.',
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
          content: Text('Error: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSearching = false);
      }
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
  
  void _showUserNotFoundDialog(String phoneNumber) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.info_outline, color: Colors.orange[700]),
            const SizedBox(width: 12),
            const Text('User Not Found'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'The number $phoneNumber is not registered on LenDen.',
              style: GoogleFonts.poppins(fontSize: 14),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue[50],
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.lightbulb_outline, color: Colors.blue[700], size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Would you like to invite them?',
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
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              Share.share(
                'Hey! Join me on LenDen - India\'s B2B marketplace. Download now: https://lenden.app',
                subject: 'Join me on LenDen',
              );
            },
            icon: const Icon(Icons.share, size: 16),
            label: const Text('Send Invite'),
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
          'Start New Chat',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Icon
                Icon(
                  Icons.dialpad,
                  size: 80,
                  color: Theme.of(context).primaryColor,
                ),
                const SizedBox(height: 24),
                
                // Title
                Text(
                  'Enter Phone Number',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                
                // Subtitle
                Text(
                  'Start a conversation with any number',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    color: Colors.grey[600],
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 32),
                
                // Phone number input with country code dropdown
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Country code dropdown
                    Container(
                      height: 56,
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey[400]!),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _selectedCountryCode,
                          items: _countryCodes.map((country) {
                            return DropdownMenuItem<String>(
                              value: country['code'],
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    country['flag']!,
                                    style: const TextStyle(fontSize: 20),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    country['code']!,
                                    style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 16,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _selectedCountryCode = value);
                            }
                          },
                          icon: const Icon(Icons.arrow_drop_down),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    
                    // Phone number input
                    Expanded(
                      child: TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        autofocus: true,
                        decoration: InputDecoration(
                          labelText: 'Phone Number',
                          hintText: '9876543210',
                          border: const OutlineInputBorder(),
                          prefixIcon: const Icon(Icons.phone),
                          labelStyle: GoogleFonts.poppins(),
                          helperText: 'Enter number without country code',
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Required';
                          }
                          final digitsOnly = value.replaceAll(RegExp(r'[^\d]'), '');
                          if (digitsOnly.length < 10) {
                            return 'Invalid number';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                
                // Search button
                ElevatedButton.icon(
                  onPressed: _isSearching ? null : _searchAndStartChat,
                  icon: _isSearching
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : const Icon(Icons.search),
                  label: Text(
                    _isSearching ? 'Searching...' : 'Start Chat',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
                
                const Spacer(),
                
                // Info banner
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
                          'We\'ll check if this number is registered on LenDen',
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
        ),
      ),
    );
  }
}
