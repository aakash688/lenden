import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../shared/models/payment_model.dart';
import '../../../../shared/widgets/loading_widget.dart';
import '../../../invoices/presentation/providers/invoice_provider.dart';
import '../providers/payment_provider.dart';
import 'payment_customer_detail_screen.dart';
import 'payment_detail_screen.dart';
import 'record_payment_screen.dart';

enum _PaymentListMode { byParty, allTransactions }

/// Payment list: customer summary columns or flat transaction list.
class PaymentListScreen extends ConsumerStatefulWidget {
  const PaymentListScreen({super.key});

  @override
  ConsumerState<PaymentListScreen> createState() => _PaymentListScreenState();
}

class _PaymentListScreenState extends ConsumerState<PaymentListScreen> {
  _PaymentListMode _mode = _PaymentListMode.byParty;

  @override
  Widget build(BuildContext context) {
    final paymentsAsync = ref.watch(paymentListProvider);
    final summariesAsync = ref.watch(customerPaymentSummariesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Payments'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () async {
              final recorded = await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const RecordPaymentScreen(),
                ),
              );
              if (recorded == true) {
                ref.invalidate(paymentListProvider);
                ref.invalidate(customerPaymentSummariesProvider);
                ref.invalidate(invoiceListProvider);
                ref.invalidate(outstandingInvoicesProvider);
                ref.invalidate(totalOutstandingProvider);
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: SegmentedButton<_PaymentListMode>(
              segments: const [
                ButtonSegment(
                  value: _PaymentListMode.byParty,
                  label: Text('By party'),
                  icon: Icon(Icons.groups, size: 18),
                ),
                ButtonSegment(
                  value: _PaymentListMode.allTransactions,
                  label: Text('All'),
                  icon: Icon(Icons.list, size: 18),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (s) {
                setState(() => _mode = s.first);
              },
            ),
          ),
          Expanded(
            child: _mode == _PaymentListMode.byParty
                ? _buildByParty(context, summariesAsync)
                : _buildAllTransactions(context, paymentsAsync),
          ),
        ],
      ),
    );
  }

  Widget _buildByParty(
    BuildContext context,
    AsyncValue<List<CustomerPaymentSummary>> summariesAsync,
  ) {
    return summariesAsync.when(
      data: (rows) {
        if (rows.isEmpty) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.groups, size: 64, color: Colors.grey),
                SizedBox(height: 16),
                Text('No invoice data yet'),
              ],
            ),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          itemCount: rows.length,
          itemBuilder: (context, index) {
            final row = rows[index];
            final balanceText = row.balance > 0
                ? '₹${row.balance.toStringAsFixed(2)}'
                : '₹0.00';
            final dueSuffix = row.balance > 0 && row.nextScheduledDate != null
                ? ' (Due: ${DateFormat('dd MMM yyyy').format(row.nextScheduledDate!)})'
                : '';

            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: InkWell(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PaymentCustomerDetailScreen(
                        counterpartyId: row.counterpartyId,
                      ),
                    ),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.displayName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _MiniCol(
                              label: 'Total',
                              value: '₹${row.totalInvoiceAmount.toStringAsFixed(2)}',
                            ),
                          ),
                          Expanded(
                            child: _MiniCol(
                              label: 'Paid',
                              value: '₹${row.paidAmount.toStringAsFixed(2)}',
                            ),
                          ),
                          Expanded(
                            child: _MiniCol(
                              label: 'Balance',
                              value: '$balanceText$dueSuffix',
                              valueSmall: true,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
      loading: () => const LoadingWidget(),
      error: (e, _) => Center(child: Text('Error: $e')),
    );
  }

  Widget _buildAllTransactions(
    BuildContext context,
    AsyncValue<List<PaymentModel>> paymentsAsync,
  ) {
    return paymentsAsync.when(
      data: (payments) {
        if (payments.isEmpty) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.payment, size: 64, color: Colors.grey),
                SizedBox(height: 16),
                Text('No payments yet'),
              ],
            ),
          );
        }

        return ListView.builder(
          itemCount: payments.length,
          itemBuilder: (context, index) {
            final payment = payments[index];

            return ListTile(
              leading: CircleAvatar(
                backgroundColor: _getStatusColor(payment.status.value),
                child: const Icon(Icons.payment, color: Colors.white),
              ),
              title: Text('₹${payment.amount.toStringAsFixed(2)}'),
              subtitle: Text(
                '${payment.paymentNumber} • ${payment.paymentMode ?? 'N/A'} • ${payment.status.value}',
              ),
              trailing: _StatusChip(status: payment.status.value),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PaymentDetailScreen(paymentId: payment.id),
                  ),
                );
              },
            );
          },
        );
      },
      loading: () => const LoadingWidget(),
      error: (error, stack) => Center(
        child: Text('Error: $error'),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Colors.orange;
      case 'pending_vendor_confirmation':
        return Colors.deepOrange;
      case 'confirmed':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }
}

class _MiniCol extends StatelessWidget {
  final String label;
  final String value;
  final bool valueSmall;

  const _MiniCol({
    required this.label,
    required this.value,
    this.valueSmall = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Colors.grey[600],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: valueSmall ? 12 : 14,
          ),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String status;

  const _StatusChip({required this.status});

  @override
  Widget build(BuildContext context) {
    Color color;
    switch (status.toLowerCase()) {
      case 'pending':
        color = Colors.orange;
        break;
      case 'pending_vendor_confirmation':
        color = Colors.deepOrange;
        break;
      case 'confirmed':
        color = Colors.green;
        break;
      case 'rejected':
        color = Colors.red;
        break;
      default:
        color = Colors.grey;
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
