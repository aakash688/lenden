import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/models/purchase_order_model.dart';
import '../../../../shared/models/delivery_challan_model.dart';
import '../../data/invoice_repository.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../orders/data/orders_repository.dart';

/// Screen for creating an invoice from a purchase order
class CreateInvoiceScreen extends ConsumerStatefulWidget {
  final String? poId;

  const CreateInvoiceScreen({
    super.key,
    this.poId,
  });

  @override
  ConsumerState<CreateInvoiceScreen> createState() => _CreateInvoiceScreenState();
}

class _CreateInvoiceScreenState extends ConsumerState<CreateInvoiceScreen> {
  final _formKey = GlobalKey<FormState>();
  final _notesController = TextEditingController();
  
  PurchaseOrderModel? _selectedPO;
  List<PurchaseOrderModel> _availablePOs = [];
  List<DeliveryChallanModel> _relatedDCs = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
      final ordersRepo = OrdersRepository(supabase);

      if (widget.poId != null) {
        // Load specific PO
        final po = await ordersRepo.getPOById(widget.poId!);
        setState(() {
          _selectedPO = po;
          _availablePOs = [po];
        });
        await _loadDCs(po.id);
      } else {
        // Load all completed/dispatched POs
        final allPOs = await ordersRepo.getPOs(supabase.auth.currentUser!.id);
        final completedPOs = allPOs.where(
          (po) => po.status == POStatus.completed || po.status == POStatus.dispatched
        ).toList();
        setState(() => _availablePOs = completedPOs);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading data: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadDCs(String poId) async {
    try {
      final ordersRepo = OrdersRepository(supabase);
      final dcs = await ordersRepo.getDCs(supabase.auth.currentUser!.id);
      setState(() {
        _relatedDCs = dcs.where((dc) => dc.poId == poId).toList();
      });
    } catch (e) {
      print('Error loading DCs: $e');
    }
  }

  Future<void> _createInvoice() async {
    if (!_formKey.currentState!.validate() || _selectedPO == null) {
      return;
    }

    setState(() => _isLoading = true);

    try {
      final invoiceRepo = InvoiceRepository(supabase);
      
      await invoiceRepo.createInvoice(
        poId: _selectedPO!.id,
        vendorId: _selectedPO!.vendorId,
        buyerId: _selectedPO!.buyerId ?? supabase.auth.currentUser!.id,
        notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Invoice created successfully'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error creating invoice: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create Invoice'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // PO Selection
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Select Purchase Order',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (_availablePOs.isEmpty)
                              const Text('No purchase orders available for invoicing')
                            else
                              DropdownButtonFormField<PurchaseOrderModel>(
                                value: _selectedPO,
                                decoration: const InputDecoration(
                                  labelText: 'Purchase Order',
                                  border: OutlineInputBorder(),
                                ),
                                items: _availablePOs.map((po) {
                                  return DropdownMenuItem(
                                    value: po,
                                    child: Text(
                                      '${po.poNumber} - ₹${po.totalAmount.toStringAsFixed(2)}',
                                    ),
                                  );
                                }).toList(),
                                onChanged: widget.poId == null
                                    ? (po) {
                                        setState(() {
                                          _selectedPO = po;
                                          _relatedDCs = [];
                                        });
                                        if (po != null) {
                                          _loadDCs(po.id);
                                        }
                                      }
                                    : null,
                                validator: (value) =>
                                    value == null ? 'Please select a PO' : null,
                              ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // PO Details
                    if (_selectedPO != null) ...[
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Order Details',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const Divider(),
                              _buildDetailRow('PO Number', _selectedPO!.poNumber),
                              _buildDetailRow('Status', _selectedPO!.status.value.toUpperCase()),
                              _buildDetailRow(
                                'Subtotal',
                                '₹${_selectedPO!.subtotal.toStringAsFixed(2)}',
                              ),
                              _buildDetailRow(
                                'GST',
                                '₹${_selectedPO!.gstAmount.toStringAsFixed(2)}',
                              ),
                              _buildDetailRow(
                                'Total Amount',
                                '₹${_selectedPO!.totalAmount.toStringAsFixed(2)}',
                                isBold: true,
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Related DCs
                      if (_relatedDCs.isNotEmpty) ...[
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Related Delivery Challans',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const Divider(),
                                ..._relatedDCs.map((dc) => ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(dc.dcNumber),
                                      subtitle: Text('Status: ${dc.status}'),
                                      trailing: Text(
                                        '${dc.items.length} items',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    )),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Notes
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Additional Information',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _notesController,
                                decoration: const InputDecoration(
                                  labelText: 'Notes (Optional)',
                                  hintText: 'Add any additional notes...',
                                  border: OutlineInputBorder(),
                                ),
                                maxLines: 3,
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Submit Button
                      ElevatedButton.icon(
                        onPressed: _isLoading ? null : _createInvoice,
                        icon: _isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.receipt_long),
                        label: const Text('Generate Invoice'),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.all(16),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildDetailRow(String label, String value, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.grey[600],
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
              fontSize: isBold ? 16 : 14,
            ),
          ),
        ],
      ),
    );
  }
}
