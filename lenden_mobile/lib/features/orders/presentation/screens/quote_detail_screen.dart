import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../../shared/widgets/loading_widget.dart';
import '../../../../../shared/models/quote_model.dart';
import '../../../../shared/models/user_model.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../providers/orders_provider.dart';

/// Quote detail screen
class QuoteDetailScreen extends ConsumerStatefulWidget {
  final String quoteId;

  const QuoteDetailScreen({super.key, required this.quoteId});

  @override
  ConsumerState<QuoteDetailScreen> createState() => _QuoteDetailScreenState();
}

class _QuoteDetailScreenState extends ConsumerState<QuoteDetailScreen> {
  bool _isProcessing = false;

  @override
  Widget build(BuildContext context) {
    final quoteAsync = ref.watch(quoteDetailProvider(widget.quoteId));
    final me = ref.watch(authStateProvider).user;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Quote Details'),
      ),
      // Explicitly set floatingActionButton to null to prevent conflicts
      floatingActionButton: null,
      body: quoteAsync.when(
        data: (quote) {
          // Quotes table allows: sent, approved, rejected, expired, po_generated
          // Only allow actions while quote is still "sent".
          final isBuyerForThisQuote =
              me != null && me.role == UserRole.buyer && quote.buyerId == me.id;
          final isVendorForThisQuote =
              me != null && me.role == UserRole.vendor && quote.vendorId == me.id;

          // Buyer can approve/reject. Vendor can approve on behalf.
          final canApprove = quote.status.value == 'sent' &&
              (isBuyerForThisQuote || isVendorForThisQuote);
          final canReject = quote.status.value == 'sent' && isBuyerForThisQuote;
          
          return Stack(
            children: [
              ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _InfoCard(
                    title: 'Quote Information',
                    children: [
                      _InfoRow('Quote Number', quote.quoteNumber),
                      _InfoRow('Status', quote.status.value.toUpperCase()),
                      _InfoRow('Valid Until', quote.validUntil.toString().split(' ')[0]),
                      if (quote.status == QuoteStatus.approved ||
                          quote.status == QuoteStatus.poGenerated) ...[
                        const Divider(),
                        _InfoRow(
                          'Approved At',
                          quote.approvedAt != null
                              ? DateFormat('dd MMM yyyy, hh:mm a')
                                  .format(quote.approvedAt!.toLocal())
                              : 'N/A',
                        ),
                        _InfoRow('Approved By', _formatApprovedBy(quote)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 16),
                  _InfoCard(
                    title: 'Vendor',
                    children: [
                      _InfoRow('Business', quote.vendor?.businessName ?? 'Unknown'),
                      _InfoRow('Contact', quote.vendor?.ownerName ?? 'N/A'),
                      _InfoRow('Phone', quote.vendor?.phone ?? 'N/A'),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _InfoCard(
                    title: 'Items',
                    children: quote.items.map((item) {
                      return ListTile(
                        leading: const Icon(Icons.inventory_2),
                        title: Text(item.item?.name ?? 'Item'),
                        subtitle: Text('Qty: ${item.quantity} × ₹${item.unitPrice}'),
                        trailing: Text(
                          '₹${item.total.toStringAsFixed(2)}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  _InfoCard(
                    title: 'Amount Details',
                    children: [
                      _InfoRow('Subtotal', '₹${quote.subtotal.toStringAsFixed(2)}'),
                      _InfoRow('Tax', '₹${quote.taxAmount.toStringAsFixed(2)}'),
                      const Divider(),
                      _InfoRow(
                        'Total Amount',
                        '₹${quote.totalAmount.toStringAsFixed(2)}',
                      ),
                    ],
                  ),
                  if (quote.terms != null) ...[
                    const SizedBox(height: 16),
                    _InfoCard(
                      title: 'Terms & Conditions',
                      children: [
                        Text(quote.terms!),
                      ],
                    ),
                  ],
                  // Add bottom padding for FABs
                  if (canApprove || canReject) const SizedBox(height: 100),
                ],
              ),
              // Floating Action Buttons
              if (canApprove || canReject)
                Positioned(
                  bottom: 16,
                  right: 16,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (canReject)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: FloatingActionButton.extended(
                            heroTag: 'reject_quote_fab',
                            onPressed: _isProcessing ? null : () => _rejectQuote(context, ref),
                            backgroundColor: Colors.red,
                            icon: const Icon(Icons.close),
                            label: const Text('Reject'),
                          ),
                        ),
                      if (canApprove)
                        FloatingActionButton.extended(
                          heroTag: 'approve_quote_fab',
                          onPressed: _isProcessing ? null : () => _approveQuote(context, ref),
                          backgroundColor: Colors.green,
                          icon: const Icon(Icons.check),
                          label: Text(
                            isVendorForThisQuote ? 'Approve (On behalf)' : 'Approve',
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
        loading: () => const LoadingWidget(),
        error: (error, stack) => Center(
          child: Text('Error: $error'),
        ),
      ),
    );
  }

  String _formatApprovedBy(QuoteModel quote) {
    // If vendor approved on behalf of customer
    if (quote.approvedOnBehalf) {
      final vendorName = quote.vendor?.businessName ?? 'Vendor';
      final at = quote.approvedAt != null
          ? DateFormat('dd MMM yyyy, hh:mm a').format(quote.approvedAt!.toLocal())
          : 'N/A';
      return '$vendorName (vendor) on behalf of customer • $at';
    }

    final role = (quote.approvedByRole ?? '').toLowerCase();
    if (role == 'buyer') {
      final buyerName = quote.buyer?.businessName ??
          quote.buyerTempName ??
          quote.buyerPhone ??
          'Buyer';
      return '$buyerName (buyer)';
    }
    if (role == 'vendor') {
      final vendorName = quote.vendor?.businessName ?? 'Vendor';
      return '$vendorName (vendor)';
    }
    return 'N/A';
  }

  Future<void> _approveQuote(BuildContext context, WidgetRef ref) async {
    final me = ref.read(authStateProvider).user;
    if (me == null) return;

    // Check current quote status first
    QuoteModel? quote;
    try {
      final quoteAsync = ref.read(quoteDetailProvider(widget.quoteId));
      quote = await quoteAsync.when(
        data: (q) => q,
        loading: () async {
          // Wait for data to load
          return await ref.read(quoteDetailProvider(widget.quoteId).future);
        },
        error: (_, __) => null,
      );
    } catch (e) {
      print('Error loading quote: $e');
    }

    if (quote == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to load quote details'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    // Check if already approved or rejected
    if (quote.status.value == 'approved' || quote.status.value == 'po_generated') {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This quote has already been approved'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    if (quote.status.value == 'rejected') {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This quote has been rejected and cannot be approved'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    final isVendorForThisQuote = me.role == UserRole.vendor && quote.vendorId == me.id;
    final isBuyerForThisQuote = me.role == UserRole.buyer && quote.buyerId == me.id;

    if (!isVendorForThisQuote && !isBuyerForThisQuote) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('You are not allowed to approve this quote'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(isVendorForThisQuote ? 'Approve on behalf?' : 'Approve Quote'),
          content: Text(
            isVendorForThisQuote
                ? 'You are approving this quote on behalf of the customer. This will generate a Purchase Order. Continue?'
                : 'Approving this quote will generate a Purchase Order. Continue?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Approve'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    setState(() {
      _isProcessing = true;
    });

    try {
      final success = await ref
          .read(ordersStateProvider.notifier)
          .approveQuote(
            widget.quoteId,
            actorId: me.id,
            actorRole: me.role == UserRole.vendor ? 'vendor' : 'buyer',
            approvedOnBehalf: isVendorForThisQuote,
          );
      
      if (context.mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Quote approved and PO generated!'),
              backgroundColor: Colors.green,
            ),
          );
          // Refresh the quote data
          ref.invalidate(quoteDetailProvider(widget.quoteId));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                ref.read(ordersStateProvider).error ?? 'Failed to approve quote',
              ),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  Future<void> _rejectQuote(BuildContext context, WidgetRef ref) async {
    // Check current quote status first
    QuoteModel? quote;
    try {
      final quoteAsync = ref.read(quoteDetailProvider(widget.quoteId));
      quote = await quoteAsync.when(
        data: (q) => q,
        loading: () async {
          // Wait for data to load
          return await ref.read(quoteDetailProvider(widget.quoteId).future);
        },
        error: (_, __) => null,
      );
    } catch (e) {
      print('Error loading quote: $e');
    }

    if (quote == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to load quote details'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    // Check if already approved or rejected
    if (quote.status.value == 'approved' || quote.status.value == 'po_generated') {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This quote has already been approved and cannot be rejected'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    if (quote.status.value == 'rejected') {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This quote has already been rejected'),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    final reasonController = TextEditingController();
    
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Reject Quote'),
          content: TextField(
            controller: reasonController,
            decoration: const InputDecoration(
              labelText: 'Reason for rejection',
              hintText: 'Enter reason...',
            ),
            maxLines: 3,
            autofocus: true,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (reasonController.text.trim().isEmpty) {
                  return;
                }
                Navigator.pop(context, true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
              ),
              child: const Text('Reject'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    setState(() {
      _isProcessing = true;
    });

    try {
      final success = await ref
          .read(ordersStateProvider.notifier)
          .rejectQuote(widget.quoteId, reasonController.text);
      
      if (context.mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Quote rejected'),
              backgroundColor: Colors.orange,
            ),
          );
          // Refresh the quote data
          ref.invalidate(quoteDetailProvider(widget.quoteId));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                ref.read(ordersStateProvider).error ?? 'Failed to reject quote',
              ),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }
}

class _InfoCard extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _InfoCard({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Divider(),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),
          Text(value),
        ],
      ),
    );
  }
}
