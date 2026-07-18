import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../shared/models/payment_model.dart';
import '../../../../../shared/widgets/loading_widget.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../shared/models/user_model.dart';
import '../../../invoices/presentation/providers/invoice_provider.dart';
import '../../data/payments_repository.dart';
import '../../../../core/config/supabase_config.dart';
import '../providers/payment_provider.dart';

/// Payment detail screen with role-based actions
class PaymentDetailScreen extends ConsumerWidget {
  final String paymentId;

  const PaymentDetailScreen({super.key, required this.paymentId});

  static String _statusLabel(PaymentStatus s) {
    switch (s) {
      case PaymentStatus.pending:
        return 'PENDING';
      case PaymentStatus.pendingVendorConfirmation:
        return 'PENDING VENDOR CONFIRMATION';
      case PaymentStatus.confirmed:
        return 'CONFIRMED';
      case PaymentStatus.rejected:
        return 'REJECTED';
    }
  }

  static bool _vendorCanAct(PaymentModel p) {
    return p.status == PaymentStatus.pending ||
        p.status == PaymentStatus.pendingVendorConfirmation;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final paymentAsync = ref.watch(paymentDetailProvider(paymentId));
    final me = ref.watch(authStateProvider).user;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Payment Details'),
        actions: [
          paymentAsync.when(
            data: (payment) {
              final showMenu = me?.isVendor == true && _vendorCanAct(payment);
              if (!showMenu) return const SizedBox.shrink();
              return IconButton(
                icon: const Icon(Icons.more_vert),
                onPressed: () => _showActions(context, ref, payment),
              );
            },
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          ),
        ],
      ),
      body: paymentAsync.when(
        data: (payment) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (payment.status == PaymentStatus.pendingVendorConfirmation) ...[
                Card(
                  color: Colors.orange.shade50,
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Awaiting vendor confirmation. Balances update after the vendor confirms.',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              _InfoCard(
                title: 'Payment Information',
                children: [
                  _InfoRow('Reference', payment.paymentReference),
                  _InfoRow('Status', _statusLabel(payment.status)),
                  _InfoRow('Mode', payment.paymentMode?.toUpperCase() ?? 'N/A'),
                  _InfoRow('Amount', '₹${payment.amount.toStringAsFixed(2)}'),
                  _InfoRow('Date', payment.createdAt.toString().split('.')[0]),
                  if (payment.referenceNumber != null)
                    _InfoRow('Ref Number', payment.referenceNumber!),
                ],
              ),
              const SizedBox(height: 16),
              _InfoCard(
                title: 'Buyer',
                children: [
                  _InfoRow('Business', payment.buyer?.businessName ?? 'Unknown'),
                  _InfoRow('Phone', payment.buyer?.phone ?? 'N/A'),
                ],
              ),
              const SizedBox(height: 16),
              _InfoCard(
                title: 'Vendor',
                children: [
                  _InfoRow('Business', payment.vendor?.businessName ?? 'Unknown'),
                  _InfoRow('Phone', payment.vendor?.phone ?? 'N/A'),
                ],
              ),
              if (me?.isVendor == true && _vendorCanAct(payment)) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => _confirmPayment(context, ref),
                        icon: const Icon(Icons.check_circle),
                        label: const Text('Confirm'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _rejectPayment(context, ref),
                        icon: const Icon(Icons.cancel),
                        label: const Text('Reject'),
                      ),
                    ),
                  ],
                ),
              ],
              if (me?.role == UserRole.buyer &&
                  payment.status == PaymentStatus.pending) ...[
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () async {
                    final repo = PaymentsRepository(supabase);
                    await repo.buyerMarkPendingVendorConfirmation(paymentId);
                    if (context.mounted) {
                      ref.invalidate(paymentDetailProvider(paymentId));
                      ref.invalidate(paymentListProvider);
                      ref.invalidate(customerPaymentSummariesProvider);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Submitted for vendor confirmation')),
                      );
                    }
                  },
                  icon: const Icon(Icons.send),
                  label: const Text('Submit for vendor confirmation'),
                ),
              ],
              if (payment.proofUrl != null) ...[
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Payment Proof',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const Divider(),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            payment.proofUrl!,
                            height: 300,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            loadingBuilder: (context, child, loadingProgress) {
                              if (loadingProgress == null) return child;
                              return const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(50.0),
                                  child: CircularProgressIndicator(),
                                ),
                              );
                            },
                            errorBuilder: (context, error, stackTrace) {
                              return Container(
                                height: 200,
                                color: Colors.grey[200],
                                child: const Center(
                                  child: Icon(Icons.error, size: 50),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (payment.notes != null) ...[
                const SizedBox(height: 16),
                _InfoCard(
                  title: 'Notes',
                  children: [
                    Text(payment.notes!),
                  ],
                ),
              ],
            ],
          );
        },
        loading: () => const LoadingWidget(),
        error: (error, stack) => Center(child: Text('Error: $error')),
      ),
    );
  }

  void _showActions(BuildContext context, WidgetRef ref, PaymentModel payment) {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.check_circle, color: Colors.green),
                title: const Text('Confirm Payment'),
                onTap: () {
                  Navigator.pop(context);
                  _confirmPayment(context, ref);
                },
              ),
              ListTile(
                leading: const Icon(Icons.cancel, color: Colors.red),
                title: const Text('Reject Payment'),
                onTap: () {
                  Navigator.pop(context);
                  _rejectPayment(context, ref);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _confirmPayment(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Confirm Payment'),
          content: const Text('Confirm that you have received this payment?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(context);
                final success = await ref
                    .read(paymentStateProvider.notifier)
                    .confirmPayment(paymentId);

                if (success && context.mounted) {
                  ref.invalidate(paymentDetailProvider(paymentId));
                  ref.invalidate(paymentListProvider);
                  ref.invalidate(customerPaymentSummariesProvider);
                  ref.invalidate(invoiceListProvider);
                  ref.invalidate(outstandingInvoicesProvider);
                  ref.invalidate(totalOutstandingProvider);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Payment confirmed!'),
                      backgroundColor: Colors.green,
                    ),
                  );
                  Navigator.pop(context);
                }
              },
              child: const Text('Confirm'),
            ),
          ],
        );
      },
    );
  }

  void _rejectPayment(BuildContext context, WidgetRef ref) {
    final reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Reject Payment'),
          content: TextField(
            controller: reasonController,
            decoration: const InputDecoration(
              labelText: 'Reason',
              hintText: 'Enter reason for rejection...',
            ),
            maxLines: 3,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                if (reasonController.text.trim().isEmpty) return;

                Navigator.pop(context);
                final success = await ref
                    .read(paymentStateProvider.notifier)
                    .rejectPayment(paymentId, reasonController.text);

                if (success && context.mounted) {
                  ref.invalidate(paymentDetailProvider(paymentId));
                  ref.invalidate(paymentListProvider);
                  ref.invalidate(customerPaymentSummariesProvider);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Payment rejected')),
                  );
                  Navigator.pop(context);
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('Reject'),
            ),
          ],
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
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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
          Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
          Flexible(child: Text(value, textAlign: TextAlign.right)),
        ],
      ),
    );
  }
}
