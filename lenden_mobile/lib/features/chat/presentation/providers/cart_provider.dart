import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lenden_mobile/shared/models/item_model.dart';

/// Cart item model
class CartItem {
  final ItemModel item;
  final double quantity;
  final double unitPrice;
  final String? notes;

  CartItem({
    required this.item,
    required this.quantity,
    required this.unitPrice,
    this.notes,
  });

  double get total => quantity * unitPrice;

  CartItem copyWith({
    ItemModel? item,
    double? quantity,
    double? unitPrice,
    String? notes,
  }) {
    return CartItem(
      item: item ?? this.item,
      quantity: quantity ?? this.quantity,
      unitPrice: unitPrice ?? this.unitPrice,
      notes: notes ?? this.notes,
    );
  }
}

/// Cart state
class CartState {
  final Map<String, CartItem> items;
  final String? vendorId;
  final String? chatId;

  CartState({
    this.items = const {},
    this.vendorId,
    this.chatId,
  });

  double get subtotal {
    return items.values.fold(0, (sum, item) => sum + item.total);
  }

  int get itemCount => items.length;

  CartState copyWith({
    Map<String, CartItem>? items,
    String? vendorId,
    String? chatId,
  }) {
    return CartState(
      items: items ?? this.items,
      vendorId: vendorId ?? this.vendorId,
      chatId: chatId ?? this.chatId,
    );
  }
}

/// Cart notifier
class CartNotifier extends StateNotifier<CartState> {
  CartNotifier() : super(CartState());

  /// Initialize cart with vendor and chat context
  void initialize(String vendorId, String chatId) {
    state = CartState(vendorId: vendorId, chatId: chatId);
  }

  /// Add item to cart
  void addItem(ItemModel item, double quantity, double unitPrice) {
    final updatedItems = Map<String, CartItem>.from(state.items);
    
    if (updatedItems.containsKey(item.id)) {
      // Update existing item
      final existing = updatedItems[item.id]!;
      updatedItems[item.id] = existing.copyWith(
        quantity: existing.quantity + quantity,
      );
    } else {
      // Add new item
      updatedItems[item.id] = CartItem(
        item: item,
        quantity: quantity,
        unitPrice: unitPrice,
      );
    }

    state = state.copyWith(items: updatedItems);
  }

  /// Update item quantity
  void updateQuantity(String itemId, double quantity) {
    final updatedItems = Map<String, CartItem>.from(state.items);
    
    if (quantity <= 0) {
      updatedItems.remove(itemId);
    } else if (updatedItems.containsKey(itemId)) {
      updatedItems[itemId] = updatedItems[itemId]!.copyWith(quantity: quantity);
    }

    state = state.copyWith(items: updatedItems);
  }

  /// Remove item from cart
  void removeItem(String itemId) {
    final updatedItems = Map<String, CartItem>.from(state.items);
    updatedItems.remove(itemId);
    state = state.copyWith(items: updatedItems);
  }

  /// Clear cart
  void clear() {
    state = CartState(vendorId: state.vendorId, chatId: state.chatId);
  }

  /// Update item notes
  void updateNotes(String itemId, String notes) {
    final updatedItems = Map<String, CartItem>.from(state.items);
    
    if (updatedItems.containsKey(itemId)) {
      updatedItems[itemId] = updatedItems[itemId]!.copyWith(notes: notes);
    }

    state = state.copyWith(items: updatedItems);
  }
}

/// Cart provider
final cartProvider = StateNotifierProvider<CartNotifier, CartState>((ref) {
  return CartNotifier();
});
