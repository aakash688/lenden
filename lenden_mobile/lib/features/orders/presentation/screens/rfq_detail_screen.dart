import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../shared/widgets/loading_widget.dart';
import '../../../../../shared/models/user_model.dart';
import '../providers/orders_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import 'create_quote_screen.dart';

/// RFQ detail screen
class RfqDetailScreen extends ConsumerWidget {
  final String rfqId;

  const RfqDetailScreen({super.key, required this.rfqId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rfqAsync = ref.watch(rfqDetailProvider(rfqId));
    final currentUser = ref.watch(authStateProvider).user;
    final isVendor = currentUser?.role == UserRole.vendor;

    return Scaffold(
      appBar: AppBar(
        title: const Text('RFQ Details'),
      ),
      floatingActionButton: rfqAsync.when(
        data: (rfq) {
          // Show "Create Quote" button only for vendors and if RFQ status is pending/quoted
          if (isVendor && 
              (rfq.status.value == 'pending' || rfq.status.value == 'quoted') &&
              rfq.items.isNotEmpty) {
            return FloatingActionButton.extended(
              heroTag: 'create_quote_fab',
              onPressed: () async {
                final result = await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CreateQuoteScreen(rfqId: rfqId),
                  ),
                );
                
                // Refresh RFQ if quote was created successfully
                if (result == true) {
                  ref.invalidate(rfqDetailProvider(rfqId));
                }
              },
              icon: const Icon(Icons.request_quote),
              label: const Text('Create Quote'),
              backgroundColor: Colors.green,
            );
          }
          return null;
        },
        loading: () => null,
        error: (_, __) => null,
      ),
      body: rfqAsync.when(
        data: (rfq) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _InfoCard(
                title: 'RFQ Information',
                children: [
                  _InfoRow('RFQ Number', rfq.rfqNumber),
                  _InfoRow('Status', rfq.status.value.toUpperCase()),
                  _InfoRow('Created', rfq.createdAt.toString().split('.')[0]),
                ],
              ),
              const SizedBox(height: 16),
              _InfoCard(
                title: 'Vendor',
                children: [
                  _InfoRow('Business', rfq.vendor?.businessName ?? 'Unknown'),
                  _InfoRow('Contact', rfq.vendor?.ownerName ?? 'N/A'),
                  _InfoRow('Phone', rfq.vendor?.phone ?? 'N/A'),
                ],
              ),
              const SizedBox(height: 16),
              _InfoCard(
                title: 'Items (${rfq.items.length})',
                children: rfq.items.map((item) {
                  return ListTile(
                    leading: const Icon(Icons.inventory_2),
                    title: Text(item.item?.name ?? 'Item'),
                    subtitle: Text('Quantity: ${item.quantity}'),
                    trailing: item.notes != null
                        ? const Icon(Icons.note, size: 16)
                        : null,
                  );
                }).toList(),
              ),
              if (rfq.notes != null) ...[
                const SizedBox(height: 16),
                _InfoCard(
                  title: 'Notes',
                  children: [
                    Text(rfq.notes!),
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
