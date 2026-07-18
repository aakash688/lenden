import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:csv/csv.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

/// Reports screen for generating and exporting various reports
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  DateTimeRange? _dateRange;
  bool _isLoading = false;

  Future<void> _selectDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: _dateRange ?? DateTimeRange(
        start: DateTime.now().subtract(const Duration(days: 30)),
        end: DateTime.now(),
      ),
    );

    if (picked != null) {
      setState(() {
        _dateRange = picked;
      });
    }
  }

  Future<void> _generateSalesReport() async {
    if (_dateRange == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a date range')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final user = ref.read(authStateProvider).user;
      if (user == null) throw Exception('Not authenticated');

      // Fetch invoices
      final invoices = await supabase
          .from('invoices')
          .select('*, buyer:users!invoices_buyer_id_fkey(display_name)')
          .eq('vendor_id', user.id)
          .gte('created_at', _dateRange!.start.toIso8601String())
          .lte('created_at', _dateRange!.end.toIso8601String())
          .order('created_at');

      // Convert to CSV
      List<List<dynamic>> rows = [
        ['Date', 'Invoice No', 'Buyer', 'Total', 'Paid', 'Balance', 'Status'],
      ];

      for (final inv in invoices) {
        rows.add([
          DateFormat('dd-MM-yyyy').format(DateTime.parse(inv['created_at'])),
          inv['invoice_number'] ?? '',
          inv['buyer']?['display_name'] ?? 'Unknown',
          inv['total_amount'] ?? 0,
          inv['paid_amount'] ?? 0,
          (inv['total_amount'] ?? 0) - (inv['paid_amount'] ?? 0),
          inv['status'] ?? '',
        ]);
      }

      final csv = const ListToCsvConverter().convert(rows);
      await _saveAndShareCSV(csv, 'sales_report_${DateFormat('yyyyMMdd').format(DateTime.now())}.csv');

    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _generatePurchaseReport() async {
    if (_dateRange == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a date range')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final user = ref.read(authStateProvider).user;
      if (user == null) throw Exception('Not authenticated');

      // Fetch purchase orders
      final pos = await supabase
          .from('purchase_orders')
          .select('*, vendor:users!purchase_orders_vendor_id_fkey(display_name)')
          .eq('buyer_id', user.id)
          .gte('created_at', _dateRange!.start.toIso8601String())
          .lte('created_at', _dateRange!.end.toIso8601String())
          .order('created_at');

      // Convert to CSV
      List<List<dynamic>> rows = [
        ['Date', 'PO No', 'Vendor', 'Total', 'Status'],
      ];

      for (final po in pos) {
        rows.add([
          DateFormat('dd-MM-yyyy').format(DateTime.parse(po['created_at'])),
          po['po_number'] ?? '',
          po['vendor']?['display_name'] ?? 'Unknown',
          po['total_amount'] ?? 0,
          po['status'] ?? '',
        ]);
      }

      final csv = const ListToCsvConverter().convert(rows);
      await _saveAndShareCSV(csv, 'purchase_report_${DateFormat('yyyyMMdd').format(DateTime.now())}.csv');

    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _generateOutstandingReport() async {
    setState(() => _isLoading = true);

    try {
      final user = ref.read(authStateProvider).user;
      if (user == null) throw Exception('Not authenticated');

      // Fetch unpaid invoices
      final invoices = await supabase
          .from('invoices')
          .select('*, buyer:users!invoices_buyer_id_fkey(display_name, phone)')
          .eq('vendor_id', user.id)
          .neq('status', 'paid')
          .order('due_date');

      // Convert to CSV
      List<List<dynamic>> rows = [
        ['Invoice No', 'Buyer', 'Phone', 'Total', 'Paid', 'Balance', 'Due Date', 'Days Overdue'],
      ];

      final now = DateTime.now();
      for (final inv in invoices) {
        final dueDate = inv['due_date'] != null 
            ? DateTime.parse(inv['due_date']) 
            : DateTime.now();
        final daysOverdue = now.difference(dueDate).inDays;

        rows.add([
          inv['invoice_number'] ?? '',
          inv['buyer']?['display_name'] ?? 'Unknown',
          inv['buyer']?['phone'] ?? '',
          inv['total_amount'] ?? 0,
          inv['paid_amount'] ?? 0,
          (inv['total_amount'] ?? 0) - (inv['paid_amount'] ?? 0),
          DateFormat('dd-MM-yyyy').format(dueDate),
          daysOverdue > 0 ? daysOverdue : 0,
        ]);
      }

      final csv = const ListToCsvConverter().convert(rows);
      await _saveAndShareCSV(csv, 'outstanding_report_${DateFormat('yyyyMMdd').format(DateTime.now())}.csv');

    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _generateStockReport() async {
    setState(() => _isLoading = true);

    try {
      final user = ref.read(authStateProvider).user;
      if (user == null) throw Exception('Not authenticated');

      // Fetch items with stock info
      final items = await supabase
          .from('items')
          .select('*, category:categories(name)')
          .eq('vendor_id', user.id)
          .order('name');

      // Convert to CSV
      List<List<dynamic>> rows = [
        ['Item Name', 'SKU', 'Category', 'Current Stock', 'Low Stock Threshold', 'Unit', 'Price', 'Status'],
      ];

      for (final item in items) {
        final stockQty = (item['stock_quantity'] as num?)?.toDouble() ?? 0;
        final threshold = (item['low_stock_threshold'] as num?)?.toDouble() ?? 0;
        final status = stockQty <= threshold ? 'LOW STOCK' : 'OK';

        rows.add([
          item['name'] ?? '',
          item['sku'] ?? '',
          item['category']?['name'] ?? '',
          stockQty,
          threshold,
          item['unit'] ?? 'pcs',
          item['price'] ?? 0,
          status,
        ]);
      }

      final csv = const ListToCsvConverter().convert(rows);
      await _saveAndShareCSV(csv, 'stock_report_${DateFormat('yyyyMMdd').format(DateTime.now())}.csv');

    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _saveAndShareCSV(String csv, String filename) async {
    try {
      final directory = await getTemporaryDirectory();
      final path = '${directory.path}/$filename';
      final file = File(path);
      await file.writeAsString(csv);

      await Share.shareXFiles(
        [XFile(path)],
        subject: filename,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Report generated successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      throw Exception('Failed to save report: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).user;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Date Range Selector
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.date_range),
                      title: const Text('Date Range'),
                      subtitle: Text(
                        _dateRange == null
                            ? 'Select date range'
                            : '${DateFormat('dd MMM yyyy').format(_dateRange!.start)} - ${DateFormat('dd MMM yyyy').format(_dateRange!.end)}',
                      ),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                      onTap: _selectDateRange,
                    ),
                  ),

                  const SizedBox(height: 24),

                  Text(
                    'Generate Reports',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 12),

                  // Report Cards
                  if (user?.isVendor ?? false) ...[
                    _buildReportCard(
                      context,
                      title: 'Sales Report',
                      description: 'Detailed sales transactions',
                      icon: Icons.trending_up,
                      color: Colors.green,
                      onTap: _generateSalesReport,
                    ),
                    _buildReportCard(
                      context,
                      title: 'Outstanding Report',
                      description: 'Unpaid invoices and overdue amounts',
                      icon: Icons.account_balance_wallet,
                      color: Colors.red,
                      onTap: _generateOutstandingReport,
                    ),
                    _buildReportCard(
                      context,
                      title: 'Stock Report',
                      description: 'Current inventory levels',
                      icon: Icons.inventory,
                      color: Colors.purple,
                      onTap: _generateStockReport,
                    ),
                  ] else ...[
                    _buildReportCard(
                      context,
                      title: 'Purchase Report',
                      description: 'All purchase orders',
                      icon: Icons.shopping_cart,
                      color: Colors.blue,
                      onTap: _generatePurchaseReport,
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildReportCard(
    BuildContext context, {
    required String title,
    required String description,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withOpacity(0.2),
          child: Icon(icon, color: color),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(description),
        trailing: const Icon(Icons.download),
        onTap: onTap,
      ),
    );
  }
}
