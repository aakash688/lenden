import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/auth/presentation/screens/mandatory_profile_setup_screen.dart';
import '../../features/auth/presentation/screens/vendor_profile_setup_screen.dart';
import '../../features/auth/presentation/screens/google_sign_in_screen.dart';

/// Profile Guard Middleware
/// Checks if user has completed their profile before allowing access to app features
class ProfileGuard extends ConsumerWidget {
  final Widget child;
  
  const ProfileGuard({
    required this.child,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);

    // Show loading indicator during auth state changes
    if (authState.isLoading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    // If not authenticated, show login screen
    if (!authState.isAuthenticated || authState.user == null) {
      // Use post-frame callback to avoid rebuilding during build
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          print('🔓 Not authenticated - showing login screen');
        }
      });
      return const GoogleSignInScreen();
    }

    final user = authState.user!;

    // Check if user needs to complete basic profile
    if (user.needsProfileCompletion) {
      return const MandatoryProfileSetupScreen();
    }

    // Check if vendor needs to complete vendor profile
    if (user.needsVendorProfileCompletion) {
      return const VendorProfileSetupScreen();
    }

    // All checks passed, show the child widget
    return child;
  }
}
