import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../shared/widgets/empty_state_widget.dart';
import '../../../../../shared/widgets/loading_widget.dart';
import '../../../../../shared/models/delivery_challan_model.dart';
import '../providers/orders_provider.dart';
import 'dc_detail_screen.dart';
import 'create_dc_screen.dart';

/// Delivery Challans list screen
class DCListScreen extends ConsumerWidget {
  const DCListScreen({super.key});

  String _getStatusDisplay(DCStatus status) {
    switch (status) {
      case DCStatus.pending:
        return 'PENDING';
      case DCStatus.inTransit:
        return 'IN TRANSIT';
      case DCStatus.delivered:
        return 'DELIVERED';
      case DCStatus.cancelled:
        return 'CANCELLED';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dcsAsync = ref.watch(dcListProvider);

    return Scaffold(
      body: dcsAsync.when(
        data: (dcs) {
          if (dcs.isEmpty) {
            return const EmptyStateWidget(
              icon: Icons.local_shipping,
              title: 'No delivery challans yet',
              subtitle: 'Create delivery challans for dispatched orders',
            );
          }

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(dcListProvider);
            },
            child: ListView.builder(
              itemCount: dcs.length,
              itemBuilder: (context, index) {
                final dc = dcs[index];
                
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.purple,
                      child: const Icon(Icons.local_shipping, color: Colors.white),
                    ),
                    title: Text(
                      dc.dcNumber,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(_getStatusDisplay(dc.status)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => DCDetailScreen(dcId: dc.id),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          );
        },
        loading: () => const LoadingWidget(message: 'Loading DCs...'),
        error: (error, stack) => Center(
          child: Text('Error: $error'),
        ),
      ),
    );
  }
}
