import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:image_picker/image_picker.dart';
import '../../../shared/models/item_model.dart';
import '../../../core/config/imagekit_config.dart';

/// Repository for catalog/item operations
class CatalogRepository {
  final SupabaseClient _supabase;
  final _uuid = const Uuid();

  CatalogRepository(this._supabase);

  /// Get all items for a vendor
  Future<List<ItemModel>> getVendorItems(String vendorId) async {
    try {
      print('📦 Fetching items for vendor: $vendorId');
      
      final response = await _supabase
          .from('items')
          .select()
          .eq('vendor_id', vendorId)
          .order('created_at', ascending: false);

      // Handle empty response (response is List from Supabase)
      final responseList = response as List;
      if (responseList.isEmpty) {
        print('✅ Vendor has no items yet');
        return [];
      }

      final items = <ItemModel>[];
      for (final json in responseList) {
        try {
          final item = ItemModel.fromJson(json as Map<String, dynamic>);
          items.add(item);
        } catch (e) {
          print('⚠️ Skipping invalid item: $e');
          // Continue parsing other items
        }
      }
      
      print('✅ Fetched ${items.length} items');
      return items;
    } catch (e) {
      print('❌ Error fetching items: $e');
      // Return empty list instead of throwing to prevent red screen
      return [];
    }
  }

  /// Get item by ID
  Future<ItemModel?> getItemById(String itemId) async {
    try {
      final response = await _supabase
          .from('items')
          .select()
          .eq('id', itemId)
          .maybeSingle();

      if (response == null) return null;
      return ItemModel.fromJson(response);
    } catch (e) {
      print('❌ Error fetching item: $e');
      return null;
    }
  }

  /// Create new item
  Future<ItemModel> createItem(Map<String, dynamic> itemData) async {
    try {
      print('📦 Creating new item: ${itemData['name']}');
      
      final response = await _supabase
          .from('items')
          .insert(itemData)
          .select()
          .single();

      print('✅ Item created successfully');
      return ItemModel.fromJson(response);
    } catch (e) {
      print('❌ Error creating item: $e');
      throw Exception('Failed to create item: $e');
    }
  }

  /// Update item
  Future<ItemModel> updateItem(String itemId, Map<String, dynamic> updates) async {
    try {
      print('📦 Updating item: $itemId');
      
      updates['updated_at'] = DateTime.now().toIso8601String();
      
      final response = await _supabase
          .from('items')
          .update(updates)
          .eq('id', itemId)
          .select()
          .single();

      print('✅ Item updated successfully');
      return ItemModel.fromJson(response);
    } catch (e) {
      print('❌ Error updating item: $e');
      throw Exception('Failed to update item: $e');
    }
  }

  /// Delete item
  Future<void> deleteItem(String itemId) async {
    try {
      print('🗑️ Deleting item: $itemId');
      await _supabase.from('items').delete().eq('id', itemId);
      print('✅ Item deleted successfully');
    } catch (e) {
      print('❌ Error deleting item: $e');
      throw Exception('Failed to delete item: $e');
    }
  }

  /// Upload item images
  Future<List<String>> uploadItemImages(List<File> images) async {
    try {
      print('📸 Uploading ${images.length} images to ImageKit...');
      
      // Convert Files to XFiles for ImageKit
      final xFiles = images.map((file) => XFile(file.path)).toList();
      
      // Try ImageKit first
      try {
        final urls = await ImageKitConfig.uploadMultipleImages(
          imageFiles: xFiles,
          folder: '/catalog',
        );
        
        print('✅ Uploaded ${urls.length} images to ImageKit');
        return urls;
      } catch (e) {
        print('⚠️ ImageKit failed, falling back to Supabase Storage: $e');
        return await _uploadToSupabaseStorage(images);
      }
    } catch (e) {
      print('❌ Error uploading images: $e');
      throw Exception('Failed to upload images: $e');
    }
  }

  /// Fallback: Upload to Supabase Storage
  Future<List<String>> _uploadToSupabaseStorage(List<File> images) async {
    final uploadedUrls = <String>[];
    
    for (final image in images) {
      final bytes = await image.readAsBytes();
      final fileName = 'item_${_uuid.v4()}.jpg';
      
      await _supabase.storage
          .from('item-images')
          .uploadBinary(fileName, bytes);
      
      final url = _supabase.storage
          .from('item-images')
          .getPublicUrl(fileName);
      
      uploadedUrls.add(url);
    }
    
    print('✅ Uploaded ${uploadedUrls.length} images to Supabase Storage');
    return uploadedUrls;
  }

  /// Delete item image
  Future<void> deleteItemImage(String imageUrl) async {
    try {
      print('🗑️ Deleting image: $imageUrl');
      
      final uri = Uri.parse(imageUrl);
      final fileName = uri.pathSegments.last;
      
      await _supabase.storage
          .from('item-images')
          .remove([fileName]);
      
      print('✅ Image deleted');
    } catch (e) {
      print('❌ Error deleting image: $e');
      // Don't throw - deletion failure shouldn't break the flow
    }
  }

  /// Get all categories
  Future<List<CategoryModel>> getCategories() async {
    try {
      final response = await _supabase
          .from('categories')
          .select()
          .order('name');

      return (response as List)
          .map((json) => CategoryModel.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      print('❌ Error fetching categories: $e');
      return [];
    }
  }

  /// Search items
  Future<List<ItemModel>> searchItems(String query, String? vendorId) async {
    try {
      print('🔍 Searching items: $query');
      
      var queryBuilder = _supabase
          .from('items')
          .select()
          .or('name.ilike.%$query%,description.ilike.%$query%,sku.ilike.%$query%');

      if (vendorId != null) {
        queryBuilder = queryBuilder.eq('vendor_id', vendorId);
      }

      final response = await queryBuilder.order('created_at', ascending: false);

      final items = (response as List)
          .map((json) => ItemModel.fromJson(json as Map<String, dynamic>))
          .toList();
      
      print('✅ Found ${items.length} items');
      return items;
    } catch (e) {
      print('❌ Error searching items: $e');
      return [];
    }
  }

  /// Update stock status
  Future<void> updateStockStatus(String itemId, StockStatus status) async {
    try {
      print('📦 Updating stock status: $itemId -> ${status.value}');
      
      await _supabase
          .from('items')
          .update({
            'stock_status': status.value,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', itemId);
      
      print('✅ Stock status updated');
    } catch (e) {
      print('❌ Error updating stock status: $e');
      throw Exception('Failed to update stock status: $e');
    }
  }

  /// Bulk create items (for Excel import)
  Future<List<ItemModel>> bulkCreateItems(List<Map<String, dynamic>> itemsData) async {
    try {
      print('📦 Bulk creating ${itemsData.length} items...');
      
      final response = await _supabase
          .from('items')
          .insert(itemsData)
          .select();

      final items = (response as List)
          .map((json) => ItemModel.fromJson(json as Map<String, dynamic>))
          .toList();
      
      print('✅ Created ${items.length} items');
      return items;
    } catch (e) {
      print('❌ Error bulk creating items: $e');
      throw Exception('Failed to bulk create items: $e');
    }
  }
}
