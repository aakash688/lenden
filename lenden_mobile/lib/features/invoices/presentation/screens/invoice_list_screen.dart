import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../shared/widgets/empty_state_widget.dart';
import '../../../../../shared/widgets/loading_widget.dart';
import '../providers/invoice_provider.dart';
import 'invoice_detail_screen.dart';
import 'customer_invoice_history_screen.dart';
import 'create_invoice_screen.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../../shared/models/user_model.dart';
import '../../../payments/presentation/screens/record_payment_screen.dart';

/// Invoice list screen
class InvoiceListScreen extends ConsumerWidget {
  const InvoiceListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoicesAsync = ref.watch(invoiceListProvider);
    final me = ref.watch(authStateProvider).user;
    final isVendor = me?.role == UserRole.vendor;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Invoices'),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: () {
              _showFilterOptions(context, ref);
            },
          ),
        ],
      ),
      body: invoicesAsync.when(
        data: (invoices) {
          if (invoices.isEmpty) {
            return const EmptyStateWidget(
              icon: Icons.receipt,
              title: 'No invoices yet',
              subtitle: 'Invoices will appear here',
            );
          }

          // Group invoices by counterparty (buyer sees vendors, vendor sees buyers)
          final isVendor = me?.role == UserRole.vendor;
          final grouped = <String, List<dynamic>>{};
          for (final inv in invoices) {
            final key = isVendor ? inv.buyerId : inv.vendorId;
            grouped.putIfAbsent(key, () => []).add(inv);
          }

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(invoiceListProvider);
            },
            child: ListView(
              children: [
                // Overall outstanding
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isVendor ? 'Total receivable' : 'Total payable',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '₹${invoices.fold<double>(0, (sum, inv) => sum + inv.outstandingAmount).toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: Colors.green,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Grouped by party
                ...grouped.entries.map((entry) {
                  final partyInvoices = entry.value.cast<dynamic>();
                  // Pull a representative name from the first invoice
                  final first = partyInvoices.first;
                  final partyName = isVendor
                      ? (first.buyer?.businessName ?? 'Buyer')
                      : (first.vendor?.businessName ?? 'Vendor');
                  final outstanding = partyInvoices.fold<double>(
                    0,
                    (sum, inv) => sum + (inv as dynamic).outstandingAmount,
                  );
                  final pendingCount = partyInvoices.where((inv) {
                    final s = (inv as dynamic).status.value as String;
                    return s == 'unpaid' || s == 'partially_paid' || s == 'overdue';
                  }).length;

                  return Card(
                    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: ExpansionTile(
                      title: InkWell(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => CustomerInvoiceHistoryScreen(
                                counterpartyId: entry.key,
                                title: partyName,
                              ),
                            ),
                          );
                        },
                        child: Text(
                          partyName,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                      subtitle: Text(
                        'Pending invoices: $pendingCount • Outstanding: ₹${outstanding.toStringAsFixed(2)}',
                      ),
                      children: [
                        ...partyInvoices.map((invoice) {
                          final inv = invoice;
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: _getStatusColor(inv.status.value),
                              child: const Icon(Icons.receipt, color: Colors.white, size: 18),
                            ),
                            title: Text(inv.invoiceNumber),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 2),
                                Text(
                                  'Total: ₹${inv.totalAmount.toStringAsFixed(2)} • Paid: ₹${inv.paidAmount.toStringAsFixed(2)} • Due: ₹${inv.outstandingAmount.toStringAsFixed(2)}',
                                ),
                                const SizedBox(height: 6),
                                _StatusChip(status: inv.status.value),
                              ],
                            ),
                            isThreeLine: true,
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => InvoiceDetailScreen(invoiceId: inv.id),
                                ),
                              );
                            },
                          );
                        }),
                        const SizedBox(height: 8),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 80),
              ],
            ),
          );
        },
        loading: () => const LoadingWidget(message: 'Loading invoices...'),
        error: (error, stack) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text('Error: $error'),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => ref.invalidate(invoiceListProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: isVendor
          ? FloatingActionButton.extended(
              heroTag: 'new_invoice_fab',
              onPressed: () async {
                final created = await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CreateInvoiceScreen()),
                );
                if (created == true) {
                  ref.invalidate(invoiceListProvider);
                  ref.invalidate(outstandingInvoicesProvider);
                  ref.invalidate(totalOutstandingProvider);
                }
              },
              icon: const Icon(Icons.add),
              label: const Text('New Invoice'),
            )
          : FloatingActionButton.extended(
              heroTag: 'record_payment_fab',
              onPressed: () async {
                final recorded = await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const RecordPaymentScreen()),
                );
                // Payment confirmation updates invoice status; refresh invoices when returning.
                if (recorded == true) {
                  ref.invalidate(invoiceListProvider);
                  ref.invalidate(outstandingInvoicesProvider);
                  ref.invalidate(totalOutstandingProvider);
                }
              },
              icon: const Icon(Icons.payment),
              label: const Text('Record Payment'),
            ),
    );
  }

  void _showFilterOptions(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.all_inbox),
                title: const Text('All Invoices'),
                onTap: () {
                  Navigator.pop(context);
                  ref.invalidate(invoiceListProvider);
                },
              ),
              ListTile(
                leading: const Icon(Icons.pending, color: Colors.orange),
                title: const Text('Unpaid'),
                onTap: () {
                  Navigator.pop(context);
                  // TODO: Filter by unpaid
                },
              ),
              ListTile(
                leading: const Icon(Icons.check_circle, color: Colors.green),
                title: const Text('Paid'),
                onTap: () {
                  Navigator.pop(context);
                  // TODO: Filter by paid
                },
              ),
              ListTile(
                leading: const Icon(Icons.warning, color: Colors.red),
                title: const Text('Overdue'),
                onTap: () {
                  Navigator.pop(context);
                  // TODO: Filter by overdue
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'unpaid':
        return Colors.orange;
      case 'partially_paid':
        return Colors.amber;
      case 'paid':
        return Colors.green;
      case 'overdue':
        return Colors.red;
      case 'cancelled':
        return Colors.grey;
      default:
        return Colors.blue;
    }
  }
}

class _StatusChip extends StatelessWidget {
  final String status;

  const _StatusChip({required this.status});

  @override
  Widget build(BuildContext context) {
    Color color;
    switch (status.toLowerCase()) {
      case 'unpaid':
        color = Colors.orange;
        break;
      case 'partially_paid':
        color = Colors.amber;
        break;
      case 'paid':
        color = Colors.green;
        break;
      case 'overdue':
        color = Colors.red;
        break;
      case 'cancelled':
        color = Colors.grey;
        break;
      default:
        color = Colors.blue;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      child: Text(
        status.toUpperCase(),
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
