import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../../shared/models/user_model.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/contact_repository.dart';

/// Contact repository provider
final contactRepositoryProvider = Provider<ContactRepository>((ref) {
  return ContactRepository(supabase);
});

/// Contact list provider
final contactListProvider = FutureProvider.autoDispose<List<UserModel>>((ref) async {
  final repo = ref.watch(contactRepositoryProvider);
  final user = ref.watch(authStateProvider).user;
  
  if (user == null) return [];
  
  return repo.getContacts(user.id);
});

/// Contact state notifier
final contactStateProvider = StateNotifierProvider<ContactStateNotifier, ContactState>((ref) {
  final repo = ref.watch(contactRepositoryProvider);
  return ContactStateNotifier(repo);
});

/// Contact state
class ContactState {
  final bool isLoading;
  final String? error;
  final String? successMessage;
  final List<UserModel>? searchResults;

  ContactState({
    this.isLoading = false,
    this.error,
    this.successMessage,
    this.searchResults,
  });

  ContactState copyWith({
    bool? isLoading,
    String? error,
    String? successMessage,
    List<UserModel>? searchResults,
  }) {
    return ContactState(
      isLoading: isLoading ?? this.isLoading,
      error: error,
      successMessage: successMessage,
      searchResults: searchResults ?? this.searchResults,
    );
  }
}

/// Contact state notifier
class ContactStateNotifier extends StateNotifier<ContactState> {
  final ContactRepository _repo;

  ContactStateNotifier(this._repo) : super(ContactState());

  /// Add contact
  Future<bool> addContact(String userId, String contactUserId) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      await _repo.addContact(userId, contactUserId);

      state = state.copyWith(
        isLoading: false,
        successMessage: 'Contact added successfully',
      );

      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Remove contact
  Future<bool> removeContact(String userId, String contactUserId) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      await _repo.removeContact(userId, contactUserId);

      state = state.copyWith(
        isLoading: false,
        successMessage: 'Contact removed',
      );

      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Search users
  Future<void> searchUsers(String query) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final results = await _repo.searchUsers(query);

      state = state.copyWith(
        isLoading: false,
        searchResults: results,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  /// Clear search results
  void clearSearch() {
    state = state.copyWith(searchResults: []);
  }

  /// Clear messages
  void clearMessages() {
    state = state.copyWith(error: null, successMessage: null);
  }
}
