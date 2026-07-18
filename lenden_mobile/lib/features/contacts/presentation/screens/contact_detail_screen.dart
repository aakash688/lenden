import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../../shared/models/user_model.dart';
import '../../data/contact_repository.dart';

/// Provider for contact details
final contactDetailProvider = FutureProvider.autoDispose.family<UserModel, String>((ref, contactId) async {
  final contactRepo = ContactRepository(supabase);
  return contactRepo.getUserById(contactId);
});

/// Contact detail screen
class ContactDetailScreen extends ConsumerWidget {
  final String contactId;

  const ContactDetailScreen({
    super.key,
    required this.contactId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contactAsync = ref.watch(contactDetailProvider(contactId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Contact Information'),
      ),
      body: contactAsync.when(
        data: (contact) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // Profile Picture
                CircleAvatar(
                  radius: 60,
                  backgroundImage: contact.profilePhotoUrl != null
                      ? NetworkImage(contact.profilePhotoUrl!)
                      : null,
                  child: contact.profilePhotoUrl == null
                      ? Text(
                          (contact.displayName.isNotEmpty
                              ? contact.displayName.substring(0, 1)
                              : 'U').toUpperCase(),
                          style: const TextStyle(fontSize: 48),
                        )
                      : null,
                ),
                const SizedBox(height: 16),
                Text(
                  contact.displayName,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Chip(
                  label: Text(contact.role.value.toUpperCase()),
                  backgroundColor: contact.role == UserRole.vendor
                      ? Colors.blue[100]
                      : Colors.green[100],
                ),
                const SizedBox(height: 24),

                // Contact Information Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Contact Information',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Divider(),
                        _buildInfoRow(Icons.phone, 'Phone', contact.phone),
                        if (contact.email != null)
                          _buildInfoRow(Icons.email, 'Email', contact.email!),
                        if (contact.ownerName != null)
                          _buildInfoRow(Icons.person, 'Owner', contact.ownerName!),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Business Information Card
                if (contact.businessName != null ||
                    contact.address != null ||
                    contact.gstin != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Business Information',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Divider(),
                          if (contact.businessName != null)
                            _buildInfoRow(
                              Icons.business,
                              'Business Name',
                              contact.businessName!,
                            ),
                          if (contact.address != null)
                            _buildInfoRow(
                              Icons.location_on,
                              'Address',
                              contact.address!,
                            ),
                          if (contact.city != null || contact.state != null)
                            _buildInfoRow(
                              Icons.map,
                              'Location',
                              '${contact.city ?? ''}${contact.city != null && contact.state != null ? ', ' : ''}${contact.state ?? ''}',
                            ),
                          if (contact.gstin != null)
                            _buildInfoRow(Icons.receipt, 'GSTIN', contact.gstin!),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text('Error: $error'),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => ref.refresh(contactDetailProvider(contactId)),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: Colors.grey[600]),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
