import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../shared/models/item_model.dart';

/// Repository for category management
class CategoryRepository {
  final SupabaseClient _supabase;
  final _uuid = const Uuid();

  CategoryRepository(this._supabase);

  /// Get all categories
  Future<List<CategoryModel>> getCategories() async {
    try {
      print('📂 Fetching categories...');
      
      final response = await _supabase
          .from('categories')
          .select()
          .order('name', ascending: true);
      
      final categories = (response as List)
          .map((json) => CategoryModel.fromJson(json))
          .toList();
      
      print('✅ Fetched ${categories.length} categories');
      return categories;
    } catch (e) {
      print('❌ Error fetching categories: $e');
      throw Exception('Failed to fetch categories: $e');
    }
  }

  /// Create a new category
  Future<CategoryModel> createCategory({
    required String name,
    String? description,
    String? icon,
  }) async {
    try {
      print('📂 Creating category: $name');
      
      final categoryData = {
        'id': _uuid.v4(),
        'name': name,
        'description': description,
        'icon': icon,
        'created_at': DateTime.now().toIso8601String(),
      };
      
      final response = await _supabase
          .from('categories')
          .insert(categoryData)
          .select()
          .single();
      
      final category = CategoryModel.fromJson(response);
      print('✅ Category created');
      return category;
    } catch (e) {
      print('❌ Error creating category: $e');
      throw Exception('Failed to create category: $e');
    }
  }

  /// Update a category
  Future<CategoryModel> updateCategory(
    String id,
    Map<String, dynamic> data,
  ) async {
    try {
      print('📂 Updating category: $id');
      
      final response = await _supabase
          .from('categories')
          .update(data)
          .eq('id', id)
          .select()
          .single();
      
      final category = CategoryModel.fromJson(response);
      print('✅ Category updated');
      return category;
    } catch (e) {
      print('❌ Error updating category: $e');
      throw Exception('Failed to update category: $e');
    }
  }

  /// Delete a category
  Future<void> deleteCategory(String id) async {
    try {
      print('🗑️ Deleting category: $id');
      
      // Check if category has items
      final itemCount = await getItemCountForCategory(id);
      if (itemCount > 0) {
        throw Exception('Cannot delete category with $itemCount item(s). Remove items first.');
      }
      
      await _supabase
          .from('categories')
          .delete()
          .eq('id', id);
      
      print('✅ Category deleted');
    } catch (e) {
      print('❌ Error deleting category: $e');
      throw Exception('Failed to delete category: $e');
    }
  }

  /// Get item count for a category
  Future<int> getItemCountForCategory(String categoryId) async {
    try {
      final response = await _supabase
          .from('items')
          .select('id')
          .eq('category_id', categoryId);
      
      return (response as List).length;
    } catch (e) {
      print('❌ Error getting item count: $e');
      return 0;
    }
  }
}
