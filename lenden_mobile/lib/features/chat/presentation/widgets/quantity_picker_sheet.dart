import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/models/item_model.dart';
import '../providers/cart_provider.dart';

/// Quantity Picker Bottom Sheet
class QuantityPickerSheet extends ConsumerStatefulWidget {
  final ItemModel item;

  const QuantityPickerSheet({
    super.key,
    required this.item,
  });

  @override
  ConsumerState<QuantityPickerSheet> createState() => _QuantityPickerSheetState();
}

class _QuantityPickerSheetState extends ConsumerState<QuantityPickerSheet> {
  late TextEditingController _quantityController;
  late TextEditingController _notesController;
  double _quantity = 1;

  @override
  void initState() {
    super.initState();
    
    // Check if item is already in cart
    final cart = ref.read(cartProvider);
    final existingItem = cart.items[widget.item.id];
    
    _quantity = existingItem?.quantity ?? widget.item.minOrderQty;
    _quantityController = TextEditingController(text: _quantity.toString());
    _notesController = TextEditingController(text: existingItem?.notes ?? '');
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _updateQuantity(double delta) {
    setState(() {
      _quantity = (_quantity + delta).clamp(
        widget.item.minOrderQty,
        double.infinity,
      );
      _quantityController.text = _quantity.toString();
    });
  }

  void _addToCart() {
    if (_quantity <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid quantity')),
      );
      return;
    }

    // Only check stock status (in stock vs out of stock)
    // Do NOT check quantity - buyers can order unlimited if item is in stock
    if (!widget.item.isInStock) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This item is currently out of stock'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    ref.read(cartProvider.notifier).addItem(
      widget.item,
      _quantity,
      widget.item.price ?? 0, // Use item's base price
    );

    if (_notesController.text.isNotEmpty) {
      ref.read(cartProvider.notifier).updateNotes(
        widget.item.id,
        _notesController.text,
      );
    }

    Navigator.pop(context);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${widget.item.name} added to cart'),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final isInCart = cart.items.containsKey(widget.item.id);

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Handle bar
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Item details
              Row(
                children: [
                  // Image
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: widget.item.images.isNotEmpty
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(
                              widget.item.images.first,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.inventory_2,
                                size: 32,
                                color: Colors.grey,
                              ),
                            ),
                          )
                        : const Icon(
                            Icons.inventory_2,
                            size: 32,
                            color: Colors.grey,
                          ),
                  ),
                  const SizedBox(width: 16),

                  // Details
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.item.name,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Unit: ${widget.item.unit}',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Min Order: ${widget.item.minOrderQty} ${widget.item.unit}',
                          style: const TextStyle(
                              fontSize: 12,
                              color: Colors.orange,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Stock status - use stockStatus enum
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: widget.item.isInStock
                      ? Colors.green.shade50
                      : Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: widget.item.isInStock
                        ? Colors.green.shade200
                        : Colors.red.shade200,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      widget.item.isInStock
                          ? Icons.check_circle
                          : Icons.warning,
                      color: widget.item.isInStock
                          ? Colors.green
                          : Colors.red,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      widget.item.isInStock
                          ? 'Available'
                          : 'Out of Stock',
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Quantity selector
              const Text(
                'Quantity',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  // Minus button
                  IconButton(
                    onPressed: () => _updateQuantity(-1),
                    icon: const Icon(Icons.remove_circle_outline),
                    color: Colors.red,
                    iconSize: 32,
                  ),

                  // Quantity input
                  Expanded(
                    child: TextField(
                      controller: _quantityController,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(vertical: 12),
                      ),
                      onChanged: (value) {
                        setState(() {
                          _quantity = double.tryParse(value) ?? _quantity;
                        });
                      },
                    ),
                  ),

                  // Plus button
                  IconButton(
                    onPressed: () => _updateQuantity(1),
                    icon: const Icon(Icons.add_circle_outline),
                    color: Colors.green,
                    iconSize: 32,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Notes
              TextField(
                controller: _notesController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                  hintText: 'Add any special requirements...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 24),

              // Action buttons
              Row(
                children: [
                  if (isInCart) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          ref.read(cartProvider.notifier).removeItem(widget.item.id);
                          Navigator.pop(context);
                        },
                        icon: const Icon(Icons.delete),
                        label: const Text('Remove'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _addToCart,
                      icon: Icon(isInCart ? Icons.update : Icons.add_shopping_cart),
                      label: Text(isInCart ? 'Update Cart' : 'Add to Cart'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
