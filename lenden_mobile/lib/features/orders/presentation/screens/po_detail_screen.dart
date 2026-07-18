import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../shared/models/purchase_order_model.dart';
import '../../../../shared/widgets/loading_widget.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../invoices/presentation/providers/invoice_provider.dart';
import '../providers/orders_provider.dart';
import 'create_dc_screen.dart';

/// Purchase Order detail screen with full management options
class PODetailScreen extends ConsumerStatefulWidget {
  final String poId;

  const PODetailScreen({super.key, required this.poId});

  @override
  ConsumerState<PODetailScreen> createState() => _PODetailScreenState();
}

class _PODetailScreenState extends ConsumerState<PODetailScreen> {
  bool _isLoading = false;

  Future<void> _changeStatus(POStatus newStatus) async {
    setState(() => _isLoading = true);
    try {
      final success = await ref.read(ordersStateProvider.notifier).updatePOStatus(
        widget.poId,
        newStatus,
      );
      
      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Status changed to ${newStatus.value}')),
        );
        // Invalidate to refresh the data
        ref.invalidate(poDetailProvider(widget.poId));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _createDeliveryChallan(PurchaseOrderModel po) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CreateDCScreen(poId: po.id),
      ),
    );
    
    if (result == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Delivery Challan created successfully')),
      );
      ref.invalidate(poDetailProvider(widget.poId));
      ref.invalidate(dcListProvider);
    }
  }

  Future<void> _generateInvoice(PurchaseOrderModel po) async {
    setState(() => _isLoading = true);
    try {
      // Import invoice provider at the top if needed
      final invoice = await ref.read(invoiceStateProvider.notifier).generateInvoiceFromPO(
        poId: po.id,
      );
      
      if (invoice != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Invoice ${invoice.invoiceNumber} generated successfully'),
            backgroundColor: Colors.green,
          ),
        );
        // Navigate to invoice list screen (invoice detail screen will be next)
        Navigator.pop(context);
        // TODO: Navigate to invoice detail when that screen is fully implemented
      } else if (mounted) {
        final error = ref.read(invoiceStateProvider).error ?? 'Failed to generate invoice';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showStatusDialog(PurchaseOrderModel po) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change PO Status'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: POStatus.values.map((status) {
            return ListTile(
              title: Text(status.value.toUpperCase()),
              leading: Radio<POStatus>(
                value: status,
                groupValue: po.status,
                onChanged: (value) {
                  Navigator.pop(context);
                  if (value != null) _changeStatus(value);
                },
              ),
              onTap: () {
                Navigator.pop(context);
                _changeStatus(status);
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final poAsync = ref.watch(poDetailProvider(widget.poId));
    final currentUser = ref.watch(authStateProvider).user;
    final isVendor = currentUser?.role.value == 'vendor';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Purchase Order'),
        actions: [
          if (!_isLoading)
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'status' && poAsync.value != null) {
                  _showStatusDialog(poAsync.value!);
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'status',
                  child: Row(
                    children: [
                      Icon(Icons.edit),
                      SizedBox(width: 8),
                      Text('Change Status'),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
      body: _isLoading
          ? const LoadingWidget()
          : poAsync.when(
              data: (po) => _buildContent(po, isVendor),
              loading: () => const LoadingWidget(),
              error: (error, stack) => Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error_outline, size: 48, color: Colors.red),
                    const SizedBox(height: 16),
                    Text('Error: $error'),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => ref.invalidate(poDetailProvider(widget.poId)),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildContent(PurchaseOrderModel po, bool isVendor) {
    final dateFormat = DateFormat('dd MMM yyyy, hh:mm a');
    
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // PO Header Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'PO Information',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      _buildStatusChip(po.status),
                    ],
                  ),
                  const Divider(),
                  _InfoRow('PO Number', po.poNumber),
                  _InfoRow('Created', dateFormat.format(po.createdAt)),
                  if (po.paymentTerms != null)
                    _InfoRow('Payment Terms', po.paymentTerms!),
                  if (po.deliveryTerms != null)
                    _InfoRow('Delivery Terms', po.deliveryTerms!),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Vendor/Buyer Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isVendor ? 'Buyer Information' : 'Vendor Information',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const Divider(),
                  if (isVendor) ...[
                    if (po.buyer != null) ...[
                      _InfoRow('Business', po.buyer!.businessName ?? 'N/A'),
                      _InfoRow('Contact', po.buyer!.ownerName ?? 'N/A'),
                      _InfoRow('Phone', po.buyer!.phone),
                      if (po.buyer!.address != null)
                        _InfoRow('Address', po.buyer!.address!),
                    ] else ...[
                      const _InfoRow('Status', 'Unregistered Buyer'),
                      const Text(
                        'Buyer has not registered yet',
                        style: TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    ],
                  ] else ...[
                    if (po.vendor != null) ...[
                      _InfoRow('Business', po.vendor!.businessName ?? 'N/A'),
                      _InfoRow('Contact', po.vendor!.ownerName ?? 'N/A'),
                      _InfoRow('Phone', po.vendor!.phone),
                      if (po.vendor!.address != null)
                        _InfoRow('Address', po.vendor!.address!),
                    ],
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Items Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Items',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const Divider(),
                  ...po.items.map((item) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.item?.name ?? 'Unknown Item',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              Text(
                                '${item.quantity} × ₹${item.unitPrice.toStringAsFixed(2)}',
                                style: const TextStyle(color: Colors.grey, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '₹${item.totalPrice.toStringAsFixed(2)}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  )),
                  const Divider(),
                  _InfoRow('Subtotal', '₹${po.subtotal.toStringAsFixed(2)}'),
                  if (po.discountAmount > 0)
                    _InfoRow('Discount', '-₹${po.discountAmount.toStringAsFixed(2)}'),
                  if (po.otherCharges > 0)
                    _InfoRow('Other Charges', '₹${po.otherCharges.toStringAsFixed(2)}'),
                  if (po.gstApplicable && po.gstAmount > 0)
                    _InfoRow('GST', '₹${po.gstAmount.toStringAsFixed(2)}'),
                  const Divider(),
                  _InfoRow(
                    'Total',
                    '₹${po.totalAmount.toStringAsFixed(2)}',
                    bold: true,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Action Buttons
          if (isVendor) ...[
            // Vendor can create DC
            if (po.status == POStatus.approved ||
                po.status == POStatus.inProgress ||
                po.status == POStatus.partiallyCompleted ||
                po.status == POStatus.dispatched)
              ElevatedButton.icon(
                onPressed: () => _createDeliveryChallan(po),
                icon: const Icon(Icons.local_shipping),
                label: const Text('Create Delivery Challan'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.all(16),
                ),
              ),
            const SizedBox(height: 12),
            // Generate Invoice (after DC delivered)
            ElevatedButton.icon(
              onPressed: () => _generateInvoice(po),
              icon: const Icon(Icons.receipt_long),
              label: const Text('Generate Invoice'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.all(16),
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatusChip(POStatus status) {
    Color color;
    switch (status) {
      case POStatus.pending:
        color = Colors.orange;
        break;
      case POStatus.approved:
        color = Colors.green;
        break;
      case POStatus.inProgress:
        color = Colors.teal;
        break;
      case POStatus.partiallyCompleted:
        color = Colors.indigo;
        break;
      case POStatus.dispatched:
        color = Colors.purple;
        break;
      case POStatus.completed:
        color = Colors.blue;
        break;
      case POStatus.cancelled:
        color = Colors.grey;
        break;
    }

    return Chip(
      label: Text(
        status.value.toUpperCase(),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
      backgroundColor: color,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;

  const _InfoRow(this.label, this.value, {this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.w500,
              fontSize: bold ? 16 : 14,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                fontSize: bold ? 16 : 14,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
