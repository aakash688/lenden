import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../payments/presentation/providers/payment_provider.dart';
import '../../../payments/data/payments_repository.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../../shared/models/payment_model.dart';

/// Vendor hub: today, calendar, unscheduled collections.
class CollectionScreen extends ConsumerStatefulWidget {
  const CollectionScreen({super.key});

  @override
  ConsumerState<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends ConsumerState<CollectionScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  DateTime _calendarDay = DateTime.now();
  DateTimeRange? _filterRange;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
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
        title: const Text('Collection'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Today'),
            Tab(text: 'Calendar'),
            Tab(text: 'Unscheduled'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.date_range),
            tooltip: 'Filter range',
            onPressed: () async {
              final now = DateTime.now();
              final range = await showDateRangePicker(
                context: context,
                firstDate: DateTime(now.year - 1),
                lastDate: DateTime(now.year + 2),
                initialDateRange: _filterRange ??
                    DateTimeRange(
                      start: DateTime(now.year, now.month, 1),
                      end: now,
                    ),
              );
              if (range != null) {
                setState(() => _filterRange = range);
              }
            },
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _TodayTab(filterRange: _filterRange),
          _CalendarTab(
            selectedDay: _calendarDay,
            onDaySelected: (d) => setState(() => _calendarDay = d),
          ),
          const _UnscheduledTab(),
        ],
      ),
    );
  }
}

class _TodayTab extends ConsumerWidget {
  final DateTimeRange? filterRange;

  const _TodayTab({this.filterRange});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(todayCollectionSchedulesProvider);

    return async.when(
      data: (rows) {
        final filtered = filterRange == null
            ? rows
            : rows.where((r) {
                final sd = DateTime.tryParse(r['scheduled_date'] as String? ?? '');
                if (sd == null) return false;
                final d = DateTime(sd.year, sd.month, sd.day);
                return !d.isBefore(filterRange!.start) && !d.isAfter(filterRange!.end);
              }).toList();

        if (filtered.isEmpty) {
          return const Center(child: Text('No collections scheduled for today'));
        }
        final now = DateTime.now();
        final endOfDay = DateTime(now.year, now.month, now.day, 23, 59);

        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: filtered.length,
          itemBuilder: (context, index) {
            final row = filtered[index];
            final buyer = row['buyer'] as Map<String, dynamic>?;
            final name = buyer != null
                ? ((buyer['business_name'] as String?)?.isNotEmpty == true
                    ? buyer['business_name'] as String
                    : (buyer['owner_name'] as String?) ?? 'Customer')
                : 'Customer';
            final amt = row['amount'];
            final status = row['status'] as String? ?? '';
            final showEod =
                now.isBefore(endOfDay) && status != 'completed' && status != 'missed';

            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(name),
                subtitle: Text(
                  '${amt != null ? '₹${(amt as num).toStringAsFixed(2)} • ' : ''}${status.toUpperCase()}',
                ),
                trailing: showEod
                    ? Tooltip(
                        message: 'Follow up if not received by end of day',
                        child: Icon(Icons.warning_amber, color: Colors.orange[800]),
                      )
                    : null,
              ),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
    );
  }
}

class _CalendarTab extends ConsumerWidget {
  final DateTime selectedDay;
  final ValueChanged<DateTime> onDaySelected;

  const _CalendarTab({
    required this.selectedDay,
    required this.onDaySelected,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = DateTime(selectedDay.year, selectedDay.month, selectedDay.day);
    final async = ref.watch(collectionSchedulesForDateProvider(day));

    return Column(
      children: [
        CalendarDatePicker(
          initialDate: selectedDay,
          firstDate: DateTime(DateTime.now().year - 1),
          lastDate: DateTime(DateTime.now().year + 2),
          onDateChanged: onDaySelected,
        ),
        const Divider(),
        Expanded(
          child: async.when(
            data: (rows) {
              if (rows.isEmpty) {
                return const Center(child: Text('Nothing scheduled on this day'));
              }
              return ListView.builder(
                padding: const EdgeInsets.all(8),
                itemCount: rows.length,
                itemBuilder: (context, index) {
                  final row = rows[index];
                  final buyer = row['buyer'] as Map<String, dynamic>?;
                  final name = buyer != null
                      ? ((buyer['business_name'] as String?)?.isNotEmpty == true
                          ? buyer['business_name'] as String
                          : (buyer['owner_name'] as String?) ?? 'Customer')
                      : 'Customer';
                  final amt = row['amount'];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        title: Text(name),
                        subtitle: Text(
                          amt != null ? '₹${(amt as num).toStringAsFixed(2)}' : '—',
                        ),
                      ),
                    ),
                  );
                },
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error: $e')),
          ),
        ),
      ],
    );
  }
}

class _UnscheduledTab extends ConsumerWidget {
  const _UnscheduledTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(unscheduledOutstandingProvider);

    return async.when(
      data: (rows) {
        if (rows.isEmpty) {
          return const Center(child: Text('No unscheduled outstanding balances'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: rows.length,
          itemBuilder: (context, index) {
            final row = rows[index];
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(row.displayName),
                subtitle: Text('Balance: ₹${row.balance.toStringAsFixed(2)}'),
                trailing: TextButton(
                  onPressed: () => _showScheduleDialog(context, ref, row),
                  child: const Text('Schedule'),
                ),
              ),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
    );
  }

  Future<void> _showScheduleDialog(
    BuildContext context,
    WidgetRef ref,
    CustomerPaymentSummary row,
  ) async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime(DateTime.now().year + 2),
    );
    if (date == null || !context.mounted) return;

    final me = ref.read(authStateProvider).user;
    if (me == null) return;

    final repo = PaymentsRepository(supabase);
    await repo.upsertPaymentSchedule(
      vendorId: me.id,
      buyerId: row.counterpartyId,
      scheduledDate: date,
      amount: row.balance > 0 ? row.balance : null,
    );

    if (context.mounted) {
      ref.invalidate(unscheduledOutstandingProvider);
      ref.invalidate(todayCollectionSchedulesProvider);
      ref.invalidate(customerPaymentSummariesProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Scheduled for ${DateFormat('dd MMM yyyy').format(date)}'),
        ),
      );
    }
  }
}
