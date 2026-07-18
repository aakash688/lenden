import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../../shared/models/user_model.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/profile_repository.dart';

/// Profile repository provider
final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository(supabase);
});

/// Profile state
class ProfileState {
  final bool isLoading;
  final bool isEditing;
  final String? error;
  final String? successMessage;

  ProfileState({
    this.isLoading = false,
    this.isEditing = false,
    this.error,
    this.successMessage,
  });

  ProfileState copyWith({
    bool? isLoading,
    bool? isEditing,
    String? error,
    String? successMessage,
  }) {
    return ProfileState(
      isLoading: isLoading ?? this.isLoading,
      isEditing: isEditing ?? this.isEditing,
      error: error,
      successMessage: successMessage,
    );
  }
}

/// Profile state notifier
class ProfileStateNotifier extends StateNotifier<ProfileState> {
  final ProfileRepository _profileRepo;
  final Ref _ref;

  ProfileStateNotifier(this._profileRepo, this._ref) : super(ProfileState());

  /// Toggle edit mode
  void toggleEditMode() {
    state = state.copyWith(isEditing: !state.isEditing);
  }

  /// Cancel edit mode
  void cancelEdit() {
    state = state.copyWith(isEditing: false, error: null);
  }

  /// Update profile
  Future<bool> updateProfile(UserModel currentUser, Map<String, dynamic> updates) async {
    state = state.copyWith(isLoading: true, error: null, successMessage: null);

    try {
      final updatedUser = await _profileRepo.updateProfile(currentUser.id, updates);
      
      // Update the auth state with new user data
      _ref.read(authStateProvider.notifier).setUser(updatedUser);
      
      state = state.copyWith(
        isLoading: false,
        isEditing: false,
        successMessage: 'Profile updated successfully',
      );
      
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e.toString(),
      );
      return false;
    }
  }

  /// Upload profile photo
  Future<String?> uploadProfilePhoto(File photo) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final url = await _profileRepo.uploadProfilePhoto(photo);
      state = state.copyWith(isLoading: false);
      return url;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e.toString(),
      );
      return null;
    }
  }

  /// Delete profile photo
  Future<void> deleteProfilePhoto(String photoUrl) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      await _profileRepo.deleteProfilePhoto(photoUrl);
      state = state.copyWith(isLoading: false);
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e.toString(),
      );
    }
  }

  /// Clear success message
  void clearSuccessMessage() {
    state = state.copyWith(successMessage: null);
  }

  /// Clear error
  void clearError() {
    state = state.copyWith(error: null);
  }
}

/// Profile state provider
final profileStateProvider = StateNotifierProvider<ProfileStateNotifier, ProfileState>((ref) {
  final profileRepo = ref.watch(profileRepositoryProvider);
  return ProfileStateNotifier(profileRepo, ref);
});
