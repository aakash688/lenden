import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../shared/models/user_model.dart';
import '../../../../shared/models/item_model.dart';
import '../../../contacts/data/contact_repository.dart';
import '../../../catalog/data/catalog_repository.dart';
import '../providers/orders_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../chat/presentation/providers/cart_provider.dart';

/// Create RFQ screen with multi-step form
/// Supports both buyer-initiated and vendor-initiated (on behalf of customer) RFQs
class CreateRfqScreen extends ConsumerStatefulWidget {
  const CreateRfqScreen({super.key});

  @override
  ConsumerState<CreateRfqScreen> createState() => _CreateRfqScreenState();
}

class _CreateRfqScreenState extends ConsumerState<CreateRfqScreen> {
  final _notesController = TextEditingController();
  final _searchController = TextEditingController();
  final Map<String, TextEditingController> _quantityControllers = {}; // itemId -> TextEditingController

  int _currentStep = 0;
  UserModel? _selectedCounterparty; // Vendor for buyers, Buyer for vendors
  DateTime? _deliveryDate;
  final Map<String, double> _selectedItems = {}; // itemId -> quantity
  List<UserModel> _searchedUsers = [];
  List<ItemModel> _availableItems = [];
  bool _isLoadingItems = false;

  bool get _isVendor {
    final user = ref.read(authStateProvider).user;
    return user?.role == UserRole.vendor;
  }

  /// Get first letter of display name safely
  String _getInitial(String displayName) {
    if (displayName.isEmpty) return '?';
    return displayName[0].toUpperCase();
  }

  /// Create a fallback item when item is not found in available items
  ItemModel _createFallbackItem(String itemId, {String name = 'Unknown Item'}) {
    return ItemModel(
      id: itemId,
      vendorId: '',
      name: name,
      unit: 'pcs',
      price: 0,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  @override
  void initState() {
    super.initState();
    
    // Check if coming from cart with pre-populated items
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      
      if (args?['fromCart'] == true) {
        final cart = ref.read(cartProvider);
        if (cart.items.isNotEmpty) {
          setState(() {
            // Pre-populate items from cart and add to _availableItems
            for (final cartItem in cart.items.values) {
              _selectedItems[cartItem.item.id] = cartItem.quantity;
              
              // Add cart item to available items (important!)
              if (!_availableItems.any((item) => item.id == cartItem.item.id)) {
                _availableItems.add(cartItem.item);
              }
              
              // Create controllers for cart items
              if (!_quantityControllers.containsKey(cartItem.item.id)) {
                _quantityControllers[cartItem.item.id] = TextEditingController(
                  text: cartItem.quantity.toString(),
                );
              }
            }
            
            // If vendor and chat info provided, pre-select them
            if (args?['vendorId'] != null && !_isVendor) {
              // For buyers: pre-select vendor and skip to step 2 (quantities)
              final vendorId = args!['vendorId'] as String;
              final vendorName = args['vendorName'] as String?;
              
              _selectedCounterparty = UserModel(
                id: vendorId,
                phone: 'N/A', // Placeholder until we fetch full details
                role: UserRole.vendor,
                status: UserStatus.active,
                createdAt: DateTime.now(),
                updatedAt: DateTime.now(),
                businessName: vendorName ?? 'Vendor',
              );
              
              // Skip to quantities step (step 2) for buyers with pre-filled cart
              _currentStep = 2;
            }
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _notesController.dispose();
    _searchController.dispose();
    // Dispose all quantity controllers
    for (final controller in _quantityControllers.values) {
      controller.dispose();
    }
    _quantityControllers.clear();
    super.dispose();
  }

  Future<void> _searchUsers(String query) async {
    if (query.isEmpty) {
      setState(() => _searchedUsers = []);
      return;
    }

    try {
      final contactRepo = ContactRepository(supabase);
      final currentUser = ref.read(authStateProvider).user;
      if (currentUser == null) return;

      // Restrict search results to the user's saved contacts OR chat partners.
      // This avoids exposing the full vendor directory to every user.
      final targetRole = _isVendor ? UserRole.buyer : UserRole.vendor;
      final users = await contactRepo.searchNetworkUsers(
        userId: currentUser.id,
        query: query,
        role: targetRole,
      );
      setState(() {
        // Vendors search for buyers, Buyers search for vendors (already filtered by repo)
        _searchedUsers = users;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Search error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _loadVendorItems(String vendorId) async {
    setState(() => _isLoadingItems = true);
    try {
      final catalogRepo = CatalogRepository(supabase);
      final items = await catalogRepo.getVendorItems(vendorId);
      setState(() {
        _availableItems = items;
        _isLoadingItems = false;
      });
    } catch (e) {
      setState(() => _isLoadingItems = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load items: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _selectDeliveryDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 7)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (picked != null) {
      setState(() => _deliveryDate = picked);
    }
  }

  Future<void> _submitRFQ() async {
    final currentUser = ref.read(authStateProvider).user;
    if (currentUser == null) return;

    if (!mounted) return;

    // Sync quantities from controllers to _selectedItems before submission
    print('🔄 Syncing quantities from controllers...');
    for (final entry in _quantityControllers.entries) {
      final itemId = entry.key;
      final controller = entry.value;
      final controllerText = controller.text.trim();
      print('   Controller for $itemId: "$controllerText"');
      
      if (controllerText.isEmpty) {
        // If controller is empty, check if we have a value in _selectedItems
        if (!_selectedItems.containsKey(itemId) || _selectedItems[itemId]! <= 0) {
          final item = _availableItems.firstWhere(
            (i) => i.id == itemId,
            orElse: () => _createFallbackItem(itemId, name: 'Item'),
          );
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Please enter quantity for ${item.name}'),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }
        // Use existing value from _selectedItems
        continue;
      }
      
      final qty = double.tryParse(controllerText);
      if (qty != null && qty > 0) {
        _selectedItems[itemId] = qty;
        print('   ✅ Synced: $itemId = $qty');
      } else {
        print('   ❌ Invalid quantity for $itemId: "$controllerText"');
        final item = _availableItems.firstWhere(
          (i) => i.id == itemId,
          orElse: () => _createFallbackItem(itemId, name: 'Item'),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Invalid quantity for ${item.name}: "$controllerText"'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
    }

    // Also check items that might not have controllers (shouldn't happen, but safety check)
    for (final entry in _selectedItems.entries) {
      if (entry.value <= 0) {
        final item = _availableItems.firstWhere(
          (i) => i.id == entry.key,
          orElse: () => _createFallbackItem(entry.key),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Please enter a valid quantity for ${item.name}'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
    }

    // Prepare RFQ data
    print('📦 Preparing RFQ items for submission...');
    final rfqItems = _selectedItems.entries.map((entry) {
      print('📦 RFQ Item: itemId=${entry.key}, quantity=${entry.value} (type: ${entry.value.runtimeType})');
      return {
        'item_id': entry.key,
        'itemId': entry.key,  // Support both for compatibility
        'quantity': entry.value,
        'notes': null,  // Add notes field
      };
    }).toList();
    
    print('📦 Total RFQ items to submit: ${rfqItems.length}');

    // Determine buyer and vendor based on who's creating the RFQ
    final String buyerId;
    final String vendorId;
    
    if (_isVendor) {
      // Vendor creating RFQ on behalf of buyer (phone order)
      buyerId = _selectedCounterparty!.id;
      vendorId = currentUser.id;
    } else {
      // Buyer creating RFQ
      buyerId = currentUser.id;
      vendorId = _selectedCounterparty!.id;
    }

    final result = await ref.read(ordersStateProvider.notifier).createRFQ(
          buyerId: buyerId,
          vendorId: vendorId,
          items: rfqItems,
          notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
        );

    if (!mounted) return;

    if (result != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('RFQ created successfully'),
          backgroundColor: Colors.green,
        ),
      );
      
      // Clear cart after successful RFQ creation
      if (mounted) {
        ref.read(cartProvider.notifier).clear();
      }
      
      Navigator.pop(context, true);
    } else {
      final error = ref.read(ordersStateProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error ?? 'Failed to create RFQ'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ordersState = ref.watch(ordersStateProvider);
    final currentUser = ref.watch(authStateProvider).user;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isVendor ? 'Create RFQ (for Customer)' : 'Create RFQ'),
      ),
      body: Stepper(
        currentStep: _currentStep,
        controlsBuilder: (context, details) {
          // On the Review step, the "Continue" button is confusing (submission is handled
          // by the "Submit RFQ" button inside the review content). Keep only Back.
          if (_currentStep == 3) {
            return Row(
              children: [
                TextButton(
                  onPressed: details.onStepCancel,
                  child: const Text('Back'),
                ),
              ],
            );
          }

          return Row(
            children: [
              ElevatedButton(
                onPressed: details.onStepContinue,
                child: Text(_currentStep == 2 ? 'Review' : 'Continue'),
              ),
              const SizedBox(width: 12),
              TextButton(
                onPressed: details.onStepCancel,
                child: Text(_currentStep == 0 ? 'Cancel' : 'Back'),
              ),
            ],
          );
        },
        onStepContinue: () {
          if (_currentStep == 0) {
            if (_selectedCounterparty == null) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(_isVendor 
                      ? 'Please select a buyer' 
                      : 'Please select a vendor'),
                  backgroundColor: Colors.red,
                ),
              );
              return;
            }
            // Load items from the selected vendor
            final vendorIdToLoad = _isVendor ? currentUser!.id : _selectedCounterparty!.id;
            _loadVendorItems(vendorIdToLoad);
          } else if (_currentStep == 1) {
            if (_selectedItems.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Please select at least one item'),
                  backgroundColor: Colors.red,
                ),
              );
              return;
            }
          } else if (_currentStep == 2) {
            // Validate quantities
            bool hasInvalidQuantity = false;
            for (final qty in _selectedItems.values) {
              if (qty <= 0) {
                hasInvalidQuantity = true;
                break;
              }
            }
            if (hasInvalidQuantity) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Please enter valid quantities'),
                  backgroundColor: Colors.red,
                ),
              );
              return;
            }
          }

          if (_currentStep < 3) {
            setState(() => _currentStep++);
          }
        },
        onStepCancel: () {
          if (_currentStep > 0) {
            setState(() => _currentStep--);
          }
        },
        onStepTapped: (step) {
          // Allow going back but not forward
          if (step < _currentStep) {
            setState(() => _currentStep = step);
          }
        },
        steps: [
          // Step 1: Select Counterparty
          Step(
            title: Text(_isVendor ? 'Select Buyer' : 'Select Vendor'),
            isActive: _currentStep >= 0,
            state: _currentStep > 0 ? StepState.complete : StepState.indexed,
            content: _buildCounterpartySelection(),
          ),

          // Step 2: Select Items
          Step(
            title: const Text('Select Items'),
            isActive: _currentStep >= 1,
            state: _currentStep > 1 ? StepState.complete : StepState.indexed,
            content: _buildItemSelection(),
          ),

          // Step 3: Enter Quantities
          Step(
            title: const Text('Quantities'),
            isActive: _currentStep >= 2,
            state: _currentStep > 2 ? StepState.complete : StepState.indexed,
            content: _buildQuantityInput(),
          ),

          // Step 4: Review & Submit
          Step(
            title: const Text('Review'),
            isActive: _currentStep >= 3,
            state: _currentStep > 3 ? StepState.complete : StepState.indexed,
            content: _buildReview(ordersState),
          ),
        ],
      ),
    );
  }

  Widget _buildCounterpartySelection() {
    final String searchLabel = _isVendor ? 'Search Buyer' : 'Search Vendor';
    final String searchHint = 'Enter business name or phone';
    final String emptyMessage = _isVendor 
        ? 'Search buyers from your contacts or chats'
        : 'Search vendors from your contacts or chats';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_isVendor)
          Card(
            color: Colors.blue[50],
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Row(
                children: const [
                  Icon(Icons.info_outline, color: Colors.blue, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Creating RFQ on behalf of customer (e.g., phone order)',
                      style: TextStyle(color: Colors.blue, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        TextField(
          controller: _searchController,
          decoration: InputDecoration(
            labelText: searchLabel,
            hintText: searchHint,
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _searchController.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      setState(() {
                        _searchController.clear();
                        _searchedUsers = [];
                      });
                    },
                  )
                : null,
          ),
          onChanged: _searchUsers,
        ),
        const SizedBox(height: 16),

        if (_selectedCounterparty != null)
          Card(
            color: Colors.green[50],
            child: ListTile(
              leading: CircleAvatar(
                child: Text(_getInitial(_selectedCounterparty!.displayName)),
              ),
              title: Text(
                _selectedCounterparty!.displayName.isNotEmpty 
                    ? _selectedCounterparty!.displayName 
                    : 'Unknown',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(_selectedCounterparty!.phone.isNotEmpty 
                  ? _selectedCounterparty!.phone 
                  : 'No phone'),
              trailing: const Icon(Icons.check_circle, color: Colors.green),
            ),
          )
        else if (_searchedUsers.isNotEmpty)
          ...List.generate(_searchedUsers.length, (index) {
            final user = _searchedUsers[index];
            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  child: Text(_getInitial(user.displayName)),
                ),
                title: Text(user.displayName),
                subtitle: Text(user.phone),
                trailing: const Icon(Icons.arrow_forward),
                onTap: () {
                  setState(() {
                    _selectedCounterparty = user;
                    _searchController.clear();
                    _searchedUsers = [];
                  });
                },
              ),
            );
          })
        else
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Text(
              emptyMessage,
              style: const TextStyle(color: Colors.grey),
            ),
          ),
      ],
    );
  }

  Widget _buildItemSelection() {
    if (_isLoadingItems) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32.0),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_availableItems.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16.0),
        child: Text(
          _isVendor
              ? 'You have no items in your catalog. Add items first.'
              : 'This vendor has no items in their catalog',
          style: const TextStyle(color: Colors.grey),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _isVendor
              ? 'Select items for customer request:'
              : 'Select items from ${_selectedCounterparty?.displayName ?? "vendor"}\'s catalog:',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...List.generate(_availableItems.length, (index) {
          final item = _availableItems[index];
          final isSelected = _selectedItems.containsKey(item.id);

          return Card(
            child: CheckboxListTile(
              title: Text(item.name),
              subtitle: Text(
                'Unit: ${item.unit}${item.description != null ? '\n${item.description}' : ''}',
              ),
              value: isSelected,
              onChanged: (value) {
                setState(() {
                  if (value == true) {
                    _selectedItems[item.id] = 1.0; // Default quantity
                    // Create controller for this item's quantity input
                    if (!_quantityControllers.containsKey(item.id)) {
                      _quantityControllers[item.id] = TextEditingController(text: '1.0');
                    }
                  } else {
                    _selectedItems.remove(item.id);
                    // Dispose and remove controller
                    _quantityControllers[item.id]?.dispose();
                    _quantityControllers.remove(item.id);
                  }
                });
              },
            ),
          );
        }),
      ],
    );
  }

  Widget _buildQuantityInput() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Enter quantities for selected items:',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...List.generate(_selectedItems.length, (index) {
          final itemId = _selectedItems.keys.elementAt(index);
          final item = _availableItems.firstWhere(
            (i) => i.id == itemId,
            orElse: () => _createFallbackItem(itemId),
          );
          final quantity = _selectedItems[itemId] ?? 1.0;

          // Ensure controller exists for this item
          if (!_quantityControllers.containsKey(itemId)) {
            _quantityControllers[itemId] = TextEditingController(text: quantity.toString());
          }

          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('Quantity:'),
                      const SizedBox(width: 16),
                      Expanded(
                        child: TextFormField(
                          controller: _quantityControllers[itemId],
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(
                            hintText: 'Enter quantity',
                            suffixText: item.unit,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onChanged: (value) {
                            final trimmedValue = value.trim();
                            if (trimmedValue.isEmpty) {
                              // Don't update to 0.0 while user is typing - keep previous value
                              return;
                            }
                            
                            final qty = double.tryParse(trimmedValue);
                            if (qty != null && qty > 0) {
                              setState(() {
                                _selectedItems[itemId] = qty;
                                print('✅ Updated quantity for $itemId: $qty');
                              });
                            } else {
                              // Invalid input - show error but don't clear the field
                              print('⚠️ Invalid quantity input: "$trimmedValue"');
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildReview(OrdersState ordersState) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Review your RFQ:',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 16),

        // Vendor Info
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Buyer (Customer)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _selectedCounterparty?.displayName ?? '',
                  style: const TextStyle(fontSize: 16),
                ),
                Text(_selectedCounterparty?.phone ?? ''),
              ],
            ),
          ),
        ),

        // Items
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Items',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 8),
                ...List.generate(_selectedItems.length, (index) {
                  final itemId = _selectedItems.keys.elementAt(index);
                  final item = _availableItems.firstWhere(
                    (i) => i.id == itemId,
                    orElse: () => _createFallbackItem(itemId),
                  );
                  final quantity = _selectedItems[itemId] ?? 0;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(child: Text(item.name)),
                        Text(
                          '${quantity.toStringAsFixed(2)} ${item.unit}',
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),

        // Delivery Date
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Delivery Date (Optional)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: _selectDeliveryDate,
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        _deliveryDate == null
                            ? 'Tap to select delivery date'
                            : DateFormat('dd MMM yyyy').format(_deliveryDate!),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // Notes
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: TextFormField(
              controller: _notesController,
              decoration: const InputDecoration(
                labelText: 'Notes (Optional)',
                hintText: 'Add any special requirements...',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
            ),
          ),
        ),

        const SizedBox(height: 16),

        // Submit Button
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: ordersState.isLoading ? null : _submitRFQ,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: ordersState.isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Submit RFQ'),
          ),
        ),
      ],
    );
  }
}
