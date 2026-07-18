import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import '../../../../../shared/widgets/loading_widget.dart';
import '../providers/invoice_provider.dart';
import '../../../payments/presentation/screens/record_payment_screen.dart';

/// Invoice detail screen
class InvoiceDetailScreen extends ConsumerWidget {
  final String invoiceId;

  const InvoiceDetailScreen({super.key, required this.invoiceId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoiceAsync = ref.watch(invoiceDetailProvider(invoiceId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Invoice Details'),
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf),
            onPressed: () {
              _showPDFPreview(context, ref);
            },
          ),
          IconButton(
            icon: const Icon(Icons.more_vert),
            onPressed: () {
              _showActions(context, ref);
            },
          ),
        ],
      ),
      // Explicitly set floatingActionButton to null to prevent conflicts
      floatingActionButton: null,
      body: invoiceAsync.when(
        data: (invoice) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _InfoCard(
                title: 'Invoice Information',
                children: [
                  _InfoRow('Invoice Number', invoice.invoiceNumber),
                  _InfoRow('Status', invoice.status.value.toUpperCase()),
                  _InfoRow('Created', invoice.createdAt.toString().split('.')[0]),
                  _InfoRow('Due Date', invoice.dueDate?.toString().split(' ')[0] ?? 'N/A'),
                ],
              ),
              const SizedBox(height: 16),
              _InfoCard(
                title: 'Vendor',
                children: [
                  _InfoRow('Business', invoice.vendor?.businessName ?? 'Unknown'),
                  _InfoRow('Contact', invoice.vendor?.ownerName ?? 'N/A'),
                  _InfoRow('Phone', invoice.vendor?.phone ?? 'N/A'),
                  if (invoice.vendor?.gstin != null)
                    _InfoRow('GSTIN', invoice.vendor!.gstin!),
                ],
              ),
              const SizedBox(height: 16),
              _InfoCard(
                title: 'Buyer',
                children: [
                  _InfoRow('Business', invoice.buyer?.businessName ?? 'Unknown'),
                  _InfoRow('Contact', invoice.buyer?.ownerName ?? 'N/A'),
                  _InfoRow('Phone', invoice.buyer?.phone ?? 'N/A'),
                  if (invoice.buyer?.gstin != null)
                    _InfoRow('GSTIN', invoice.buyer!.gstin!),
                ],
              ),
              const SizedBox(height: 16),
              _InfoCard(
                title: 'Items',
                children: invoice.items.map((item) {
                  return ListTile(
                    leading: const Icon(Icons.inventory_2),
                    title: Text(item.item?.name ?? 'Item'),
                    subtitle: Text('Qty: ${item.quantity} × ₹${item.unitPrice} + ${item.taxRate}% tax'),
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
                  _InfoRow('Subtotal', '₹${invoice.subtotal.toStringAsFixed(2)}'),
                  _InfoRow('Tax', '₹${invoice.taxAmount.toStringAsFixed(2)}'),
                  const Divider(thickness: 2),
                  _InfoRow(
                    'Total Amount',
                    '₹${invoice.totalAmount.toStringAsFixed(2)}',
                  ),
                ],
              ),
              if (invoice.notes != null) ...[
                const SizedBox(height: 16),
                _InfoCard(
                  title: 'Notes',
                  children: [
                    Text(invoice.notes!),
                  ],
                ),
              ],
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

  void _showPDFPreview(BuildContext context, WidgetRef ref) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(),
      ),
    );

    await ref.read(invoiceStateProvider.notifier).generatePDF(invoiceId);
    
    if (!context.mounted) return;
    Navigator.pop(context);

    final pdfData = ref.read(invoiceStateProvider).pdfData;
    
    if (pdfData != null && context.mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(
              title: const Text('Invoice PDF'),
            ),
            body: PdfPreview(
              build: (format) => pdfData,
              canChangePageFormat: false,
              canDebug: false,
            ),
          ),
        ),
      );
      
      ref.read(invoiceStateProvider.notifier).clearPDF();
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to generate PDF'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showActions(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.share),
                title: const Text('Share Invoice'),
                onTap: () {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Share functionality coming soon')),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.download),
                title: const Text('Download PDF'),
                onTap: () {
                  Navigator.pop(context);
                  _showPDFPreview(context, ref);
                },
              ),
              ListTile(
                leading: const Icon(Icons.payments, color: Colors.green),
                title: const Text('Record Payment'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RecordPaymentScreen(invoiceId: invoiceId),
                    ),
                  ).then((changed) {
                    if (changed == true) {
                      // Refresh detail + list immediately
                      ref.invalidate(invoiceDetailProvider(invoiceId));
                      ref.invalidate(invoiceListProvider);
                      ref.invalidate(outstandingInvoicesProvider);
                      ref.invalidate(totalOutstandingProvider);
                    }
                  });
                },
              ),
            ],
          ),
        );
      },
    );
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
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}
