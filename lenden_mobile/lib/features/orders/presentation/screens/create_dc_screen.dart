import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../shared/models/purchase_order_model.dart';
import '../providers/orders_provider.dart';

/// Create Delivery Challan screen
class CreateDCScreen extends ConsumerStatefulWidget {
  final String poId;

  const CreateDCScreen({super.key, required this.poId});

  @override
  ConsumerState<CreateDCScreen> createState() => _CreateDCScreenState();
}

class _CreateDCScreenState extends ConsumerState<CreateDCScreen> {
  final _formKey = GlobalKey<FormState>();
  final _vehicleController = TextEditingController();
  final _driverNameController = TextEditingController();
  final _driverPhoneController = TextEditingController();
  final _notesController = TextEditingController();

  DateTime? _expectedDeliveryDate;
  final Map<String, double> _itemQuantities = {};
  final Set<String> _selectedItems = {};

  @override
  void dispose() {
    _vehicleController.dispose();
    _driverNameController.dispose();
    _driverPhoneController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (picked != null) {
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.now(),
      );

      if (time != null) {
        setState(() {
          _expectedDeliveryDate = DateTime(
            picked.year,
            picked.month,
            picked.day,
            time.hour,
            time.minute,
          );
        });
      }
    }
  }

  Future<void> _createDC(PurchaseOrderModel po) async {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select at least one item'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (_expectedDeliveryDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select expected delivery date'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // Prepare DC items
    final dcItems = _selectedItems.map((itemId) {
      return {
        'item_id': itemId,
        'quantity': _itemQuantities[itemId] ?? 0,
      };
    }).toList();

    final vehicle = _vehicleController.text.trim();
    final driverName = _driverNameController.text.trim();
    final driverPhone = _driverPhoneController.text.trim();

    // Keep a readable summary too (optional)
    final transportDetails = 'Vehicle: $vehicle\n'
        'Driver: $driverName\n'
        'Phone: $driverPhone\n'
        'Expected: ${DateFormat('dd MMM yyyy, hh:mm a').format(_expectedDeliveryDate!)}';

    final result = await ref.read(ordersStateProvider.notifier).createDC(
          poId: widget.poId,
          vendorId: po.vendorId,
          items: dcItems,
          notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
          transportDetails: transportDetails,
          vehicleNumber: vehicle.isEmpty ? null : vehicle,
          driverName: driverName.isEmpty ? null : driverName,
          driverPhone: driverPhone.isEmpty ? null : driverPhone,
          expectedDeliveryAt: _expectedDeliveryDate,
        );

    if (!mounted) return;

    if (result != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Delivery challan created successfully'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context, true);
    } else {
      final error = ref.read(ordersStateProvider).error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error ?? 'Failed to create delivery challan'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final poAsync = ref.watch(poDetailProvider(widget.poId));
    final ordersState = ref.watch(ordersStateProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create Delivery Challan'),
      ),
      body: poAsync.when(
        data: (po) {
          // Initialize item quantities if not already done
          if (_itemQuantities.isEmpty) {
            for (final item in po.items) {
              final remaining = item.quantity - item.deliveredQuantity;
              if (remaining > 0) {
                _itemQuantities[item.itemId] = remaining;
              }
            }
          }

          return Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // PO Details Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Purchase Order Details',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        const SizedBox(height: 12),
                        _buildInfoRow('PO Number', po.poNumber),
                        _buildInfoRow('Buyer', po.buyer?.displayName ?? 'N/A'),
                        _buildInfoRow(
                          'Total Amount',
                          '₹${po.totalAmount.toStringAsFixed(2)}',
                        ),
                        _buildInfoRow('Status', po.status.value),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Items Selection
                Text(
                  'Select Items to Deliver',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 8),
                ...po.items.where((item) {
                  // Only show items that have remaining quantity
                  return item.quantity > item.deliveredQuantity;
                }).map((item) {
                  final remaining = item.quantity - item.deliveredQuantity;
                  final isSelected = _selectedItems.contains(item.itemId);

                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: CheckboxListTile(
                      title: Text(item.itemName),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ordered: ${item.quantity.toStringAsFixed(2)} | '
                            'Delivered: ${item.deliveredQuantity.toStringAsFixed(2)} | '
                            'Remaining: ${remaining.toStringAsFixed(2)}',
                            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                          ),
                          if (isSelected) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                const Text('Quantity: '),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextFormField(
                                    initialValue: _itemQuantities[item.itemId]?.toString(),
                                    keyboardType: const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: 'Enter quantity',
                                      contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    validator: (value) {
                                      if (value == null || value.isEmpty) {
                                        return 'Required';
                                      }
                                      final qty = double.tryParse(value);
                                      if (qty == null || qty <= 0) {
                                        return 'Invalid';
                                      }
                                      if (qty > remaining) {
                                        return 'Max: ${remaining.toStringAsFixed(2)}';
                                      }
                                      return null;
                                    },
                                    onChanged: (value) {
                                      final qty = double.tryParse(value);
                                      if (qty != null) {
                                        setState(() {
                                          _itemQuantities[item.itemId] = qty;
                                        });
                                      }
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(item.unit),
                              ],
                            ),
                          ],
                        ],
                      ),
                      value: isSelected,
                      onChanged: (value) {
                        setState(() {
                          if (value == true) {
                            _selectedItems.add(item.itemId);
                          } else {
                            _selectedItems.remove(item.itemId);
                          }
                        });
                      },
                    ),
                  );
                }).toList(),

                if (po.items.every((item) => item.quantity <= item.deliveredQuantity))
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'All items have been delivered for this PO',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.orange),
                      ),
                    ),
                  ),

                const SizedBox(height: 24),

                // Transport Details
                Text(
                  'Transport Details',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 8),

                TextFormField(
                  controller: _vehicleController,
                  decoration: const InputDecoration(
                    labelText: 'Vehicle Number *',
                    hintText: 'e.g., DL 01 AB 1234',
                  ),
                  textCapitalization: TextCapitalization.characters,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Vehicle number is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _driverNameController,
                  decoration: const InputDecoration(
                    labelText: 'Driver Name *',
                    hintText: 'Enter driver name',
                  ),
                  textCapitalization: TextCapitalization.words,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Driver name is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _driverPhoneController,
                  decoration: const InputDecoration(
                    labelText: 'Driver Phone *',
                    hintText: '10-digit phone number',
                  ),
                  keyboardType: TextInputType.phone,
                  maxLength: 10,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Driver phone is required';
                    }
                    if (value.length != 10) {
                      return 'Enter valid 10-digit phone';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // Expected Delivery Date
                InkWell(
                  onTap: _selectDate,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Expected Delivery Date *',
                      suffixIcon: Icon(Icons.calendar_today),
                    ),
                    child: Text(
                      _expectedDeliveryDate == null
                          ? 'Tap to select'
                          : DateFormat('dd MMM yyyy, hh:mm a')
                              .format(_expectedDeliveryDate!),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _notesController,
                  decoration: const InputDecoration(
                    labelText: 'Notes (Optional)',
                    hintText: 'Add any special instructions...',
                  ),
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 24),

                // Create Button
                ElevatedButton(
                  onPressed: ordersState.isLoading ? null : () => _createDC(po),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: ordersState.isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Create Delivery Challan'),
                ),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              Text('Error: $error'),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => ref.refresh(poDetailProvider(widget.poId)),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(color: Colors.grey[600]),
          ),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}
