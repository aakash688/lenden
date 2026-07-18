import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/models/rfq_model.dart';
import '../../../../shared/models/item_model.dart';
import '../../../../shared/models/user_model.dart';
import '../providers/orders_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

/// Create quote from RFQ screen
/// Allows vendors to convert RFQs into quotes by adding prices
class CreateQuoteScreen extends ConsumerStatefulWidget {
  final String rfqId;

  const CreateQuoteScreen({super.key, required this.rfqId});

  @override
  ConsumerState<CreateQuoteScreen> createState() => _CreateQuoteScreenState();
}

class _QuoteItem {
  final ItemModel item;
  final double quantity;
  double unitPrice;

  _QuoteItem({
    required this.item,
    required this.quantity,
    this.unitPrice = 0.0,
  });

  double get total => quantity * unitPrice;

  _QuoteItem copyWith({
    double? unitPrice,
  }) {
    return _QuoteItem(
      item: item,
      quantity: quantity,
      unitPrice: unitPrice ?? this.unitPrice,
    );
  }
}

class _CreateQuoteScreenState extends ConsumerState<CreateQuoteScreen> {
  final _formKey = GlobalKey<FormState>();
  final _termsController = TextEditingController();
  final _validityController = TextEditingController(text: '30');
  final Map<String, TextEditingController> _priceControllers = {};
  
  RfqModel? _rfq;
  final Map<String, _QuoteItem> _quoteItems = {}; // itemId -> QuoteItem
  bool _isLoading = false;
  bool _isSubmitting = false;
  bool _taxApplicable = true; // Default to true, use item's GST percentage

  @override
  void initState() {
    super.initState();
    _loadRFQ();
  }

  @override
  void dispose() {
    _termsController.dispose();
    _validityController.dispose();
    for (final controller in _priceControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadRFQ() async {
    setState(() => _isLoading = true);
    
    try {
      // Use the repository directly to get RFQ
      final repo = ref.read(ordersRepositoryProvider);
      final rfq = await repo.getRFQById(widget.rfqId);

      if (mounted) {
        setState(() {
          _rfq = rfq;
          
          // Pre-populate quote items from RFQ items
          for (final rfqItem in rfq.items) {
            if (rfqItem.item != null) {
              final itemId = rfqItem.itemId;
              _quoteItems[itemId] = _QuoteItem(
                item: rfqItem.item!,
                quantity: rfqItem.quantity,
                unitPrice: 0.0, // Vendor will set this
              );
              
              // Create controller for price only
              _priceControllers[itemId] = TextEditingController();
            }
          }
          
          _isLoading = false;
        });
      }
    } catch (e) {
      print('❌ Error loading RFQ: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading RFQ: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  double _calculateSubtotal() {
    return _quoteItems.values.fold(0.0, (sum, item) => sum + item.total);
  }

  double _calculateTaxAmount() {
    if (!_taxApplicable) return 0.0;
    
    double totalTax = 0;
    for (final quoteItem in _quoteItems.values) {
      // Use item's GST percentage
      final taxRate = quoteItem.item.gstPercentage;
      totalTax += (quoteItem.total * (taxRate / 100));
    }
    return totalTax;
  }

  double _calculateTotal() {
    return _calculateSubtotal() + _calculateTaxAmount();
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

    // Sync prices from controllers
    for (final entry in _priceControllers.entries) {
      final itemId = entry.key;
      final controller = entry.value;
      final price = double.tryParse(controller.text.trim());
      
      if (price == null || price <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Please enter a valid price for ${_quoteItems[itemId]?.item.name ?? "item"}'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      
      setState(() {
        _quoteItems[itemId] = _quoteItems[itemId]!.copyWith(unitPrice: price);
      });
    }

    // Validate all items have prices
    for (final entry in _quoteItems.entries) {
      if (entry.value.unitPrice <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Please set price for ${entry.value.item.name}'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
    }

    setState(() => _isSubmitting = true);

    try {
      // Prepare quote items with tax rates
      final quoteItems = _quoteItems.entries.map((entry) {
        final quoteItem = entry.value;
        final taxRate = _taxApplicable ? quoteItem.item.gstPercentage : 0.0;
        final itemTotal = quoteItem.total;
        final itemTotalWithTax = itemTotal * (1 + taxRate / 100);
        
        return {
          'itemId': entry.key,
          'item_id': entry.key,
          'quantity': quoteItem.quantity,
          'unitPrice': quoteItem.unitPrice,
          'unit_price': quoteItem.unitPrice,
          'taxRate': taxRate,
          'tax_rate': taxRate,
          'total': itemTotalWithTax,
        };
      }).toList();

      final subtotal = _calculateSubtotal();
      final taxAmount = _calculateTaxAmount();
      final totalAmount = _calculateTotal();
      final validityDays = int.tryParse(_validityController.text.trim()) ?? 30;

      final result = await ref.read(ordersStateProvider.notifier).createQuote(
        rfqId: widget.rfqId,
        vendorId: currentUser.id,
        items: quoteItems,
        subtotal: subtotal,
        taxAmount: taxAmount,
        totalAmount: totalAmount,
        terms: _termsController.text.trim().isEmpty ? null : _termsController.text.trim(),
        validityDays: validityDays,
      );

      if (!mounted) return;

      if (result != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Quote created successfully'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true); // Return true to indicate success
      } else {
        final error = ref.read(ordersStateProvider).error;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error ?? 'Failed to create quote'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      print('❌ Error creating quote: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Create Quote')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_rfq == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Create Quote')),
        body: const Center(child: Text('RFQ not found')),
      );
    }

    final subtotal = _calculateSubtotal();
    final taxAmount = _calculateTaxAmount();
    final totalAmount = _calculateTotal();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create Quote'),
        elevation: 0,
      ),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            // Compact RFQ Info Header
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              color: Colors.blue[50],
              child: Row(
                children: [
                  const Icon(Icons.request_quote, color: Colors.blue, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'RFQ #${_rfq!.rfqNumber}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Buyer: ${_rfq!.buyer?.businessName ?? _rfq!.buyer?.ownerName ?? "Unknown"}',
                          style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${_rfq!.items.length} items',
                    style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                  ),
                ],
              ),
            ),

            // Compact Table Layout
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Table Header
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.grey[200],
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Text(
                              'Item',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              'Quantity',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              'Unit Price',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                              textAlign: TextAlign.right,
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              'Total',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                              textAlign: TextAlign.right,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),

                    // Table Rows
                    ...List.generate(_quoteItems.length, (index) {
                      final itemId = _quoteItems.keys.elementAt(index);
                      final quoteItem = _quoteItems[itemId]!;
                      final item = quoteItem.item;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: Colors.grey[300]!),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          children: [
                            // Item Name
                            Expanded(
                              flex: 3,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w500,
                                      fontSize: 13,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (item.unit.isNotEmpty)
                                    Text(
                                      'Unit: ${item.unit}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey[600],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            // Quantity (read-only)
                            Expanded(
                              flex: 2,
                              child: Text(
                                '${quoteItem.quantity.toStringAsFixed(2)}',
                                style: const TextStyle(fontSize: 13),
                                textAlign: TextAlign.center,
                              ),
                            ),
                            // Unit Price Input
                            Expanded(
                              flex: 2,
                              child: TextFormField(
                                controller: _priceControllers[itemId],
                                decoration: InputDecoration(
                                  hintText: '₹0.00',
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 8,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(4),
                                    borderSide: BorderSide(color: Colors.grey[300]!),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(4),
                                    borderSide: BorderSide(color: Colors.grey[300]!),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(4),
                                    borderSide: const BorderSide(color: Colors.blue),
                                  ),
                                ),
                                style: const TextStyle(fontSize: 13),
                                textAlign: TextAlign.right,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                validator: (value) {
                                  if (value == null || value.trim().isEmpty) {
                                    return '';
                                  }
                                  final price = double.tryParse(value.trim());
                                  if (price == null || price <= 0) {
                                    return '';
                                  }
                                  return null;
                                },
                                onChanged: (value) {
                                  final price = double.tryParse(value.trim());
                                  if (price != null && price > 0) {
                                    setState(() {
                                      _quoteItems[itemId] = quoteItem.copyWith(unitPrice: price);
                                    });
                                  }
                                },
                              ),
                            ),
                            // Total (calculated)
                            Expanded(
                              flex: 2,
                              child: Text(
                                quoteItem.unitPrice > 0
                                    ? '₹${quoteItem.total.toStringAsFixed(2)}'
                                    : '₹0.00',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: quoteItem.unitPrice > 0 ? Colors.green[700] : Colors.grey,
                                ),
                                textAlign: TextAlign.right,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),

                    const SizedBox(height: 16),

                    // Tax Toggle
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey[50],
                        border: Border.all(color: Colors.grey[300]!),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.receipt, size: 20, color: Colors.grey),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Tax Applicable',
                              style: TextStyle(
                                fontWeight: FontWeight.w500,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          Switch(
                            value: _taxApplicable,
                            onChanged: (value) {
                              setState(() {
                                _taxApplicable = value;
                              });
                            },
                          ),
                        ],
                      ),
                    ),

                    if (_taxApplicable) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.blue[50],
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline, size: 16, color: Colors.blue[700]),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Tax will be calculated using each item\'s GST percentage (${_quoteItems.values.map((q) => q.item.gstPercentage.toStringAsFixed(1)).join('%, ')}%)',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.blue[900],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),

                    // Quote Details (Compact)
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _validityController,
                            decoration: InputDecoration(
                              labelText: 'Validity (Days)',
                              isDense: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            keyboardType: TextInputType.number,
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Required';
                              }
                              final days = int.tryParse(value.trim());
                              if (days == null || days <= 0) {
                                return 'Invalid';
                              }
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            controller: _termsController,
                            decoration: InputDecoration(
                              labelText: 'Terms (Optional)',
                              isDense: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            maxLines: 1,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // Summary (Compact)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.green[50],
                        border: Border.all(color: Colors.green[200]!),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Column(
                        children: [
                          _SummaryRow('Subtotal', '₹${subtotal.toStringAsFixed(2)}'),
                          if (_taxApplicable && taxAmount > 0)
                            _SummaryRow('Tax', '₹${taxAmount.toStringAsFixed(2)}'),
                          const Divider(height: 16),
                          _SummaryRow(
                            'Total Amount',
                            '₹${totalAmount.toStringAsFixed(2)}',
                            isTotal: true,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Submit Button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _isSubmitting ? null : _submitQuote,
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          backgroundColor: Colors.green,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                ),
                              )
                            : const Text(
                                'Create Quote',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ),

                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isTotal;

  const _SummaryRow(this.label, this.value, {this.isTotal = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: isTotal ? 15 : 13,
              fontWeight: isTotal ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: isTotal ? 17 : 13,
              fontWeight: FontWeight.bold,
              color: isTotal ? Colors.green[700] : null,
            ),
          ),
        ],
      ),
    );
  }
}
