import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/models/user_model.dart';
import '../../../../shared/models/item_model.dart';
import '../../../contacts/data/contact_repository.dart';
import '../../../catalog/presentation/providers/catalog_provider.dart';
import '../providers/orders_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/config/supabase_config.dart';

/// Create standalone quote screen (without RFQ)
/// Use case: Vendor receives phone call and creates quote directly
class CreateStandaloneQuoteScreen extends ConsumerStatefulWidget {
  const CreateStandaloneQuoteScreen({super.key});

  @override
  ConsumerState<CreateStandaloneQuoteScreen> createState() =>
      _CreateStandaloneQuoteScreenState();
}

class _CreateStandaloneQuoteScreenState
    extends ConsumerState<CreateStandaloneQuoteScreen> {
  final _formKey = GlobalKey<FormState>();
  final _searchController = TextEditingController();
  final _buyerPhoneController = TextEditingController();
  final _buyerNameController = TextEditingController();
  final _discountController = TextEditingController(text: '0');
  final _otherChargesController = TextEditingController(text: '0');
  final _validityController = TextEditingController(text: '7');
  final _paymentTermsController = TextEditingController(text: 'Net 30');
  final _deliveryTermsController = TextEditingController(text: 'Standard delivery');

  int _currentStep = 0;
  UserModel? _selectedBuyer;
  bool _isNewBuyer = false;
  bool _gstApplicable = true;
  final Map<String, _QuoteItem> _selectedItems = {}; // itemId -> QuoteItem
  List<UserModel> _searchedBuyers = [];

  @override
  void dispose() {
    _searchController.dispose();
    _buyerPhoneController.dispose();
    _buyerNameController.dispose();
    _discountController.dispose();
    _otherChargesController.dispose();
    _validityController.dispose();
    _paymentTermsController.dispose();
    _deliveryTermsController.dispose();
    super.dispose();
  }

  Future<void> _searchBuyers(String query) async {
    if (query.isEmpty) {
      setState(() => _searchedBuyers = []);
      return;
    }

    try {
      final contactRepo = ContactRepository(supabase);
      final users = await contactRepo.searchUsers(query);
      setState(() {
        _searchedBuyers = users.where((u) => u.role == UserRole.buyer).toList();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Search error: $e'), backgroundColor: Colors.red),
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
    // Calculate GST based on each item's GST percentage
    double totalGST = 0;
    for (final quoteItem in _selectedItems.values) {
      final item = quoteItem.item;
      totalGST += (quoteItem.total * (item.gstPercentage / 100));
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

  Future<void> _submitQuote() async {
    if (!_formKey.currentState!.validate()) return;

    final currentUser = ref.read(authStateProvider).user;
    if (currentUser == null || currentUser.role != UserRole.vendor) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Only vendors can create quotes'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // Prepare quote items
    final quoteItems = _selectedItems.entries.map((entry) {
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

    final result = await ref.read(ordersStateProvider.notifier).createStandaloneQuote(
          vendorId: currentUser.id,
          buyerId: _isNewBuyer ? null : _selectedBuyer?.id,
          buyerPhone: _isNewBuyer ? _buyerPhoneController.text.trim() : null,
          buyerTempName: _isNewBuyer ? _buyerNameController.text.trim() : null,
          items: quoteItems,
          subtotal: subtotal,
          discountPercentage: double.tryParse(_discountController.text) ?? 0,
          discountAmount: discount,
          otherCharges: otherCharges,
          gstApplicable: _gstApplicable,
          gstAmount: gst,
          totalAmount: total,
          validityDays: int.tryParse(_validityController.text) ?? 7,
          paymentTerms: _paymentTermsController.text.trim(),
          deliveryTerms: _deliveryTermsController.text.trim(),
        );

    if (!mounted) return;

    if (result != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Quote created successfully'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context, true);
    } else {
      final error = ref.read(ordersStateProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error ?? 'Failed to create quote'),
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
        title: const Text('Create Quote'),
      ),
      body: Stepper(
        currentStep: _currentStep,
        onStepContinue: () {
          if (_currentStep == 0) {
            if (_selectedBuyer == null && !_isNewBuyer) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Please select a buyer or enter new buyer details'),
                  backgroundColor: Colors.red,
                ),
              );
              return;
            }
            if (_isNewBuyer) {
              if (_buyerPhoneController.text.length != 10) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Please enter valid 10-digit phone'),
                    backgroundColor: Colors.red,
                  ),
                );
                return;
              }
              if (_buyerNameController.text.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Please enter buyer name'),
                    backgroundColor: Colors.red,
                  ),
                );
                return;
              }
            }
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
          // Step 1: Buyer Information
          Step(
            title: const Text('Buyer Info'),
            isActive: _currentStep >= 0,
            state: _currentStep > 0 ? StepState.complete : StepState.indexed,
            content: _buildBuyerSelection(),
          ),

          // Step 2: Select Items
          Step(
            title: const Text('Select Items'),
            isActive: _currentStep >= 1,
            state: _currentStep > 1 ? StepState.complete : StepState.indexed,
            content: _buildItemSelection(),
          ),

          // Step 3: Set Prices
          Step(
            title: const Text('Pricing'),
            isActive: _currentStep >= 2,
            state: _currentStep > 2 ? StepState.complete : StepState.indexed,
            content: _buildPricing(),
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

  Widget _buildBuyerSelection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    label: Text('Existing Buyer'),
                    icon: Icon(Icons.person),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text('New Buyer'),
                    icon: Icon(Icons.person_add),
                  ),
                ],
                selected: {_isNewBuyer},
                onSelectionChanged: (Set<bool> newSelection) {
                  setState(() {
                    _isNewBuyer = newSelection.first;
                    _selectedBuyer = null;
                    _searchController.clear();
                    _searchedBuyers = [];
                  });
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        if (!_isNewBuyer) ...[
          // Search existing buyers
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              labelText: 'Search Buyer',
              hintText: 'Enter business name or phone',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        setState(() {
                          _searchController.clear();
                          _searchedBuyers = [];
                        });
                      },
                    )
                  : null,
            ),
            onChanged: _searchBuyers,
          ),
          const SizedBox(height: 16),

          if (_selectedBuyer != null)
            Card(
              color: Colors.green[50],
              child: ListTile(
                leading: CircleAvatar(
                  child: Text(_selectedBuyer!.displayName[0].toUpperCase()),
                ),
                title: Text(
                  _selectedBuyer!.displayName,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(_selectedBuyer!.phone),
                trailing: const Icon(Icons.check_circle, color: Colors.green),
              ),
            )
          else if (_searchedBuyers.isNotEmpty)
            ...List.generate(_searchedBuyers.length, (index) {
              final buyer = _searchedBuyers[index];
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text(buyer.displayName[0].toUpperCase()),
                  ),
                  title: Text(buyer.displayName),
                  subtitle: Text(buyer.phone),
                  onTap: () {
                    setState(() {
                      _selectedBuyer = buyer;
                      _searchController.clear();
                      _searchedBuyers = [];
                    });
                  },
                ),
              );
            })
          else
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: Text(
                'Search for buyers from your contacts',
                style: TextStyle(color: Colors.grey),
              ),
            ),
        ] else ...[
          // New buyer form
          TextFormField(
            controller: _buyerPhoneController,
            decoration: const InputDecoration(
              labelText: 'Buyer Phone *',
              hintText: '10-digit phone number',
              prefixIcon: Icon(Icons.phone),
            ),
            keyboardType: TextInputType.phone,
            maxLength: 10,
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Phone is required';
              }
              if (value.length != 10) {
                return 'Enter valid 10-digit phone';
              }
              return null;
            },
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _buyerNameController,
            decoration: const InputDecoration(
              labelText: 'Buyer Name *',
              hintText: 'Enter buyer/business name',
              prefixIcon: Icon(Icons.business),
            ),
            textCapitalization: TextCapitalization.words,
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Name is required';
              }
              return null;
            },
          ),
          const SizedBox(height: 8),
          Card(
            color: Colors.blue[50],
            child: const Padding(
              padding: EdgeInsets.all(12.0),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.white, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Quote will be sent when buyer registers with this phone',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildItemSelection() {
    final myItemsAsync = ref.watch(myItemsProvider);

    return myItemsAsync.when(
      data: (items) {
        if (items.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(16.0),
            child: Text(
              'You have no items in your catalog. Add items first.',
              style: TextStyle(color: Colors.grey),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Select items from your catalog:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            ...List.generate(items.length, (index) {
              final item = items[index];
              final isSelected = _selectedItems.containsKey(item.id);

              return Card(
                child: CheckboxListTile(
                  title: Text(item.name),
                  subtitle: Text('Unit: ${item.unit} | GST: ${item.gstPercentage}%'),
                  value: isSelected,
                  onChanged: (value) {
                    setState(() {
                      if (value == true) {
                        _selectedItems[item.id] = _QuoteItem(
                          item: item,
                          quantity: 1.0,
                          unitPrice: 0.0, // Will be set in next step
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
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('Error: $error')),
    );
  }

  Widget _buildPricing() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Set prices for selected items:',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),

          // Item pricing
          ...List.generate(_selectedItems.length, (index) {
            final itemId = _selectedItems.keys.elementAt(index);
            final quoteItem = _selectedItems[itemId]!;
            final item = quoteItem.item;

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
                            initialValue: quoteItem.quantity.toString(),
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
                                  _selectedItems[itemId] = quoteItem.copyWith(quantity: qty);
                                });
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            initialValue: quoteItem.unitPrice.toString(),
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
                                  _selectedItems[itemId] = quoteItem.copyWith(unitPrice: price);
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
                        'Total: ₹${quoteItem.total.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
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

          // Summary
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
                  _buildPricingRow(
                    'Total',
                    _calculateTotal(),
                    isBold: true,
                    fontSize: 18,
                  ),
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
          'Review your quote:',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 16),

        // Buyer Info
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Buyer',
                  style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey),
                ),
                const SizedBox(height: 8),
                Text(
                  _isNewBuyer
                      ? _buyerNameController.text
                      : _selectedBuyer?.displayName ?? '',
                  style: const TextStyle(fontSize: 16),
                ),
                Text(
                  _isNewBuyer
                      ? _buyerPhoneController.text
                      : _selectedBuyer?.phone ?? '',
                ),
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
                  final quoteItem = _selectedItems.values.elementAt(index);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(quoteItem.item.name),
                              Text(
                                '${quoteItem.quantity.toStringAsFixed(2)} ${quoteItem.item.unit} × ₹${quoteItem.unitPrice.toStringAsFixed(2)}',
                                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '₹${quoteItem.total.toStringAsFixed(2)}',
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

        // Terms
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Terms & Conditions',
                  style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _validityController,
                  decoration: const InputDecoration(
                    labelText: 'Validity (Days)',
                    suffixText: 'days',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _paymentTermsController,
                  decoration: const InputDecoration(
                    labelText: 'Payment Terms',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _deliveryTermsController,
                  decoration: const InputDecoration(
                    labelText: 'Delivery Terms',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 2,
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 16),

        // Submit Button
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: ordersState.isLoading ? null : _submitQuote,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: ordersState.isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Submit Quote'),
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
}

/// Internal class to hold quote item data
class _QuoteItem {
  final ItemModel item;
  final double quantity;
  final double unitPrice;

  _QuoteItem({
    required this.item,
    required this.quantity,
    required this.unitPrice,
  });

  double get total => quantity * unitPrice;

  _QuoteItem copyWith({
    ItemModel? item,
    double? quantity,
    double? unitPrice,
  }) {
    return _QuoteItem(
      item: item ?? this.item,
      quantity: quantity ?? this.quantity,
      unitPrice: unitPrice ?? this.unitPrice,
    );
  }
}
