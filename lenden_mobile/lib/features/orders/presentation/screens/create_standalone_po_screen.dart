import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/models/user_model.dart';
import '../../../../shared/models/item_model.dart';
import '../../../contacts/data/contact_repository.dart';
import '../../../catalog/data/catalog_repository.dart';
import '../../../catalog/presentation/providers/catalog_provider.dart';
import '../providers/orders_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/config/supabase_config.dart';

/// Create standalone PO screen (without quote)
/// Use case: Direct orders for trusted buyers or skip RFQ/Quote process
class CreateStandalonePOScreen extends ConsumerStatefulWidget {
  const CreateStandalonePOScreen({super.key});

  @override
  ConsumerState<CreateStandalonePOScreen> createState() =>
      _CreateStandalonePOScreenState();
}

class _CreateStandalonePOScreenState
    extends ConsumerState<CreateStandalonePOScreen> {
  final _formKey = GlobalKey<FormState>();
  final _searchController = TextEditingController();
  final _discountController = TextEditingController(text: '0');
  final _otherChargesController = TextEditingController(text: '0');
  final _paymentTermsController = TextEditingController(text: 'Net 30');
  final _deliveryTermsController = TextEditingController(text: 'Standard delivery');
  final _shippingAddressController = TextEditingController();

  int _currentStep = 0;
  UserModel? _selectedCounterparty;
  bool _gstApplicable = true;
  final Map<String, _POItem> _selectedItems = {}; // itemId -> POItem
  List<UserModel> _searchedUsers = [];
  List<ItemModel> _availableItems = [];
  bool _isLoadingItems = false;
  String _paymentTermsDropdown = 'Net 30';

  @override
  void dispose() {
    _searchController.dispose();
    _discountController.dispose();
    _otherChargesController.dispose();
    _paymentTermsController.dispose();
    _deliveryTermsController.dispose();
    _shippingAddressController.dispose();
    super.dispose();
  }

  bool get _isVendor {
    final user = ref.read(authStateProvider).user;
    return user?.role == UserRole.vendor;
  }

  Future<void> _searchUsers(String query) async {
    if (query.isEmpty) {
      setState(() => _searchedUsers = []);
      return;
    }

    try {
      final contactRepo = ContactRepository(supabase);
      final users = await contactRepo.searchUsers(query);
      setState(() {
        // Vendors search for buyers, buyers search for vendors
        _searchedUsers = users
            .where((u) => _isVendor ? u.role == UserRole.buyer : u.role == UserRole.vendor)
            .toList();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Search error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _loadItems() async {
    setState(() => _isLoadingItems = true);
    try {
      if (_isVendor) {
        // Vendor: use own catalog
        final items = await ref.read(myItemsProvider.future);
        setState(() {
          _availableItems = items;
          _isLoadingItems = false;
        });
      } else {
        // Buyer: use selected vendor's catalog
        if (_selectedCounterparty != null) {
          final catalogRepo = CatalogRepository(supabase);
          final items = await catalogRepo.getVendorItems(_selectedCounterparty!.id);
          setState(() {
            _availableItems = items;
            _isLoadingItems = false;
          });
        }
      }
    } catch (e) {
      setState(() => _isLoadingItems = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load items: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  double _calculateSubtotal() {
    return _selectedItems.values.fold(0.0, (sum, item) => sum + item.total);
  }

  double _calculateDiscount() {
    final discount = double.tryParse(_discountController.text) ?? 0;
    return _calculateSubtotal() * (discount / 100);
  }

  double _calculateGST() {
    if (!_gstApplicable) return 0;
    double totalGST = 0;
    for (final poItem in _selectedItems.values) {
      final item = poItem.item;
      totalGST += (poItem.total * (item.gstPercentage / 100));
    }
    return totalGST;
  }

  double _calculateTotal() {
    final subtotal = _calculateSubtotal();
    final discount = _calculateDiscount();
    final otherCharges = double.tryParse(_otherChargesController.text) ?? 0;
    final gst = _calculateGST();
    return subtotal - discount + otherCharges + gst;
  }

  Future<void> _submitPO() async {
    if (!_formKey.currentState!.validate()) return;

    final currentUser = ref.read(authStateProvider).user;
    if (currentUser == null) return;

    // Prepare PO items
    final poItems = _selectedItems.entries.map((entry) {
      return {
        'item_id': entry.key,
        'quantity': entry.value.quantity,
        'unit_price': entry.value.unitPrice,
        'total_price': entry.value.total,
      };
    }).toList();

    final subtotal = _calculateSubtotal();
    final discount = _calculateDiscount();
    final gst = _calculateGST();
    final otherCharges = double.tryParse(_otherChargesController.text) ?? 0;
    final total = _calculateTotal();

    final result = await ref.read(ordersStateProvider.notifier).createStandalonePO(
          vendorId: _isVendor ? currentUser.id : _selectedCounterparty!.id,
          buyerId: _isVendor ? _selectedCounterparty!.id : currentUser.id,
          items: poItems,
          subtotal: subtotal,
          discountAmount: discount,
          otherCharges: otherCharges,
          gstApplicable: _gstApplicable,
          gstAmount: gst,
          totalAmount: total,
          paymentTerms: _paymentTermsController.text.trim(),
          deliveryTerms: _deliveryTermsController.text.trim(),
          shippingAddress: _shippingAddressController.text.trim().isEmpty
              ? null
              : _shippingAddressController.text.trim(),
        );

    if (!mounted) return;

    if (result != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Purchase order created successfully'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context, true);
    } else {
      final error = ref.read(ordersStateProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error ?? 'Failed to create PO'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ordersState = ref.watch(ordersStateProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create Purchase Order'),
      ),
      body: Stepper(
        currentStep: _currentStep,
        onStepContinue: () {
          if (_currentStep == 0) {
            if (_selectedCounterparty == null) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(_isVendor ? 'Please select a buyer' : 'Please select a vendor'),
                  backgroundColor: Colors.red,
                ),
              );
              return;
            }
            _loadItems();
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
            // Validate all items have prices
            bool hasInvalidPrice = false;
            for (final item in _selectedItems.values) {
              if (item.unitPrice <= 0) {
                hasInvalidPrice = true;
                break;
              }
            }
            if (hasInvalidPrice) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Please set prices for all items'),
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

          // Step 3: Set Prices & Terms
          Step(
            title: const Text('Pricing & Terms'),
            isActive: _currentStep >= 2,
            state: _currentStep > 2 ? StepState.complete : StepState.indexed,
            content: _buildPricingAndTerms(),
          ),

          // Step 4: Review & Submit
          Step(
            title: const Text('Review'),
            isActive: _currentStep >= 3,
            state: StepState.indexed,
            content: _buildReview(ordersState),
          ),
        ],
      ),
    );
  }

  Widget _buildCounterpartySelection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _searchController,
          decoration: InputDecoration(
            labelText: _isVendor ? 'Search Buyer' : 'Search Vendor',
            hintText: 'Enter business name or phone',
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
                child: Text(_selectedCounterparty!.displayName[0].toUpperCase()),
              ),
              title: Text(
                _selectedCounterparty!.displayName,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(_selectedCounterparty!.phone),
              trailing: const Icon(Icons.check_circle, color: Colors.green),
            ),
          )
        else if (_searchedUsers.isNotEmpty)
          ...List.generate(_searchedUsers.length, (index) {
            final user = _searchedUsers[index];
            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  child: Text(user.displayName[0].toUpperCase()),
                ),
                title: Text(user.displayName),
                subtitle: Text(user.phone),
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
              _isVendor
                  ? 'Search for buyers from your contacts'
                  : 'Search for vendors from your contacts',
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
        const Text(
          'Select items:',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...List.generate(_availableItems.length, (index) {
          final item = _availableItems[index];
          final isSelected = _selectedItems.containsKey(item.id);

          return Card(
            child: CheckboxListTile(
              title: Text(item.name),
              subtitle: Text('Unit: ${item.unit} | GST: ${item.gstPercentage}%'),
              value: isSelected,
              onChanged: (value) {
                setState(() {
                  if (value == true) {
                    _selectedItems[item.id] = _POItem(
                      item: item,
                      quantity: 1.0,
                      unitPrice: 0.0,
                    );
                  } else {
                    _selectedItems.remove(item.id);
                  }
                });
              },
            ),
          );
        }),
      ],
    );
  }

  Widget _buildPricingAndTerms() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Set prices and quantities:',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),

          // Item pricing
          ...List.generate(_selectedItems.length, (index) {
            final itemId = _selectedItems.keys.elementAt(index);
            final poItem = _selectedItems[itemId]!;
            final item = poItem.item;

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
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            initialValue: poItem.quantity.toString(),
                            decoration: InputDecoration(
                              labelText: 'Quantity',
                              suffixText: item.unit,
                              contentPadding: const EdgeInsets.all(12),
                              border: const OutlineInputBorder(),
                            ),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            onChanged: (value) {
                              final qty = double.tryParse(value);
                              if (qty != null && qty > 0) {
                                setState(() {
                                  _selectedItems[itemId] = poItem.copyWith(quantity: qty);
                                });
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            initialValue: poItem.unitPrice.toString(),
                            decoration: const InputDecoration(
                              labelText: 'Unit Price',
                              prefixText: '₹',
                              contentPadding: EdgeInsets.all(12),
                              border: OutlineInputBorder(),
                            ),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            validator: (value) {
                              final price = double.tryParse(value ?? '');
                              if (price == null || price <= 0) {
                                return 'Required';
                              }
                              return null;
                            },
                            onChanged: (value) {
                              final price = double.tryParse(value);
                              if (price != null) {
                                setState(() {
                                  _selectedItems[itemId] = poItem.copyWith(unitPrice: price);
                                });
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        'Total: ₹${poItem.total.toStringAsFixed(2)}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),

          const SizedBox(height: 16),

          // Discount
          TextFormField(
            controller: _discountController,
            decoration: const InputDecoration(
              labelText: 'Discount %',
              suffixText: '%',
              border: OutlineInputBorder(),
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),

          const SizedBox(height: 16),

          // Other Charges
          TextFormField(
            controller: _otherChargesController,
            decoration: const InputDecoration(
              labelText: 'Other Charges',
              prefixText: '₹',
              hintText: 'Shipping, handling, etc.',
              border: OutlineInputBorder(),
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),

          const SizedBox(height: 16),

          // GST Toggle
          SwitchListTile(
            title: const Text('GST Applicable'),
            value: _gstApplicable,
            onChanged: (value) => setState(() => _gstApplicable = value),
          ),

          // Payment Terms
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            value: _paymentTermsDropdown,
            decoration: const InputDecoration(
              labelText: 'Payment Terms',
              border: OutlineInputBorder(),
            ),
            items: ['Advance', 'Net 15', 'Net 30', 'Net 60', 'Custom']
                .map((term) => DropdownMenuItem(value: term, child: Text(term)))
                .toList(),
            onChanged: (value) {
              setState(() {
                _paymentTermsDropdown = value!;
                if (value != 'Custom') {
                  _paymentTermsController.text = value;
                }
              });
            },
          ),

          if (_paymentTermsDropdown == 'Custom') ...[
            const SizedBox(height: 12),
            TextFormField(
              controller: _paymentTermsController,
              decoration: const InputDecoration(
                labelText: 'Custom Payment Terms',
                border: OutlineInputBorder(),
              ),
            ),
          ],

          const SizedBox(height: 16),

          // Delivery Terms
          TextFormField(
            controller: _deliveryTermsController,
            decoration: const InputDecoration(
              labelText: 'Delivery Terms',
              border: OutlineInputBorder(),
            ),
            maxLines: 2,
          ),

          const SizedBox(height: 16),

          // Shipping Address
          TextFormField(
            controller: _shippingAddressController,
            decoration: const InputDecoration(
              labelText: 'Shipping Address (Optional)',
              hintText: 'Enter delivery address...',
              border: OutlineInputBorder(),
            ),
            maxLines: 3,
            textCapitalization: TextCapitalization.words,
          ),

          // Summary
          const SizedBox(height: 16),
          Card(
            color: Colors.grey[100],
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                children: [
                _buildPricingRow('Subtotal', _calculateSubtotal()),
                if (_calculateDiscount() > 0)
                  _buildPricingRow('Discount', -_calculateDiscount(), color: Colors.green),
                if ((double.tryParse(_otherChargesController.text) ?? 0) > 0)
                  _buildPricingRow(
                    'Other Charges',
                    double.tryParse(_otherChargesController.text) ?? 0,
                  ),
                  if (_gstApplicable)
                    _buildPricingRow('GST', _calculateGST(), color: Colors.orange),
                  const Divider(),
                  _buildPricingRow('Total', _calculateTotal(), isBold: true, fontSize: 18),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReview(OrdersState ordersState) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Review your purchase order:',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 16),

        // Counterparty Info
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isVendor ? 'Buyer' : 'Vendor',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey),
                ),
                const SizedBox(height: 8),
                Text(
                  _selectedCounterparty?.displayName ?? '',
                  style: const TextStyle(fontSize: 16),
                ),
                Text(_selectedCounterparty?.phone ?? ''),
                if (_selectedCounterparty?.address != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    _selectedCounterparty!.address!,
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                ],
              ],
            ),
          ),
        ),

        // Items & Pricing
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Items',
                  style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey),
                ),
                const SizedBox(height: 8),
                ...List.generate(_selectedItems.length, (index) {
                  final poItem = _selectedItems.values.elementAt(index);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(poItem.item.name),
                              Text(
                                '${poItem.quantity.toStringAsFixed(2)} ${poItem.item.unit} × ₹${poItem.unitPrice.toStringAsFixed(2)}',
                                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '₹${poItem.total.toStringAsFixed(2)}',
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  );
                }),
                const Divider(),
                _buildPricingRow('Subtotal', _calculateSubtotal()),
                if (_calculateDiscount() > 0)
                  _buildPricingRow('Discount', -_calculateDiscount(), color: Colors.green),
                if ((double.tryParse(_otherChargesController.text) ?? 0) > 0)
                  _buildPricingRow(
                    'Other Charges',
                    double.tryParse(_otherChargesController.text) ?? 0,
                  ),
                if (_gstApplicable)
                  _buildPricingRow('GST', _calculateGST(), color: Colors.orange),
                const Divider(),
                _buildPricingRow('Total', _calculateTotal(), isBold: true),
              ],
            ),
          ),
        ),

        // Terms & Shipping
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Terms & Delivery',
                  style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey),
                ),
                const SizedBox(height: 8),
                _buildInfoRow('Payment', _paymentTermsController.text),
                _buildInfoRow('Delivery', _deliveryTermsController.text),
                if (_shippingAddressController.text.isNotEmpty)
                  _buildInfoRow('Shipping', _shippingAddressController.text),
              ],
            ),
          ),
        ),

        const SizedBox(height: 16),

        // Submit Button
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: ordersState.isLoading ? null : _submitPO,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: ordersState.isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Create Purchase Order'),
          ),
        ),
      ],
    );
  }

  Widget _buildPricingRow(
    String label,
    double amount, {
    Color? color,
    bool isBold = false,
    double fontSize = 14,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              fontSize: fontSize,
            ),
          ),
          Text(
            '₹${amount.toStringAsFixed(2)}',
            style: TextStyle(
              color: color,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
              fontSize: fontSize,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: TextStyle(color: Colors.grey[600]),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

/// Internal class to hold PO item data
class _POItem {
  final ItemModel item;
  final double quantity;
  final double unitPrice;

  _POItem({
    required this.item,
    required this.quantity,
    required this.unitPrice,
  });

  double get total => quantity * unitPrice;

  _POItem copyWith({
    ItemModel? item,
    double? quantity,
    double? unitPrice,
  }) {
    return _POItem(
      item: item ?? this.item,
      quantity: quantity ?? this.quantity,
      unitPrice: unitPrice ?? this.unitPrice,
    );
  }
}
