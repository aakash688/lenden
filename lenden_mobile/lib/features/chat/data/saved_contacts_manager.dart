import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

/// Helper service to manage saved contacts in local storage
class SavedContactsManager {
  static const String _key = 'saved_contacts';
  
  /// Add a contact to saved contacts
  static Future<void> addContact({
    required String userId,
    required String phone,
    required String name,
    String? photoUrl,
    required bool isVendor,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedData = prefs.getString(_key);
      
      List<Map<String, dynamic>> contacts = [];
      
      if (savedData != null) {
        final List<dynamic> existingContacts = json.decode(savedData);
        contacts = existingContacts.cast<Map<String, dynamic>>();
      }
      
      // Check if contact already exists
      final existingIndex = contacts.indexWhere((c) => c['userId'] == userId);
      
      final contactData = {
        'userId': userId,
        'phone': phone,
        'name': name,
        'photoUrl': photoUrl,
        'isVendor': isVendor,
        'addedAt': DateTime.now().toIso8601String(),
      };
      
      if (existingIndex != -1) {
        // Update existing contact
        contacts[existingIndex] = contactData;
        print('✅ Updated saved contact: $name');
      } else {
        // Add new contact
        contacts.add(contactData);
        print('✅ Added new saved contact: $name');
      }
      
      // Save back to storage
      await prefs.setString(_key, json.encode(contacts));
      print('💾 Saved contacts count: ${contacts.length}');
    } catch (e) {
      print('❌ Error adding saved contact: $e');
    }
  }
  
  /// Get all saved contacts
  static Future<List<Map<String, dynamic>>> getAllContacts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedData = prefs.getString(_key);
      
      if (savedData != null) {
        final List<dynamic> contactsList = json.decode(savedData);
        return contactsList.cast<Map<String, dynamic>>();
      }
    } catch (e) {
      print('❌ Error getting saved contacts: $e');
    }
    return [];
  }
  
  /// Remove a contact from saved contacts
  static Future<void> removeContact(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedData = prefs.getString(_key);
      
      if (savedData != null) {
        final List<dynamic> existingContacts = json.decode(savedData);
        final contacts = existingContacts.cast<Map<String, dynamic>>();
        
        contacts.removeWhere((c) => c['userId'] == userId);
        
        await prefs.setString(_key, json.encode(contacts));
        print('✅ Removed saved contact: $userId');
      }
    } catch (e) {
      print('❌ Error removing saved contact: $e');
    }
  }
  
  /// Clear all saved contacts
  static Future<void> clearAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
      print('✅ Cleared all saved contacts');
    } catch (e) {
      print('❌ Error clearing saved contacts: $e');
    }
  }
  
  /// Get contact count
  static Future<int> getContactCount() async {
    final contacts = await getAllContacts();
    return contacts.length;
  }
}
