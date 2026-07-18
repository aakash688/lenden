import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/contact_provider.dart';

/// Add contact screen with search
class AddContactScreen extends ConsumerStatefulWidget {
  const AddContactScreen({super.key});

  @override
  ConsumerState<AddContactScreen> createState() => _AddContactScreenState();
}

class _AddContactScreenState extends ConsumerState<AddContactScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final contactState = ref.watch(contactStateProvider);
    final searchResults = contactState.searchResults ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Add Contact'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search by phone or business name',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          ref.read(contactStateProvider.notifier).clearSearch();
                          setState(() {});
                        },
                      )
                    : null,
              ),
              onChanged: (value) {
                setState(() {});
                if (value.length >= 3) {
                  ref.read(contactStateProvider.notifier).searchUsers(value);
                }
              },
            ),
          ),
          if (contactState.isLoading)
            const Expanded(child: Center(child: CircularProgressIndicator())),
          if (!contactState.isLoading && searchResults.isEmpty && _searchController.text.length >= 3)
            const Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.search_off, size: 64, color: Colors.grey),
                    SizedBox(height: 16),
                    Text('No users found'),
                  ],
                ),
              ),
            ),
          if (!contactState.isLoading && searchResults.isEmpty && _searchController.text.length < 3)
            const Expanded(
              child: Center(
                child: Text('Enter at least 3 characters to search'),
              ),
            ),
          if (!contactState.isLoading && searchResults.isNotEmpty)
            Expanded(
              child: ListView.builder(
                itemCount: searchResults.length,
                itemBuilder: (context, index) {
                  final user = searchResults[index];
                  
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundImage: user.profilePhotoUrl != null
                          ? NetworkImage(user.profilePhotoUrl!)
                          : null,
                      child: user.profilePhotoUrl == null
                          ? Text((user.businessName ?? 'U')[0].toUpperCase())
                          : null,
                    ),
                    title: Text(user.businessName ?? 'Unknown'),
                    subtitle: Text(user.phone),
                    trailing: ElevatedButton(
                      onPressed: () async {
                        final currentUser = ref.read(authStateProvider).user;
                        if (currentUser != null) {
                          final success = await ref
                              .read(contactStateProvider.notifier)
                              .addContact(currentUser.id, user.id);
                          
                          if (success && mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Contact added!'),
                                backgroundColor: Colors.green,
                              ),
                            );
                            Navigator.pop(context);
                          }
                        }
                      },
                      child: const Text('Add'),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
