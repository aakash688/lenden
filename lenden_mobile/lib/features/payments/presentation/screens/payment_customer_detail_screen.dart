import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../shared/models/payment_model.dart';
import '../../../../shared/widgets/loading_widget.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../invoices/presentation/providers/invoice_provider.dart';
import '../providers/payment_provider.dart';
import 'payment_detail_screen.dart';
import 'record_payment_screen.dart';

/// Outstanding + payment history for one counterparty (buyer↔vendor).
class PaymentCustomerDetailScreen extends ConsumerWidget {
  final String counterpartyId;

  const PaymentCustomerDetailScreen({
    super.key,
    required this.counterpartyId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(authStateProvider).user;
    final historyAsync = ref.watch(customerPaymentHistoryProvider(counterpartyId));
    final summaryAsync = ref.watch(customerPaymentSummariesProvider);

    CustomerPaymentSummary? summary;
    final list = summaryAsync.asData?.value;
    if (list != null) {
      for (final s in list) {
        if (s.counterpartyId == counterpartyId) {
          summary = s;
          break;
        }
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(summary?.displayName ?? 'Payments'),
      ),
      body: historyAsync.when(
        data: (payments) {
          final outstanding = summary?.balance ?? 0;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Outstanding',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '₹${outstanding.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Colors.green,
                        ),
                      ),
                      if (summary != null && summary.nextScheduledDate != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Next scheduled: ${DateFormat('dd MMM yyyy').format(summary.nextScheduledDate!)}',
                          style: TextStyle(color: Colors.grey[700]),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Payment history',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 8),
              if (payments.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('No payment records yet')),
                )
              else
                ...payments.map((p) => _PaymentTile(
                      payment: p,
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PaymentDetailScreen(paymentId: p.id),
                          ),
                        );
                      },
                    )),
            ],
          );
        },
        loading: () => const LoadingWidget(),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
      floatingActionButton: me != null
          ? FloatingActionButton.extended(
              onPressed: () async {
                final ok = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => const RecordPaymentScreen()),
                );
                if (ok == true && context.mounted) {
                  ref.invalidate(customerPaymentHistoryProvider(counterpartyId));
                  ref.invalidate(customerPaymentSummariesProvider);
                  ref.invalidate(paymentListProvider);
                  ref.invalidate(invoiceListProvider);
                }
              },
              icon: const Icon(Icons.add),
              label: const Text('Record payment'),
            )
          : null,
    );
  }
}

class _PaymentTile extends StatelessWidget {
  final PaymentModel payment;
  final VoidCallback onTap;

  const _PaymentTile({required this.payment, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('dd MMM yyyy, hh:mm a').format(payment.createdAt.toLocal());
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: _statusColor(payment.status.value),
          child: const Icon(Icons.payment, color: Colors.white, size: 20),
        ),
        title: Text('₹${payment.amount.toStringAsFixed(2)}'),
        subtitle: Text('$dateStr • ${payment.status.value}'),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
      case 'pending_vendor_confirmation':
        return Colors.orange;
      case 'confirmed':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }
}
