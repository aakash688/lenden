import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/models/item_model.dart';
import '../../../../shared/widgets/loading_states.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/stock_repository.dart';

/// Provider for low stock items
final lowStockItemsProvider = FutureProvider.autoDispose<List<ItemModel>>((ref) async {
  final stockRepo = ref.read(stockRepositoryProvider);
  final user = ref.read(authStateProvider).user;
  
  if (user == null) throw Exception('User not authenticated');
  
  return await stockRepo.getLowStockItems(user.id);
});

/// Low Stock Alerts Screen
class LowStockScreen extends ConsumerWidget {
  const LowStockScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lowStockAsync = ref.watch(lowStockItemsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Low Stock Alerts'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(lowStockItemsProvider);
            },
          ),
        ],
      ),
      body: lowStockAsync.when(
        data: (items) {
          if (items.isEmpty) {
            return EmptyStateWidget(
              icon: Icons.check_circle,
              title: 'All Good!',
              message: 'All items are adequately stocked',
              action: ElevatedButton.icon(
                onPressed: () => ref.invalidate(lowStockItemsProvider),
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh'),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(lowStockItemsProvider);
            },
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                final currentStock = item.stockQuantity ?? 0;
                final threshold = item.lowStockThreshold ?? 10;
                final reorderQty = item.reorderQuantity ?? threshold * 2;
                final stockLevel = currentStock / threshold;

                // Determine alert level
                Color alertColor;
                String alertText;
                if (currentStock == 0) {
                  alertColor = Colors.red;
                  alertText = 'OUT OF STOCK';
                } else if (stockLevel < 0.5) {
                  alertColor = Colors.deepOrange;
                  alertText = 'CRITICAL';
                } else {
                  alertColor = Colors.orange;
                  alertText = 'LOW';
                }

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ExpansionTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: alertColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.warning,
                        color: alertColor,
                        size: 28,
                      ),
                    ),
                    title: Text(
                      item.name,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        Text('Current: $currentStock ${item.unit}'),
                        const SizedBox(height: 2),
                        Text('Threshold: $threshold ${item.unit}'),
                      ],
                    ),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: alertColor,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        alertText,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Stock level indicator
                            Row(
                              children: [
                                Expanded(
                                  child: LinearProgressIndicator(
                                    value: stockLevel.clamp(0.0, 1.0),
                                    backgroundColor: Colors.grey.shade300,
                                    valueColor: AlwaysStoppedAnimation(alertColor),
                                    minHeight: 8,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  '${(stockLevel * 100).toStringAsFixed(0)}%',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: alertColor,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            
                            // Reorder suggestion
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade50,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.blue.shade200),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.lightbulb, color: Colors.blue.shade700),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Reorder Suggestion',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Order $reorderQty ${item.unit} to reach optimal stock level',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            
                            // Actions
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () {
                                      // TODO: Navigate to item detail
                                    },
                                    icon: const Icon(Icons.visibility),
                                    label: const Text('View Item'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: () {
                                      // TODO: Create purchase order
                                    },
                                    icon: const Icon(Icons.add_shopping_cart),
                                    label: const Text('Reorder'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        },
        loading: () => LoadingStates.shimmerList(),
        error: (error, stack) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text('Error: $error'),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () => ref.invalidate(lowStockItemsProvider),
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
