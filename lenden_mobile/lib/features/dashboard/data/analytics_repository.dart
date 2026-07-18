import 'package:supabase_flutter/supabase_flutter.dart';

/// Model for dashboard stats
class DashboardStats {
  final double totalSales;
  final int pendingQuotes;
  final double outstanding;
  final int activeCustomers;
  final int lowStockItems;
  final int pendingApprovals;
  final int overdueInvoices;

  DashboardStats({
    required this.totalSales,
    required this.pendingQuotes,
    required this.outstanding,
    required this.activeCustomers,
    required this.lowStockItems,
    required this.pendingApprovals,
    required this.overdueInvoices,
  });
}

/// Model for sales data point
class SalesDataPoint {
  final DateTime date;
  final double amount;

  SalesDataPoint({required this.date, required this.amount});
}

/// Model for top customer
class TopCustomer {
  final String id;
  final String name;
  final String? photoUrl;
  final double totalPurchases;
  final int orderCount;

  TopCustomer({
    required this.id,
    required this.name,
    this.photoUrl,
    required this.totalPurchases,
    required this.orderCount,
  });
}

/// Repository for dashboard analytics
class AnalyticsRepository {
  final SupabaseClient _supabase;

  AnalyticsRepository(this._supabase);

  /// Get dashboard summary stats
  Future<DashboardStats> getDashboardStats(String userId, bool isVendor) async {
    try {
      print('📊 Fetching dashboard stats...');

      // Total Sales (for vendors) or Total Purchases (for buyers)
      final invoicesQuery = await _supabase
          .from('invoices')
          .select('total_amount')
          .eq(isVendor ? 'vendor_id' : 'buyer_id', userId);

      final totalSales = invoicesQuery.fold<double>(
        0,
        (sum, inv) => sum + ((inv['total_amount'] as num?)?.toDouble() ?? 0),
      );

      // Pending Quotes
      final pendingQuotesResponse = await _supabase
          .from('quotes')
          .select('*')
          .eq(isVendor ? 'vendor_id' : 'buyer_id', userId)
          .eq('status', 'pending');

      final pendingQuotes = (pendingQuotesResponse as List).length;

      // Outstanding Balance (for vendors)
      final outstandingQuery = await _supabase
          .from('invoices')
          .select('total_amount, paid_amount')
          .eq('vendor_id', userId)
          .neq('status', 'paid');

      final outstanding = outstandingQuery.fold<double>(
        0,
        (sum, inv) {
          final total = (inv['total_amount'] as num?)?.toDouble() ?? 0;
          final paid = (inv['paid_amount'] as num?)?.toDouble() ?? 0;
          return sum + (total - paid);
        },
      );

      // Active Customers (for vendors)
      final activeCustomersResponse = await _supabase
          .from('purchase_orders')
          .select('buyer_id')
          .eq('vendor_id', userId)
          .gte('created_at', DateTime.now().subtract(const Duration(days: 30)).toIso8601String());

      final activeCustomers = (activeCustomersResponse as List).length;

      // Low Stock Items (for vendors)
      final lowStockResponse = await _supabase
          .from('items')
          .select('*')
          .eq('vendor_id', userId)
          .eq('track_stock', true);

      final lowStockItems = (lowStockResponse as List).length;

      // Pending Approvals (quotes needing action)
      final pendingApprovals = pendingQuotes; // Same as pending quotes

      // Overdue Invoices
      final overdueResponse = await _supabase
          .from('invoices')
          .select('*')
          .eq('vendor_id', userId)
          .lt('due_date', DateTime.now().toIso8601String())
          .neq('status', 'paid');

      final overdueInvoices = (overdueResponse as List).length;

      print('✅ Dashboard stats fetched');

      return DashboardStats(
        totalSales: totalSales,
        pendingQuotes: pendingQuotes,
        outstanding: outstanding,
        activeCustomers: activeCustomers,
        lowStockItems: lowStockItems,
        pendingApprovals: pendingApprovals,
        overdueInvoices: overdueInvoices,
      );
    } catch (e) {
      print('❌ Error fetching dashboard stats: $e');
      throw Exception('Failed to fetch dashboard stats: $e');
    }
  }

  /// Get sales data for chart (last 30 days)
  Future<List<SalesDataPoint>> getSalesData(String userId, {int days = 30}) async {
    try {
      print('📈 Fetching sales data...');

      final startDate = DateTime.now().subtract(Duration(days: days));

      final invoices = await _supabase
          .from('invoices')
          .select('total_amount, created_at')
          .eq('vendor_id', userId)
          .gte('created_at', startDate.toIso8601String())
          .order('created_at');

      final dataPoints = <SalesDataPoint>[];
      for (final inv in invoices) {
        final date = DateTime.parse(inv['created_at'] as String);
        final amount = (inv['total_amount'] as num?)?.toDouble() ?? 0;
        dataPoints.add(SalesDataPoint(date: date, amount: amount));
      }

      print('✅ Sales data fetched: ${dataPoints.length} points');
      return dataPoints;
    } catch (e) {
      print('❌ Error fetching sales data: $e');
      throw Exception('Failed to fetch sales data: $e');
    }
  }

  /// Get top customers (for vendors)
  Future<List<TopCustomer>> getTopCustomers(String vendorId, {int limit = 5}) async {
    try {
      print('👥 Fetching top customers...');

      // Get purchase orders with buyer info and aggregate
      final result = await _supabase
          .from('purchase_orders')
          .select('buyer_id, total_amount, buyer:users!purchase_orders_buyer_id_fkey(id, display_name, photo_url)')
          .eq('vendor_id', vendorId)
          .limit(100);

      // Group by buyer and calculate totals
      final Map<String, TopCustomer> customerMap = {};

      for (final po in result) {
        final buyerId = po['buyer_id'] as String?;
        if (buyerId == null) continue;

        final buyer = po['buyer'];
        final amount = (po['total_amount'] as num?)?.toDouble() ?? 0;

        if (customerMap.containsKey(buyerId)) {
          final existing = customerMap[buyerId]!;
          customerMap[buyerId] = TopCustomer(
            id: existing.id,
            name: existing.name,
            photoUrl: existing.photoUrl,
            totalPurchases: existing.totalPurchases + amount,
            orderCount: existing.orderCount + 1,
          );
        } else {
          customerMap[buyerId] = TopCustomer(
            id: buyerId,
            name: buyer['display_name'] as String? ?? 'Unknown',
            photoUrl: buyer['photo_url'] as String?,
            totalPurchases: amount,
            orderCount: 1,
          );
        }
      }

      // Sort by total purchases and take top N
      final topCustomers = customerMap.values.toList()
        ..sort((a, b) => b.totalPurchases.compareTo(a.totalPurchases));

      final limited = topCustomers.take(limit).toList();

      print('✅ Top customers fetched: ${limited.length}');
      return limited;
    } catch (e) {
      print('❌ Error fetching top customers: $e');
      throw Exception('Failed to fetch top customers: $e');
    }
  }
}
