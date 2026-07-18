import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../../shared/models/item_model.dart';
import '../../data/catalog_repository.dart';
import '../../data/category_repository.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

/// Catalog repository provider
final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  return CatalogRepository(supabase);
});

/// Category repository provider
final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  return CategoryRepository(supabase);
});

/// Vendor items provider
final vendorItemsProvider = FutureProvider.family<List<ItemModel>, String>((ref, vendorId) async {
  final repo = ref.watch(catalogRepositoryProvider);
  return await repo.getVendorItems(vendorId);
});

/// Current vendor items provider (for logged-in vendor)
final myItemsProvider = FutureProvider<List<ItemModel>>((ref) async {
  final authState = ref.watch(authStateProvider);
  final user = authState.user;
  if (user == null || !user.isVendor) return [];

  final repo = ref.watch(catalogRepositoryProvider);
  return await repo.getVendorItems(user.id);
});

/// Categories provider
final categoriesProvider = FutureProvider<List<CategoryModel>>((ref) async {
  final repo = ref.watch(categoryRepositoryProvider);
  return await repo.getCategories();
});

/// Category state notifier for category management
final categoryStateProvider = StateNotifierProvider<CategoryStateNotifier, CatalogState>((ref) {
  final repo = ref.watch(categoryRepositoryProvider);
  return CategoryStateNotifier(repo);
});

/// Item details provider
final itemDetailsProvider = FutureProvider.family<ItemModel?, String>((ref, itemId) async {
  final repo = ref.watch(catalogRepositoryProvider);
  return await repo.getItemById(itemId);
});

/// Catalog state notifier for item management
final catalogStateProvider = StateNotifierProvider<CatalogStateNotifier, CatalogState>((ref) {
  final repo = ref.watch(catalogRepositoryProvider);
  return CatalogStateNotifier(repo);
});

/// Catalog state
class CatalogState {
  final bool isLoading;
  final String? error;
  final String? successMessage;

  CatalogState({
    this.isLoading = false,
    this.error,
    this.successMessage,
  });

  CatalogState copyWith({
    bool? isLoading,
    String? error,
    String? successMessage,
  }) {
    return CatalogState(
      isLoading: isLoading ?? this.isLoading,
      error: error,
      successMessage: successMessage,
    );
  }
}

/// Catalog state notifier
class CatalogStateNotifier extends StateNotifier<CatalogState> {
  final CatalogRepository _repo;

  CatalogStateNotifier(this._repo) : super(CatalogState());

  /// Create new item
  Future<ItemModel?> createItem(Map<String, dynamic> itemData) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final item = await _repo.createItem(itemData);
      state = state.copyWith(
        isLoading: false,
        successMessage: 'Item created successfully',
      );
      return item;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return null;
    }
  }

  /// Update item
  Future<ItemModel?> updateItem(String itemId, Map<String, dynamic> updates) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final item = await _repo.updateItem(itemId, updates);
      state = state.copyWith(
        isLoading: false,
        successMessage: 'Item updated successfully',
      );
      return item;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return null;
    }
  }

  /// Delete item
  Future<bool> deleteItem(String itemId) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      await _repo.deleteItem(itemId);
      state = state.copyWith(
        isLoading: false,
        successMessage: 'Item deleted successfully',
      );
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Update stock status
  Future<bool> updateStockStatus(String itemId, StockStatus status) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      await _repo.updateStockStatus(itemId, status);
      state = state.copyWith(
        isLoading: false,
        successMessage: 'Stock status updated',
      );
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Clear messages
  void clearMessages() {
    state = state.copyWith(error: null, successMessage: null);
  }
}

/// Category state notifier
class CategoryStateNotifier extends StateNotifier<CatalogState> {
  final CategoryRepository _repo;

  CategoryStateNotifier(this._repo) : super(CatalogState());

  /// Create new category
  Future<CategoryModel?> createCategory({
    required String name,
    String? description,
    String? icon,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final category = await _repo.createCategory(
        name: name,
        description: description,
        icon: icon,
      );
      state = state.copyWith(
        isLoading: false,
        successMessage: 'Category created successfully',
      );
      return category;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return null;
    }
  }

  /// Update category
  Future<CategoryModel?> updateCategory(
    String categoryId,
    Map<String, dynamic> updates,
  ) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final category = await _repo.updateCategory(categoryId, updates);
      state = state.copyWith(
        isLoading: false,
        successMessage: 'Category updated successfully',
      );
      return category;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return null;
    }
  }

  /// Delete category
  Future<bool> deleteCategory(String categoryId) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      await _repo.deleteCategory(categoryId);
      state = state.copyWith(
        isLoading: false,
        successMessage: 'Category deleted successfully',
      );
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Get item count for category
  Future<int> getItemCount(String categoryId) async {
    try {
      return await _repo.getItemCountForCategory(categoryId);
    } catch (e) {
      return 0;
    }
  }

  /// Clear messages
  void clearMessages() {
    state = state.copyWith(error: null, successMessage: null);
  }
}
