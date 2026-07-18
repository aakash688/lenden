import 'dart:async';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'saved_contacts_manager.dart';

/// Service for syncing contacts and finding registered users
class ContactSyncService {
  final SupabaseClient _supabase;
  
  ContactSyncService(this._supabase);
  
  /// Request contacts permission
  Future<bool> requestContactsPermission() async {
    // First check if already granted
    if (await FlutterContacts.requestPermission()) {
      return true;
    }
    
    // If not, try permission_handler for more control
    final status = await Permission.contacts.request();
    return status.isGranted;
  }
  
  /// Get all contacts from device
  Future<List<Contact>> getDeviceContacts() async {
    final hasPermission = await requestContactsPermission();
    if (!hasPermission) {
      throw Exception('Contacts permission denied');
    }
    
    print('📞 Reading device contacts...');
    final contacts = await FlutterContacts.getContacts(withProperties: true);
    print('✅ Found ${contacts.length} contacts');
    return contacts;
  }
  
  /// Extract phone numbers from contacts
  List<String> extractPhoneNumbers(List<Contact> contacts) {
    final phoneNumbers = <String>[];
    
    for (var contact in contacts) {
      if (contact.phones.isNotEmpty) {
        for (var phone in contact.phones) {
          final number = _normalizePhoneNumber(phone.number);
          if (number.isNotEmpty) {
            phoneNumbers.add(number);
          }
        }
      }
    }
    
    return phoneNumbers.toSet().toList(); // Remove duplicates
  }
  
  /// Normalize phone number (remove spaces, dashes, etc.)
  String _normalizePhoneNumber(String phone) {
    // Remove all non-digit characters except +
    final normalized = phone.replaceAll(RegExp(r'[^\d+]'), '');
    
    // If doesn't start with +, assume India and add +91
    if (normalized.isNotEmpty && !normalized.startsWith('+')) {
      // If starts with 91, add +
      if (normalized.startsWith('91') && normalized.length > 10) {
        return '+$normalized';
      }
      // If exactly 10 digits, add +91 (Indian number without country code)
      if (normalized.length == 10) {
        return '+91$normalized';
      }
      // Otherwise add +91
      return '+91$normalized';
    }
    
    return normalized;
  }
  
  /// Check which contacts are registered on LenDen
  Future<List<RegisteredContact>> findRegisteredContacts(
    List<String> phoneNumbers,
  ) async {
    try {
      print('🔍 Checking ${phoneNumbers.length} numbers against database...');
      
      // Create multiple variations of each phone number for better matching
      final Set<String> allVariations = {};
      for (var phone in phoneNumbers) {
        allVariations.addAll(_generatePhoneVariations(phone));
      }
      
      print('📊 Generated ${allVariations.length} phone variations for matching');
      
      // Split into smaller batches to avoid "414 Request-URI Too Large" error
      const batchSize = 100; // Process 100 variations at a time
      final variationsList = allVariations.toList();
      final registeredContacts = <RegisteredContact>[];
      final seenUserIds = <String>{}; // Track to avoid duplicates
      
      for (var i = 0; i < variationsList.length; i += batchSize) {
        final end = (i + batchSize < variationsList.length) 
            ? i + batchSize 
            : variationsList.length;
        final batch = variationsList.sublist(i, end);
        
        print('🔄 Processing batch ${(i ~/ batchSize) + 1}/${(variationsList.length / batchSize).ceil()} (${batch.length} variations)');
        
        try {
          final response = await _supabase
              .from('users')
              .select('id, phone, owner_name, business_name, profile_photo_url, role')
              .inFilter('phone', batch);
          
          for (var user in response as List) {
            final userId = user['id'];
            // Avoid duplicates from multiple variations matching same user
            if (!seenUserIds.contains(userId)) {
              seenUserIds.add(userId);
              registeredContacts.add(RegisteredContact(
                userId: userId,
                phone: user['phone'],
                name: user['business_name'] ?? user['owner_name'] ?? 'Unknown',
                photoUrl: user['profile_photo_url'],
                isVendor: user['role'] == 'vendor',
              ));
            }
          }
        } catch (e) {
          print('⚠️ Error in batch ${(i ~/ batchSize) + 1}: $e');
          // Continue with next batch even if one fails
        }
      }
      
      print('✅ Found ${registeredContacts.length} registered contacts');
      return registeredContacts;
    } catch (e) {
      print('❌ Error finding registered contacts: $e');
      return [];
    }
  }
  
  /// Generate all possible variations of a phone number for matching
  List<String> _generatePhoneVariations(String phone) {
    final variations = <String>[];
    
    // Remove all non-digit characters except +
    final digitsOnly = phone.replaceAll(RegExp(r'[^\d+]'), '');
    
    // Remove + to get pure digits
    final pureDigits = digitsOnly.replaceAll('+', '');
    
    // For Indian numbers (starts with 91 or is 10 digits)
    if (pureDigits.startsWith('91') && pureDigits.length >= 12) {
      // Remove the 91 prefix to get the 10-digit number
      final tenDigit = pureDigits.substring(2);
      
      variations.add('+91$tenDigit');   // +919923057390
      variations.add('91$tenDigit');     // 919923057390
      variations.add(tenDigit);          // 9923057390
    } else if (pureDigits.length == 10) {
      // It's a 10-digit number
      variations.add('+91$pureDigits');  // +919923057390
      variations.add('91$pureDigits');   // 919923057390
      variations.add(pureDigits);        // 9923057390
    } else {
      // For other formats, add as-is and with +91
      variations.add(pureDigits);
      variations.add('+$pureDigits');
      if (!pureDigits.startsWith('91')) {
        variations.add('+91$pureDigits');
        variations.add('91$pureDigits');
      }
    }
    
    return variations;
  }
  
  /// Sync contacts and return categorized list
  Future<ContactSyncResult> syncContacts() async {
    // Get device contacts
    final deviceContacts = await getDeviceContacts();
    
    // Extract phone numbers
    final phoneNumbers = extractPhoneNumbers(deviceContacts);
    
    // Find registered users
    final registeredContacts = await findRegisteredContacts(phoneNumbers);
    
    // Categorize contacts
    final onLenDen = <RegisteredContact>[];
    final notOnLenDen = <Contact>[];
    
    // Create a map of all phone variations to registered contacts for faster lookup
    final phoneToContact = <String, RegisteredContact>{};
    for (var rc in registeredContacts) {
      // Generate variations for each registered contact's phone
      final variations = _generatePhoneVariations(rc.phone);
      for (var variation in variations) {
        phoneToContact[variation] = rc;
      }
    }
    
    for (var deviceContact in deviceContacts) {
      final contactPhones = deviceContact.phones
          .map((p) => _normalizePhoneNumber(p.number))
          .toList();
      
      // Generate variations for each contact phone and check if any match
      RegisteredContact? matchedContact;
      for (var phone in contactPhones) {
        final variations = _generatePhoneVariations(phone);
        for (var variation in variations) {
          if (phoneToContact.containsKey(variation)) {
            matchedContact = phoneToContact[variation]!;
            break;
          }
        }
        if (matchedContact != null) break;
      }
      
      if (matchedContact != null) {
        // Only add if not already in the list (avoid duplicates)
        if (!onLenDen.any((c) => c.userId == matchedContact!.userId)) {
          onLenDen.add(matchedContact);
        }
      } else {
        if (contactPhones.isNotEmpty) {
          notOnLenDen.add(deviceContact);
        }
      }
    }
    
    // Auto-save synced contacts using SavedContactsManager
    try {
      for (var contact in onLenDen) {
        await SavedContactsManager.addContact(
          userId: contact.userId,
          phone: contact.phone,
          name: contact.name,
          photoUrl: contact.photoUrl,
          isVendor: contact.isVendor,
        );
      }
      print('✅ Saved ${onLenDen.length} contacts to local storage');
    } catch (e) {
      print('⚠️ Failed to save contacts locally: $e');
    }
    
    return ContactSyncResult(
      onLenDen: onLenDen,
      notOnLenDen: notOnLenDen,
      totalContacts: deviceContacts.length,
    );
  }
}

/// Model for registered contact
class RegisteredContact {
  final String userId;
  final String phone;
  final String name;
  final String? photoUrl;
  final bool isVendor;
  
  RegisteredContact({
    required this.userId,
    required this.phone,
    required this.name,
    this.photoUrl,
    required this.isVendor,
  });
}

/// Model for contact sync result
class ContactSyncResult {
  final List<RegisteredContact> onLenDen;
  final List<Contact> notOnLenDen;
  final int totalContacts;
  
  ContactSyncResult({
    required this.onLenDen,
    required this.notOnLenDen,
    required this.totalContacts,
  });
}
