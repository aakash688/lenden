import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'rfq_list_screen.dart';
import 'quote_list_screen.dart';
import 'po_list_screen.dart';
import 'dc_list_screen.dart';

/// Orders screen with tabs for RFQs, Quotes, POs, DCs
class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Orders'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(text: 'RFQs'),
            Tab(text: 'Quotes'),
            Tab(text: 'Purchase Orders'),
            Tab(text: 'Delivery'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          RfqListScreen(),
          QuoteListScreen(),
          POListScreen(),
          DCListScreen(),
        ],
      ),
    );
  }
}
