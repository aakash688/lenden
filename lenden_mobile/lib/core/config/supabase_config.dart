import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase configuration and initialization
class SupabaseConfig {
  // Supabase credentials for LendenApplication
  static const String supabaseUrl = 'https://rairtqaqksadmhlvcmvd.supabase.co';
  static const String supabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InJhaXJ0cWFxa3NhZG1obHZjbXZkIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjgwMjI1ODAsImV4cCI6MjA4MzU5ODU4MH0.B6PXBAptCk0_XSZopBj3M7i7dlj5yOZd85_VjGFS2n4';

  /// Initialize Supabase
  static Future<void> initialize() async {
    await Supabase.initialize(
      url: supabaseUrl,
      anonKey: supabaseAnonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
      realtimeClientOptions: const RealtimeClientOptions(
        logLevel: RealtimeLogLevel.info,
      ),
    );
  }

  /// Get Supabase client instance
  static SupabaseClient get client => Supabase.instance.client;
}

/// Global Supabase client getter for convenience
SupabaseClient get supabase => SupabaseConfig.client;
