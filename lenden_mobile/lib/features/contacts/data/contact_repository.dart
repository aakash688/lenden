import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../shared/models/user_model.dart';

/// Repository for contact management
class ContactRepository {
  final SupabaseClient _supabase;
  final _uuid = const Uuid();

  ContactRepository(this._supabase);

  /// Returns IDs of users that are in the current user's "network":
  /// - Saved contacts (contacts.user_id -> contacts.contact_id)
  /// - Existing chat partners (chats.user_id/contact_id)
  Future<Set<String>> getNetworkUserIds(String userId) async {
    final ids = <String>{};
    try {
      // Saved contacts
      final contactsResp = await _supabase
          .from('contacts')
          .select('contact_id')
          .eq('user_id', userId);
      for (final row in (contactsResp as List)) {
        final id = row['contact_id'] as String?;
        if (id != null && id.isNotEmpty) ids.add(id);
      }
    } catch (e) {
      // Don't fail the whole flow if contacts query fails.
      print('⚠️ getNetworkUserIds: failed to load contacts: $e');
    }

    try {
      // Chat partners
      final chatsResp = await _supabase
          .from('chats')
          .select('user_id, contact_id')
          .or('user_id.eq.$userId,contact_id.eq.$userId')
          .limit(500);
      for (final row in (chatsResp as List)) {
        final u1 = row['user_id'] as String?;
        final u2 = row['contact_id'] as String?;
        if (u1 == null || u2 == null) continue;
        final partner = (u1 == userId) ? u2 : u1;
        if (partner.isNotEmpty) ids.add(partner);
      }
    } catch (e) {
      print('⚠️ getNetworkUserIds: failed to load chat partners: $e');
    }

    // Ensure the current user isn't included
    ids.remove(userId);
    return ids;
  }

  /// Search users by phone/business name but restricted to current user's network
  /// (saved contacts OR chat partners). This prevents showing the full vendor directory.
  Future<List<UserModel>> searchNetworkUsers({
    required String userId,
    required String query,
    required UserRole role,
    int limit = 20,
  }) async {
    final q = query.trim();
    if (q.isEmpty) return [];

    try {
      final networkIds = await getNetworkUserIds(userId);
      if (networkIds.isEmpty) {
        print('ℹ️ searchNetworkUsers: no network users for $userId');
        return [];
      }

      final response = await _supabase
          .from('users')
          .select()
          .inFilter('id', networkIds.toList())
          .eq('role', role.value)
          .or('phone.ilike.%$q%,business_name.ilike.%$q%,owner_name.ilike.%$q%')
          .limit(limit);

      final users = (response as List)
          .map((json) => UserModel.fromJson(json))
          .toList();

      print('✅ searchNetworkUsers: Found ${users.length} users in network');
      return users;
    } catch (e) {
      print('❌ Error searching network users: $e');
      throw Exception('Failed to search contacts/chats: $e');
    }
  }

  /// Add a contact
  Future<void> addContact(String userId, String contactUserId) async {
    try {
      print('👥 Adding contact...');
      
      final contactData = {
        'id': _uuid.v4(),
        'user_id': userId,
        'contact_id': contactUserId,
        'created_at': DateTime.now().toIso8601String(),
      };
      
      await _supabase.from('contacts').insert(contactData);
      
      print('✅ Contact added successfully');
    } catch (e) {
      print('❌ Error adding contact: $e');
      throw Exception('Failed to add contact: $e');
    }
  }

  /// Get all contacts for a user
  Future<List<UserModel>> getContacts(String userId) async {
    try {
      print('👥 Fetching contacts for user: $userId');
      
      final response = await _supabase
          .from('contacts')
          .select('*, contact:contact_id(*)') 
          .eq('user_id', userId)
          .order('created_at', ascending: false);
      
      final contacts = (response as List).map((json) {
        final contactData = json['contact'];
        return UserModel.fromJson(contactData);
      }).toList();
      
      print('✅ Fetched ${contacts.length} contacts');
      return contacts;
    } catch (e) {
      print('❌ Error fetching contacts: $e');
      throw Exception('Failed to fetch contacts: $e');
    }
  }

  /// Remove a contact
  Future<void> removeContact(String userId, String contactUserId) async {
    try {
      print('🗑️ Removing contact...');
      
      await _supabase
          .from('contacts')
          .delete()
          .eq('user_id', userId)
          .eq('contact_id', contactUserId);
      
      print('✅ Contact removed');
    } catch (e) {
      print('❌ Error removing contact: $e');
      throw Exception('Failed to remove contact: $e');
    }
  }

  /// Check if user is already a contact
  Future<bool> isContact(String userId, String contactUserId) async {
    try {
      final response = await _supabase
          .from('contacts')
          .select()
          .eq('user_id', userId)
          .eq('contact_id', contactUserId)
          .maybeSingle();
      
      return response != null;
    } catch (e) {
      print('❌ Error checking contact: $e');
      return false;
    }
  }

  /// Search users by phone or business name
  Future<List<UserModel>> searchUsers(String query) async {
    try {
      print('🔍 Searching users: $query');
      
      final response = await _supabase
          .from('users')
          .select()
          .or('phone.ilike.%$query%,business_name.ilike.%$query%')
          .limit(20);
      
      final users = (response as List)
          .map((json) => UserModel.fromJson(json))
          .toList();
      
      print('✅ Found ${users.length} users');
      return users;
    } catch (e) {
      print('❌ Error searching users: $e');
      throw Exception('Failed to search users: $e');
    }
  }

  /// Get user by ID (for QR code scan)
  Future<UserModel> getUserById(String userId) async {
    try {
      final response = await _supabase
          .from('users')
          .select()
          .eq('id', userId)
          .single();
      
      return UserModel.fromJson(response);
    } catch (e) {
      print('❌ Error fetching user: $e');
      throw Exception('Failed to fetch user: $e');
    }
  }
}
