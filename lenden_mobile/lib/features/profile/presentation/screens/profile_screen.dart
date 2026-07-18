import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../shared/models/user_model.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../providers/profile_provider.dart';
import 'generate_business_qr_screen.dart';

/// Profile screen for viewing and editing user profile
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _businessNameController = TextEditingController();
  final _ownerNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _gstinController = TextEditingController();
  final _addressController = TextEditingController();
  final _cityController = TextEditingController();
  final _stateController = TextEditingController();

  File? _selectedImage;
  final _imagePicker = ImagePicker();

  @override
  void dispose() {
    _businessNameController.dispose();
    _ownerNameController.dispose();
    _emailController.dispose();
    _gstinController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _stateController.dispose();
    super.dispose();
  }

  void _initializeControllers(UserModel user) {
    _businessNameController.text = user.businessName ?? '';
    _ownerNameController.text = user.ownerName ?? '';
    _emailController.text = user.email ?? '';
    _gstinController.text = user.gstin ?? '';
    _addressController.text = user.address ?? '';
    _cityController.text = user.city ?? '';
    _stateController.text = user.state ?? '';
  }

  Future<void> _pickImage() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );

      if (image != null) {
        setState(() {
          _selectedImage = File(image.path);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error picking image: $e')),
        );
      }
    }
  }

  Future<void> _saveProfile(UserModel currentUser) async {
    if (!_formKey.currentState!.validate()) return;

    final profileNotifier = ref.read(profileStateProvider.notifier);

    // Upload photo if selected
    String? photoUrl;
    if (_selectedImage != null) {
      photoUrl = await profileNotifier.uploadProfilePhoto(_selectedImage!);
      if (photoUrl == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to upload photo')),
          );
        }
        return;
      }
    }

    // Prepare updates
    final updates = <String, dynamic>{
      'business_name': _businessNameController.text.trim(),
      'owner_name': _ownerNameController.text.trim(),
      'email': _emailController.text.trim(),
      'gstin': _gstinController.text.trim(),
      'address': _addressController.text.trim(),
      'city': _cityController.text.trim(),
      'state': _stateController.text.trim(),
    };

    if (photoUrl != null) {
      updates['profile_photo_url'] = photoUrl;
    }

    // Remove empty values
    updates.removeWhere((key, value) => value == null || value == '');

    final success = await profileNotifier.updateProfile(currentUser, updates);

    if (mounted) {
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile updated successfully'),
            backgroundColor: Colors.green,
          ),
        );
        setState(() {
          _selectedImage = null;
        });
      } else {
        final error = ref.read(profileStateProvider).error;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update profile: $error'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);
    final profileState = ref.watch(profileStateProvider);
    final user = authState.user;

    if (user == null) {
      return const Scaffold(
        body: Center(
          child: Text('No user data available'),
        ),
      );
    }

    // Initialize controllers when user data is available
    if (!profileState.isEditing && _businessNameController.text.isEmpty) {
      _initializeControllers(user);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              );
            },
          ),
          if (!profileState.isEditing)
            IconButton(
              icon: const Icon(Icons.edit),
              onPressed: () {
                ref.read(profileStateProvider.notifier).toggleEditMode();
              },
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Profile Photo
              Stack(
                children: [
                  CircleAvatar(
                    radius: 60,
                    backgroundImage: _selectedImage != null
                        ? FileImage(_selectedImage!)
                        : user.profilePhotoUrl != null
                            ? NetworkImage(user.profilePhotoUrl!) as ImageProvider
                            : null,
                    child: _selectedImage == null && user.profilePhotoUrl == null
                        ? Text(
                            user.displayName.substring(0, 1).toUpperCase(),
                            style: const TextStyle(fontSize: 48),
                          )
                        : null,
                  ),
                  if (profileState.isEditing)
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: CircleAvatar(
                        backgroundColor: Theme.of(context).primaryColor,
                        radius: 20,
                        child: IconButton(
                          icon: const Icon(Icons.camera_alt, size: 20, color: Colors.white),
                          onPressed: _pickImage,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),

              // Role Badge
              Chip(
                label: Text(
                  user.role == UserRole.vendor
                      ? 'Vendor'
                      : user.role == UserRole.buyer
                          ? 'Buyer'
                          : 'Admin',
                  style: const TextStyle(color: Colors.white),
                ),
                backgroundColor: user.role == UserRole.vendor
                    ? Colors.blue
                    : user.role == UserRole.buyer
                        ? Colors.green
                        : Colors.purple,
              ),
              const SizedBox(height: 8),

              // Status Badge
              Chip(
                label: Text(
                  user.status.value.replaceAll('_', ' ').toUpperCase(),
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
                backgroundColor: user.isActive ? Colors.green : Colors.grey,
              ),
              const SizedBox(height: 24),

              // Form Fields
              TextFormField(
                controller: _businessNameController,
                decoration: const InputDecoration(
                  labelText: 'Business Name',
                  prefixIcon: Icon(Icons.business),
                ),
                enabled: profileState.isEditing,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Business name is required';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              TextFormField(
                controller: _ownerNameController,
                decoration: const InputDecoration(
                  labelText: 'Owner Name',
                  prefixIcon: Icon(Icons.person),
                ),
                enabled: profileState.isEditing,
              ),
              const SizedBox(height: 16),

              TextFormField(
                controller: _emailController,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.email),
                ),
                enabled: profileState.isEditing,
                keyboardType: TextInputType.emailAddress,
                validator: (value) {
                  if (value != null && value.isNotEmpty) {
                    final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
                    if (!emailRegex.hasMatch(value)) {
                      return 'Enter a valid email';
                    }
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              TextFormField(
                controller: _gstinController,
                decoration: const InputDecoration(
                  labelText: 'GSTIN',
                  prefixIcon: Icon(Icons.receipt_long),
                ),
                enabled: profileState.isEditing,
                textCapitalization: TextCapitalization.characters,
                maxLength: 15,
              ),
              const SizedBox(height: 16),

              TextFormField(
                controller: _addressController,
                decoration: const InputDecoration(
                  labelText: 'Address',
                  prefixIcon: Icon(Icons.location_on),
                ),
                enabled: profileState.isEditing,
                maxLines: 2,
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _cityController,
                      decoration: const InputDecoration(
                        labelText: 'City',
                        prefixIcon: Icon(Icons.location_city),
                      ),
                      enabled: profileState.isEditing,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextFormField(
                      controller: _stateController,
                      decoration: const InputDecoration(
                        labelText: 'State',
                        prefixIcon: Icon(Icons.map),
                      ),
                      enabled: profileState.isEditing,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Phone (read-only)
              TextFormField(
                initialValue: user.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone',
                  prefixIcon: Icon(Icons.phone),
                ),
                enabled: false,
              ),
              const SizedBox(height: 24),

              // Action Buttons
              if (profileState.isEditing) ...[
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: profileState.isLoading
                            ? null
                            : () {
                                ref.read(profileStateProvider.notifier).cancelEdit();
                                setState(() {
                                  _selectedImage = null;
                                  _initializeControllers(user);
                                });
                              },
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: profileState.isLoading
                            ? null
                            : () => _saveProfile(user),
                        child: profileState.isLoading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Save'),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                // Generate QR Code Button (for vendors)
                if (user.role == UserRole.vendor) ...[
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const GenerateBusinessQRScreen(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.qr_code_2),
                      label: const Text('Generate Business QR Code'),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                
                // Logout Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('Logout'),
                          content: const Text('Are you sure you want to logout?'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text('Cancel'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(context, true),
                              style: TextButton.styleFrom(foregroundColor: Colors.red),
                              child: const Text('Logout'),
                            ),
                          ],
                        ),
                      );

                      if (confirm == true && mounted) {
                        // Sign out - ProfileGuard will automatically redirect to login
                        await ref.read(authStateProvider.notifier).signOut();
                        
                        // No need to manually navigate - ProfileGuard handles it
                        print('✅ Logout complete - ProfileGuard will redirect');
                      }
                    },
                    icon: const Icon(Icons.logout),
                    label: const Text('Logout'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
