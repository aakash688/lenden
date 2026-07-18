import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../shared/widgets/loading_widget.dart';
import '../providers/invoice_provider.dart';
import 'invoice_detail_screen.dart';

/// All invoices for one customer/vendor pair (newest first).
class CustomerInvoiceHistoryScreen extends ConsumerWidget {
  final String counterpartyId;
  final String title;

  const CustomerInvoiceHistoryScreen({
    super.key,
    required this.counterpartyId,
    required this.title,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(customerInvoiceHistoryProvider(counterpartyId));

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
      ),
      body: async.when(
        data: (invoices) {
          if (invoices.isEmpty) {
            return const Center(child: Text('No invoices'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(8),
            itemCount: invoices.length,
            itemBuilder: (context, index) {
              final inv = invoices[index];
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: _statusColor(inv.status.value),
                    child: const Icon(Icons.receipt, color: Colors.white, size: 18),
                  ),
                  title: Text(inv.invoiceNumber),
                  subtitle: Text(
                    '₹${inv.totalAmount.toStringAsFixed(2)} • ${DateFormat('dd MMM yyyy').format(inv.createdAt.toLocal())}',
                  ),
                  trailing: Text(inv.status.value.toUpperCase(),
                      style: const TextStyle(fontSize: 11)),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => InvoiceDetailScreen(invoiceId: inv.id),
                      ),
                    );
                  },
                ),
              );
            },
          );
        },
        loading: () => const LoadingWidget(),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'unpaid':
        return Colors.orange;
      case 'partially_paid':
        return Colors.amber;
      case 'paid':
        return Colors.green;
      case 'overdue':
        return Colors.red;
      default:
        return Colors.blueGrey;
    }
  }
}
