import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/models/user_model.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/settings_repository.dart';
import 'vendor_request_screen.dart';

/// Settings screen for app preferences and account settings
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _settingsRepo = SettingsRepository();
  bool _notificationsEnabled = true;
  String _selectedTheme = 'system';

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final notifications = await _settingsRepo.getNotificationsEnabled();
    final theme = await _settingsRepo.getThemeMode();
    
    if (mounted) {
      setState(() {
        _notificationsEnabled = notifications;
        _selectedTheme = theme;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);
    final user = authState.user;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: ListView(
        children: [
          // App Preferences Section
          _buildSectionHeader('App Preferences'),
          
          SwitchListTile(
            title: const Text('Notifications'),
            subtitle: const Text('Enable push notifications'),
            secondary: const Icon(Icons.notifications),
            value: _notificationsEnabled,
            onChanged: (value) async {
              await _settingsRepo.setNotificationsEnabled(value);
              setState(() {
                _notificationsEnabled = value;
              });
            },
          ),

          ListTile(
            leading: const Icon(Icons.dark_mode),
            title: const Text('Theme'),
            subtitle: Text(_selectedTheme == 'system'
                ? 'System Default'
                : _selectedTheme == 'light'
                    ? 'Light'
                    : 'Dark'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final result = await showDialog<String>(
                context: context,
                builder: (context) => SimpleDialog(
                  title: const Text('Select Theme'),
                  children: [
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, 'system'),
                      child: const Text('System Default'),
                    ),
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, 'light'),
                      child: const Text('Light'),
                    ),
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, 'dark'),
                      child: const Text('Dark'),
                    ),
                  ],
                ),
              );

              if (result != null) {
                await _settingsRepo.setThemeMode(result);
                setState(() {
                  _selectedTheme = result;
                });
              }
            },
          ),

          ListTile(
            leading: const Icon(Icons.language),
            title: const Text('Language'),
            subtitle: const Text('English'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Multiple languages coming soon')),
              );
            },
          ),

          const Divider(),

          // Account Section
          _buildSectionHeader('Account'),

          ListTile(
            leading: const Icon(Icons.phone),
            title: const Text('Change Phone Number'),
            subtitle: Text(user?.phone ?? 'Not available'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Phone change feature coming soon')),
              );
            },
          ),

          if (user?.role == UserRole.buyer)
            ListTile(
              leading: const Icon(Icons.upgrade),
              title: const Text('Upgrade to Vendor'),
              subtitle: const Text('Request vendor access'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                _showVendorUpgradeDialog();
              },
            ),

          const Divider(),

          // Privacy Section
          _buildSectionHeader('Privacy & Security'),

          ListTile(
            leading: const Icon(Icons.privacy_tip),
            title: const Text('Privacy Policy'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Privacy policy coming soon')),
              );
            },
          ),

          ListTile(
            leading: const Icon(Icons.description),
            title: const Text('Terms & Conditions'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Terms & conditions coming soon')),
              );
            },
          ),

          const Divider(),

          // About Section
          _buildSectionHeader('About'),

          const ListTile(
            leading: Icon(Icons.info),
            title: Text('Version'),
            subtitle: Text('1.0.0'),
          ),

          ListTile(
            leading: const Icon(Icons.help),
            title: const Text('Help & Support'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Support feature coming soon')),
              );
            },
          ),

          const SizedBox(height: 32),

          // Danger Zone
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton.icon(
              onPressed: () => _showDeleteAccountDialog(),
              icon: const Icon(Icons.delete_forever, color: Colors.red),
              label: const Text(
                'Delete Account',
                style: TextStyle(color: Colors.red),
              ),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Colors.red),
              ),
            ),
          ),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: Colors.grey[600],
        ),
      ),
    );
  }

  void _showVendorUpgradeDialog() {
    final authState = ref.read(authStateProvider);
    final currentUser = authState.user;
    
    // Check if already has pending request
    if (currentUser?.vendorStatus == 'pending') {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Request Pending'),
          content: const Text(
            'Your vendor upgrade request is currently under review by admin. '
            'You will be notified once it is approved.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }
    
    // Navigate to vendor request form
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const VendorRequestScreen(),
      ),
    );
  }

  void _showDeleteAccountDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Account'),
        content: const Text(
          'Are you sure you want to delete your account? '
          'This action cannot be undone and all your data will be permanently deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Account deletion feature coming soon'),
                  backgroundColor: Colors.red,
                ),
              );
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
