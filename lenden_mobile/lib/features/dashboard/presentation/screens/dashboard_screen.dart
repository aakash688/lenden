import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../collection/presentation/screens/collection_screen.dart';
import '../../../payments/data/payments_repository.dart';
import '../../../payments/presentation/providers/payment_provider.dart';
import '../../data/analytics_repository.dart';
import '../widgets/sales_chart.dart';

/// Provider for analytics repository
final analyticsRepositoryProvider = Provider<AnalyticsRepository>((ref) {
  return AnalyticsRepository(supabase);
});

/// Provider for dashboard stats
final dashboardStatsProvider = FutureProvider.autoDispose<DashboardStats>((ref) async {
  final user = ref.watch(authStateProvider).user;
  if (user == null) throw Exception('User not authenticated');

  final repository = ref.watch(analyticsRepositoryProvider);
  return repository.getDashboardStats(user.id, user.isVendor);
});

/// Provider for sales data
final salesDataProvider = FutureProvider.autoDispose<List<SalesDataPoint>>((ref) async {
  final user = ref.watch(authStateProvider).user;
  if (user == null) throw Exception('User not authenticated');

  final repository = ref.watch(analyticsRepositoryProvider);
  return repository.getSalesData(user.id, days: 30);
});

/// Provider for top customers
final topCustomersProvider = FutureProvider.autoDispose<List<TopCustomer>>((ref) async {
  final user = ref.watch(authStateProvider).user;
  if (user == null || !user.isVendor) return [];

  final repository = ref.watch(analyticsRepositoryProvider);
  return repository.getTopCustomers(user.id, limit: 5);
});

/// Dashboard screen with stats, charts, and quick actions
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).user;
    final statsAsync = ref.watch(dashboardStatsProvider);
    final salesDataAsync = ref.watch(salesDataProvider);
    final topCustomersAsync = ref.watch(topCustomersProvider);
    final isVendor = user?.isVendor ?? false;
    final collectionStatsAsync =
        isVendor ? ref.watch(vendorCollectionPeriodStatsProvider) : null;
    final todaySchedulesAsync =
        isVendor ? ref.watch(todayCollectionSchedulesProvider) : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(dashboardStatsProvider);
              ref.invalidate(salesDataProvider);
              ref.invalidate(topCustomersProvider);
              if (isVendor) {
                ref.invalidate(vendorCollectionPeriodStatsProvider);
                ref.invalidate(todayCollectionSchedulesProvider);
              }
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(dashboardStatsProvider);
          ref.invalidate(salesDataProvider);
          ref.invalidate(topCustomersProvider);
          if (isVendor) {
            ref.invalidate(vendorCollectionPeriodStatsProvider);
            ref.invalidate(todayCollectionSchedulesProvider);
          }
        },
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Greeting
              Text(
                'Hello, ${user?.displayName ?? "User"}!',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                isVendor
                    ? 'Business overview and today’s collections'
                    : 'Here\'s your business overview',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.grey[600],
                    ),
              ),
              const SizedBox(height: 24),

              if (isVendor) ...[
                _buildVendorEodBanner(context, todaySchedulesAsync),
                const SizedBox(height: 12),
                _buildVendorCollectionStats(context, collectionStatsAsync),
                const SizedBox(height: 16),
                _buildVendorTodaySchedules(
                  context,
                  todaySchedulesAsync,
                ),
                const SizedBox(height: 24),
              ],

              // Summary Cards
              statsAsync.when(
                data: (stats) => _buildSummaryCards(context, stats, user?.isVendor ?? false),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, stack) => Center(
                  child: Text('Error: $error', style: const TextStyle(color: Colors.red)),
                ),
              ),

              const SizedBox(height: 24),

              // Sales Chart
              salesDataAsync.when(
                data: (salesData) => SalesChart(dataPoints: salesData),
                loading: () => const Card(
                  child: SizedBox(
                    height: 250,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
                error: (error, stack) => Card(
                  child: Container(
                    height: 250,
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: Text('Error loading chart: $error'),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // Quick Actions
              _buildQuickActions(context, ref, statsAsync.value),

              const SizedBox(height: 24),

              // Top Customers (Vendors only)
              if (user?.isVendor ?? false) ...[
                Text(
                  'Top Customers',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 12),
                topCustomersAsync.when(
                  data: (customers) => _buildTopCustomersList(context, customers),
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (error, stack) => Center(
                    child: Text('Error: $error'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryCards(BuildContext context, DashboardStats stats, bool isVendor) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 16,
      mainAxisSpacing: 16,
      childAspectRatio: 1.5,
      children: [
        _buildStatCard(
          context,
          title: isVendor ? 'Total Sales' : 'Total Purchases',
          value: '₹${NumberFormat('#,##,###').format(stats.totalSales)}',
          icon: Icons.trending_up,
          color: Colors.green,
        ),
        _buildStatCard(
          context,
          title: 'Pending Quotes',
          value: stats.pendingQuotes.toString(),
          icon: Icons.description,
          color: Colors.orange,
        ),
        if (isVendor)
          _buildStatCard(
            context,
            title: 'Pending collection',
            value: '₹${NumberFormat('#,##,###').format(stats.outstanding)}',
            icon: Icons.account_balance_wallet,
            color: Colors.red,
          ),
        _buildStatCard(
          context,
          title: isVendor ? 'Active Customers' : 'Active Vendors',
          value: stats.activeCustomers.toString(),
          icon: Icons.people,
          color: Colors.blue,
        ),
      ],
    );
  }

  Widget _buildStatCard(
    BuildContext context, {
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[600],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(icon, size: 20, color: color.withOpacity(0.7)),
              ],
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: color,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActions(BuildContext context, WidgetRef ref, DashboardStats? stats) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quick Actions',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            if (stats != null && stats.lowStockItems > 0)
              _buildActionChip(
                context,
                label: 'Low Stock (${stats.lowStockItems})',
                icon: Icons.inventory_2,
                color: Colors.red,
                onTap: () {
                  Navigator.pushNamed(context, '/low-stock');
                },
              ),
            if (stats != null && stats.pendingApprovals > 0)
              _buildActionChip(
                context,
                label: 'Pending Approvals (${stats.pendingApprovals})',
                icon: Icons.pending_actions,
                color: Colors.orange,
                onTap: () {
                  // Navigate to quotes screen
                },
              ),
            if (stats != null && stats.overdueInvoices > 0)
              _buildActionChip(
                context,
                label: 'Overdue Invoices (${stats.overdueInvoices})',
                icon: Icons.warning,
                color: Colors.red,
                onTap: () {
                  // Navigate to invoices screen
                },
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildActionChip(
    BuildContext context, {
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return ActionChip(
      avatar: Icon(icon, size: 18, color: color),
      label: Text(label),
      onPressed: onTap,
      backgroundColor: color.withOpacity(0.1),
      side: BorderSide(color: color.withOpacity(0.3)),
    );
  }

  Widget _buildTopCustomersList(BuildContext context, List<TopCustomer> customers) {
    if (customers.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Center(
            child: Text('No customer data available yet'),
          ),
        ),
      );
    }

    return Card(
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: customers.length,
        separatorBuilder: (context, index) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final customer = customers[index];
          return ListTile(
            leading: CircleAvatar(
              backgroundImage: customer.photoUrl != null
                  ? NetworkImage(customer.photoUrl!)
                  : null,
              child: customer.photoUrl == null
                  ? Text(customer.name[0].toUpperCase())
                  : null,
            ),
            title: Text(customer.name),
            subtitle: Text('${customer.orderCount} orders'),
            trailing: Text(
              '₹${NumberFormat('#,##,###').format(customer.totalPurchases)}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.green,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildVendorEodBanner(
    BuildContext context,
    AsyncValue<List<Map<String, dynamic>>>? async,
  ) {
    if (async == null) return const SizedBox.shrink();
    return async.when(
      data: (rows) {
        final now = DateTime.now();
        final endOfDay = DateTime(now.year, now.month, now.day, 23, 59);
        if (!now.isBefore(endOfDay)) return const SizedBox.shrink();
        final needsFollowUp = rows.any((r) {
          final s = r['status'] as String? ?? '';
          return s != 'completed';
        });
        if (rows.isEmpty || !needsFollowUp) return const SizedBox.shrink();
        return Card(
          color: Colors.orange.shade50,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(Icons.warning_amber, color: Colors.orange.shade800),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Follow up today’s scheduled collections before end of day if payment is not received.',
                    style: TextStyle(color: Colors.orange.shade900),
                  ),
                ),
              ],
            ),
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
    );
  }

  Widget _buildVendorCollectionStats(
    BuildContext context,
    AsyncValue<VendorCollectionPeriodStats>? async,
  ) {
    if (async == null) return const SizedBox.shrink();
    return async.when(
      data: (s) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Scheduled collections',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 0.72,
              children: [
                _buildStatCard(
                  context,
                  title: 'Today',
                  value:
                      '${s.todayScheduledCount}\n₹${NumberFormat('#,##,###').format(s.todayScheduledAmount)}',
                  icon: Icons.today,
                  color: Colors.teal,
                ),
                _buildStatCard(
                  context,
                  title: 'Week',
                  value:
                      '${s.weekScheduledCount}\n₹${NumberFormat('#,##,###').format(s.weekScheduledAmount)}',
                  icon: Icons.date_range,
                  color: Colors.indigo,
                ),
                _buildStatCard(
                  context,
                  title: 'Month',
                  value:
                      '${s.monthScheduledCount}\n₹${NumberFormat('#,##,###').format(s.monthScheduledAmount)}',
                  icon: Icons.calendar_month,
                  color: Colors.deepPurple,
                ),
              ],
            ),
          ],
        );
      },
      loading: () => const Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (e, _) => Text('Collection stats: $e'),
    );
  }

  Widget _buildVendorTodaySchedules(
    BuildContext context,
    AsyncValue<List<Map<String, dynamic>>>? async,
  ) {
    if (async == null) return const SizedBox.shrink();
    return async.when(
      data: (rows) {
        if (rows.isEmpty) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Today’s scheduled payments',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 8),
                  const Text('Nothing scheduled for today.'),
                ],
              ),
            ),
          );
        }
        final preview = rows.length > 5 ? rows.sublist(0, 5) : rows;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Today’s scheduled payments',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 8),
                ...preview.map((row) {
                  final buyer = row['buyer'] as Map<String, dynamic>?;
                  final name = buyer != null
                      ? ((buyer['business_name'] as String?)?.isNotEmpty == true
                          ? buyer['business_name'] as String
                          : (buyer['owner_name'] as String?) ?? 'Customer')
                      : 'Customer';
                  final amt = row['amount'];
                  final status = row['status'] as String? ?? '';
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(name),
                    subtitle: Text(
                      '${amt != null ? '₹${(amt as num).toStringAsFixed(2)} • ' : ''}${status.toUpperCase()}',
                    ),
                  );
                }),
                if (rows.length > 5)
                  Text(
                    '+ ${rows.length - 5} more',
                    style: TextStyle(color: Colors.grey[600], fontSize: 12),
                  ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CollectionScreen(),
                        ),
                      );
                    },
                    child: const Text('Open Collection'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (e, _) => Text('Schedules: $e'),
    );
  }
}
