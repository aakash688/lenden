import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../shared/widgets/empty_state_widget.dart';
import '../../../../../shared/widgets/loading_widget.dart';
import '../../../../../shared/widgets/status_chip.dart';
import '../providers/orders_provider.dart';
import 'po_detail_screen.dart';
import 'create_standalone_po_screen.dart';

/// Purchase Orders list screen
class POListScreen extends ConsumerWidget {
  const POListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final posAsync = ref.watch(poListProvider);

    return Scaffold(
      body: posAsync.when(
        data: (pos) {
          if (pos.isEmpty) {
            return const EmptyStateWidget(
              icon: Icons.description,
              title: 'No purchase orders yet',
              subtitle: 'Purchase orders will be generated from approved quotes',
            );
          }

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(poListProvider);
            },
            child: ListView.builder(
              itemCount: pos.length,
              itemBuilder: (context, index) {
                final po = pos[index];
                
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.blue,
                      child: const Icon(Icons.description, color: Colors.white),
                    ),
                    title: Text(
                      po.poNumber,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Vendor: ${po.vendor?.businessName ?? 'Unknown'}'),
                        const SizedBox(height: 4),
                        Text(
                          'Total: ₹${po.totalAmount.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.green,
                          ),
                        ),
                      ],
                    ),
                    trailing: StatusChip(status: po.status.value),
                    isThreeLine: true,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PODetailScreen(poId: po.id),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          );
        },
        loading: () => const LoadingWidget(message: 'Loading POs...'),
        error: (error, stack) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text('Error: $error'),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'new_po_fab',
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const CreateStandalonePOScreen(),
            ),
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('New PO'),
      ),
    );
  }
}
