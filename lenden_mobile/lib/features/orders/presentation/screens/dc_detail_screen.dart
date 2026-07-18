import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../../shared/widgets/loading_widget.dart';
import '../providers/orders_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../shared/models/user_model.dart';

/// Delivery Challan detail screen
class DCDetailScreen extends ConsumerWidget {
  final String dcId;

  const DCDetailScreen({super.key, required this.dcId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dcAsync = ref.watch(dcDetailProvider(dcId));
    final dc = dcAsync.asData?.value;
    final me = ref.watch(authStateProvider).user;
    final isBuyer = me?.role == UserRole.buyer;
    final canConfirmDelivery = isBuyer && dc != null && dc.status.value != 'delivered';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Delivery Challan'),
        actions: [
          IconButton(
            icon: const Icon(Icons.check_circle),
            onPressed: (dc == null || dc.status.value == 'delivered')
                ? null
                : () => _markAsDelivered(context, ref, poId: dc.poId),
          ),
        ],
      ),
      floatingActionButton: canConfirmDelivery
          ? FloatingActionButton.extended(
              onPressed: () => _markAsDelivered(context, ref, poId: dc.poId),
              icon: const Icon(Icons.check),
              label: const Text('Confirm Delivery'),
            )
          : null,
      body: dcAsync.when(
        data: (dc) {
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
                        'DC Information',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const Divider(),
                      _InfoRow('DC Number', dc.dcNumber),
                      _InfoRow('Status', dc.status.value.toUpperCase()),
                      _InfoRow(
                        'Created At',
                        DateFormat('dd MMM yyyy, hh:mm a').format(dc.createdAt.toLocal()),
                      ),
                      if (dc.deliveredAt != null)
                        _InfoRow(
                          'Delivered At',
                          DateFormat('dd MMM yyyy, hh:mm a')
                              .format(dc.deliveredAt!.toLocal()),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Transport / Logistics
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Transport Details',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const Divider(),
                      _InfoRow('Vehicle Number', dc.vehicleNumber ?? 'N/A'),
                      _InfoRow('Driver Name', dc.driverName ?? 'N/A'),
                      _InfoRow('Driver Phone', dc.driverPhone ?? 'N/A'),
                      _InfoRow(
                        'Expected Delivery',
                        dc.expectedDeliveryAt != null
                            ? DateFormat('dd MMM yyyy, hh:mm a')
                                .format(dc.expectedDeliveryAt!.toLocal())
                            : 'N/A',
                      ),
                      if (dc.transportDetails != null &&
                          dc.transportDetails!.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          dc.transportDetails!,
                          style: TextStyle(color: Colors.grey[700]),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Items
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
                      if (dc.items.isEmpty)
                        Text(
                          'No items found for this DC',
                          style: TextStyle(color: Colors.grey[700]),
                        )
                      else
                        ...dc.items.map((item) {
                          final name = item.item?.name ?? 'Item';
                          final unit = item.item?.unit ?? '';
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.inventory_2),
                            title: Text(name),
                            subtitle: Text('Item ID: ${item.itemId}'),
                            trailing: Text(
                              unit.isEmpty
                                  ? item.quantity.toStringAsFixed(2)
                                  : '${item.quantity.toStringAsFixed(2)} $unit',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (dc.notes != null)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Notes',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const Divider(),
                        Text(dc.notes!),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
        loading: () => const LoadingWidget(),
        error: (error, stack) => Center(child: Text('Error: $error')),
      ),
    );
  }

  void _markAsDelivered(BuildContext context, WidgetRef ref, {String? poId}) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Confirm Delivery'),
          content: const Text('Mark this delivery challan as delivered?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(context);
                final success = await ref
                    .read(ordersStateProvider.notifier)
                    .markDCDelivered(dcId);
                
                if (success && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Delivery confirmed!'),
                      backgroundColor: Colors.green,
                    ),
                  );
                  ref.invalidate(dcDetailProvider(dcId));
                  ref.invalidate(dcListProvider);
                  if (poId != null) {
                    ref.invalidate(poDetailProvider(poId));
                  }
                } else if (context.mounted) {
                  final error = ref.read(ordersStateProvider).error ?? 'Failed to confirm delivery';
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(error), backgroundColor: Colors.red),
                  );
                }
              },
              child: const Text('Confirm'),
            ),
          ],
        );
      },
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
          Text(value),
        ],
      ),
    );
  }
}
