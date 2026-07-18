import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../shared/models/payment_model.dart';
import '../../../shared/models/invoice_model.dart';

/// Repository for payment operations
class PaymentsRepository {
  final SupabaseClient _supabase;

  PaymentsRepository(this._supabase);

  /// Record payment.
  ///
  /// [initialPaymentStatus] is typically `pending` (vendor-recorded) or
  /// `pending_vendor_confirmation` (buyer-recorded, awaiting vendor).
  Future<PaymentModel> recordPayment({
    required String buyerId,
    required String vendorId,
    required double amount,
    required List<Map<String, dynamic>> invoiceAllocations,
    String? paymentMode,
    String? referenceNumber,
    String? proofUrl,
    String? notes,
    String initialPaymentStatus = 'pending',
  }) async {
    final paymentId = const Uuid().v4();
    final paymentNumber = 'PAY-${DateTime.now().millisecondsSinceEpoch}';

    // Insert payment
    final paymentData = {
      'id': paymentId,
      'payment_number': paymentNumber,
      'buyer_id': buyerId,
      'vendor_id': vendorId,
      'amount': amount,
      'payment_mode': paymentMode,
      'reference_number': referenceNumber,
      'proof_url': proofUrl,
      'status': initialPaymentStatus,
      'notes': notes,
    };

    await _supabase.from('payments').insert(paymentData);

    // Insert payment-invoice mappings
    final mappings = invoiceAllocations.map((alloc) {
      return {
        'id': const Uuid().v4(),
        'payment_id': paymentId,
        'invoice_id': alloc['invoice_id'],
        'allocated_amount': alloc['allocated_amount'],
      };
    }).toList();

    await _supabase.from('payment_invoices').insert(mappings);

    return await getPaymentById(paymentId);
  }

  /// Confirm payment (vendor action).
  ///
  /// Invoice `paid_amount` / status updates are applied once by the Postgres
  /// trigger `update_invoice_on_payment` when status becomes `confirmed`.
  Future<void> confirmPayment(String paymentId) async {
    final now = DateTime.now().toIso8601String();

    await _supabase.from('payments').update({
      'status': 'confirmed',
      'confirmed_at': now,
    }).eq('id', paymentId);
  }

  /// Buyer marks an existing [pending] payment as submitted for vendor verification.
  Future<void> buyerMarkPendingVendorConfirmation(String paymentId) async {
    await _supabase.from('payments').update({
      'status': 'pending_vendor_confirmation',
    }).eq('id', paymentId).eq('status', 'pending');
  }

  /// Reject payment
  Future<void> rejectPayment(String paymentId, String reason) async {
    await _supabase.from('payments').update({
      'status': 'rejected',
      'notes': reason,
    }).eq('id', paymentId);
  }

  /// Get payment by ID
  Future<PaymentModel> getPaymentById(String paymentId) async {
    final response = await _supabase
        .from('payments')
        .select('''
          *,
          buyer:buyer_id(id, business_name, owner_name, phone),
          vendor:vendor_id(id, business_name, owner_name, phone),
          payment_invoices(
            id,
            payment_id,
            invoice_id,
            allocated_amount,
            invoice:invoice_id(id, invoice_number, total_amount, paid_amount, status)
          )
        ''')
        .eq('id', paymentId)
        .single();

    return PaymentModel.fromJson(response);
  }

  /// Get buyer payments
  Future<List<PaymentModel>> getBuyerPayments(String buyerId) async {
    final response = await _supabase
        .from('payments')
        .select('''
          *,
          buyer:buyer_id(id, business_name, owner_name, phone),
          vendor:vendor_id(id, business_name, owner_name, phone),
          payment_invoices(
            id,
            payment_id,
            invoice_id,
            allocated_amount,
            invoice:invoice_id(id, invoice_number, total_amount, paid_amount, status)
          )
        ''')
        .eq('buyer_id', buyerId)
        .order('created_at', ascending: false);

    return (response as List).map((json) => PaymentModel.fromJson(json as Map<String, dynamic>)).toList();
  }

  /// Get vendor payments
  Future<List<PaymentModel>> getVendorPayments(String vendorId) async {
    final response = await _supabase
        .from('payments')
        .select('''
          *,
          buyer:buyer_id(id, business_name, owner_name, phone),
          vendor:vendor_id(id, business_name, owner_name, phone),
          payment_invoices(
            id,
            payment_id,
            invoice_id,
            allocated_amount,
            invoice:invoice_id(id, invoice_number, total_amount, paid_amount, status)
          )
        ''')
        .eq('vendor_id', vendorId)
        .order('created_at', ascending: false);

    return (response as List).map((json) => PaymentModel.fromJson(json as Map<String, dynamic>)).toList();
  }

  /// Get outstanding invoices for buyer-vendor
  Future<List<InvoiceModel>> getOutstandingInvoices({
    required String buyerId,
    required String vendorId,
  }) async {
    final response = await _supabase
        .from('invoices')
        .select('*, invoice_items(*, item:item_id(*))')
        .eq('buyer_id', buyerId)
        .eq('vendor_id', vendorId)
        .inFilter('status', ['unpaid', 'partially_paid', 'overdue'])
        .order('created_at', ascending: false);

    return (response as List).map((json) => InvoiceModel.fromJson(json as Map<String, dynamic>)).toList();
  }

  /// Calculate outstanding summary
  Future<OutstandingSummary> calculateOutstanding({
    required String buyerId,
    required String vendorId,
  }) async {
    final invoices = await getOutstandingInvoices(
      buyerId: buyerId,
      vendorId: vendorId,
    );

    double total = 0;
    double overdue0to30 = 0;
    double overdue30to60 = 0;
    double overdue60plus = 0;

    for (var invoice in invoices) {
      final outstanding = invoice.outstandingAmount;
      total += outstanding;

      if (invoice.dueDate != null) {
        final daysPending = DateTime.now().difference(invoice.dueDate!).inDays;

        if (daysPending <= 30) {
          overdue0to30 += outstanding;
        } else if (daysPending <= 60) {
          overdue30to60 += outstanding;
        } else {
          overdue60plus += outstanding;
        }
      }
    }

    return OutstandingSummary(
      total: total,
      overdue0to30: overdue0to30,
      overdue30to60: overdue30to60,
      overdue60plus: overdue60plus,
    );
  }

  /// Vendor: one row per buyer with totals from all invoices.
  Future<List<CustomerPaymentSummary>> getVendorCustomerSummaries(String vendorId) async {
    final response = await _supabase
        .from('invoices')
        .select('buyer_id, total_amount, paid_amount, buyer:buyer_id(business_name, owner_name)')
        .eq('vendor_id', vendorId);

    final agg = <String, Map<String, dynamic>>{};
    for (final raw in response as List) {
      final m = raw as Map<String, dynamic>;
      final buyerId = m['buyer_id'] as String;
      final total = (m['total_amount'] as num).toDouble();
      final paid = (m['paid_amount'] as num?)?.toDouble() ?? 0;
      final buyer = m['buyer'];
      String name = 'Customer';
      if (buyer is Map<String, dynamic>) {
        name = (buyer['business_name'] as String?)?.trim().isNotEmpty == true
            ? buyer['business_name'] as String
            : (buyer['owner_name'] as String?) ?? 'Customer';
      }
      if (!agg.containsKey(buyerId)) {
        agg[buyerId] = {
          'name': name,
          'total': 0.0,
          'paid': 0.0,
        };
      }
      agg[buyerId]!['total'] = (agg[buyerId]!['total'] as double) + total;
      agg[buyerId]!['paid'] = (agg[buyerId]!['paid'] as double) + paid;
    }

    Map<String, DateTime> nextSchedule = {};
    try {
      final sched = await _supabase
          .from('payment_schedules')
          .select('buyer_id, scheduled_date, status')
          .eq('vendor_id', vendorId)
          .inFilter('status', ['scheduled', 'future_scheduled', 'rescheduled']);

      for (final raw in sched as List) {
        final m = raw as Map<String, dynamic>;
        final bid = m['buyer_id'] as String;
        final sd = m['scheduled_date'] as String;
        final d = DateTime.tryParse(sd);
        if (d == null) continue;
        final existing = nextSchedule[bid];
        if (existing == null || d.isBefore(existing)) {
          nextSchedule[bid] = DateTime(d.year, d.month, d.day);
        }
      }
    } catch (_) {
      nextSchedule = {};
    }

    return agg.entries.map((e) {
      final total = e.value['total'] as double;
      final paid = e.value['paid'] as double;
      final rawBal = total - paid;
      final bal = rawBal < 0 ? 0.0 : rawBal;
      return CustomerPaymentSummary(
        counterpartyId: e.key,
        displayName: e.value['name'] as String,
        totalInvoiceAmount: total,
        paidAmount: paid,
        balance: bal,
        nextScheduledDate: nextSchedule[e.key],
      );
    }).toList()
      ..sort((a, b) => a.displayName.compareTo(b.displayName));
  }

  /// Buyer: aggregated totals per vendor.
  Future<List<CustomerPaymentSummary>> getBuyerVendorSummaries(String buyerId) async {
    final response = await _supabase
        .from('invoices')
        .select('vendor_id, total_amount, paid_amount, vendor:vendor_id(business_name, owner_name)')
        .eq('buyer_id', buyerId);

    final agg = <String, Map<String, dynamic>>{};
    for (final raw in response as List) {
      final m = raw as Map<String, dynamic>;
      final vendorId = m['vendor_id'] as String;
      final total = (m['total_amount'] as num).toDouble();
      final paid = (m['paid_amount'] as num?)?.toDouble() ?? 0;
      final vendor = m['vendor'];
      String name = 'Vendor';
      if (vendor is Map<String, dynamic>) {
        name = (vendor['business_name'] as String?)?.trim().isNotEmpty == true
            ? vendor['business_name'] as String
            : (vendor['owner_name'] as String?) ?? 'Vendor';
      }
      if (!agg.containsKey(vendorId)) {
        agg[vendorId] = {'name': name, 'total': 0.0, 'paid': 0.0};
      }
      agg[vendorId]!['total'] = (agg[vendorId]!['total'] as double) + total;
      agg[vendorId]!['paid'] = (agg[vendorId]!['paid'] as double) + paid;
    }

    Map<String, DateTime> nextSchedule = {};
    try {
      final sched = await _supabase
          .from('payment_schedules')
          .select('vendor_id, scheduled_date, status')
          .eq('buyer_id', buyerId)
          .inFilter('status', ['scheduled', 'future_scheduled', 'rescheduled']);

      for (final raw in sched as List) {
        final m = raw as Map<String, dynamic>;
        final vid = m['vendor_id'] as String;
        final sd = m['scheduled_date'] as String;
        final d = DateTime.tryParse(sd);
        if (d == null) continue;
        final existing = nextSchedule[vid];
        final day = DateTime(d.year, d.month, d.day);
        if (existing == null || day.isBefore(existing)) {
          nextSchedule[vid] = day;
        }
      }
    } catch (_) {}

    return agg.entries.map((e) {
      final total = e.value['total'] as double;
      final paid = e.value['paid'] as double;
      final rawBal = total - paid;
      final bal = rawBal < 0 ? 0.0 : rawBal;
      return CustomerPaymentSummary(
        counterpartyId: e.key,
        displayName: e.value['name'] as String,
        totalInvoiceAmount: total,
        paidAmount: paid,
        balance: bal,
        nextScheduledDate: nextSchedule[e.key],
      );
    }).toList()
      ..sort((a, b) => a.displayName.compareTo(b.displayName));
  }

  /// Payments for one buyer–vendor pair (newest first).
  Future<List<PaymentModel>> getPaymentsForBuyerVendor({
    required String buyerId,
    required String vendorId,
  }) async {
    final response = await _supabase
        .from('payments')
        .select('''
          *,
          buyer:buyer_id(id, business_name, owner_name, phone),
          vendor:vendor_id(id, business_name, owner_name, phone),
          payment_invoices(
            id,
            payment_id,
            invoice_id,
            allocated_amount,
            invoice:invoice_id(id, invoice_number, total_amount, paid_amount, status)
          )
        ''')
        .eq('buyer_id', buyerId)
        .eq('vendor_id', vendorId)
        .order('created_at', ascending: false);

    return (response as List)
        .map((json) => PaymentModel.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  /// Insert or update a collection schedule (vendor).
  Future<void> upsertPaymentSchedule({
    required String vendorId,
    required String buyerId,
    String? invoiceId,
    required DateTime scheduledDate,
    double? amount,
    String? notes,
    String initialStatus = 'scheduled',
  }) async {
    await _supabase.from('payment_schedules').insert({
      'vendor_id': vendorId,
      'buyer_id': buyerId,
      if (invoiceId != null) 'invoice_id': invoiceId,
      'scheduled_date': scheduledDate.toIso8601String().split('T').first,
      if (amount != null) 'amount': amount,
      if (notes != null) 'notes': notes,
      'status': initialStatus,
      'created_by': vendorId,
    });
  }

  /// Schedules for a vendor on one calendar day (local date as YYYY-MM-DD).
  Future<List<Map<String, dynamic>>> getSchedulesForVendorOnDate({
    required String vendorId,
    required DateTime date,
  }) async {
    final day = DateTime(date.year, date.month, date.day);
    final s = day.toIso8601String().split('T').first;
    final response = await _supabase
        .from('payment_schedules')
        .select('''
          *,
          buyer:buyer_id(id, business_name, owner_name, phone),
          invoice:invoice_id(id, invoice_number, total_amount, paid_amount, status)
        ''')
        .eq('vendor_id', vendorId)
        .eq('scheduled_date', s)
        .inFilter('status', ['scheduled', 'future_scheduled', 'rescheduled', 'missed'])
        .order('created_at', ascending: false);

    return (response as List).map((e) => e as Map<String, dynamic>).toList();
  }

  /// Schedules in a date range [start, end] inclusive.
  Future<List<Map<String, dynamic>>> getSchedulesForVendorInRange({
    required String vendorId,
    required DateTime start,
    required DateTime end,
  }) async {
    final a = DateTime(start.year, start.month, start.day).toIso8601String().split('T').first;
    final b = DateTime(end.year, end.month, end.day).toIso8601String().split('T').first;
    final response = await _supabase
        .from('payment_schedules')
        .select('''
          *,
          buyer:buyer_id(id, business_name, owner_name, phone)
        ''')
        .eq('vendor_id', vendorId)
        .gte('scheduled_date', a)
        .lte('scheduled_date', b)
        .order('scheduled_date', ascending: true);

    return (response as List).map((e) => e as Map<String, dynamic>).toList();
  }

  /// Mark overdue scheduled rows as missed (no payment confirmed that day).
  Future<void> refreshMissedSchedules(String vendorId) async {
    final today = DateTime.now().toIso8601String().split('T').first;
    final rows = await _supabase
        .from('payment_schedules')
        .select('id, buyer_id, scheduled_date, status, amount')
        .eq('vendor_id', vendorId)
        .inFilter('status', ['scheduled', 'future_scheduled', 'rescheduled'])
        .lt('scheduled_date', today);

    for (final raw in rows as List) {
      final m = raw as Map<String, dynamic>;
      final id = m['id'] as String;
      await _supabase.from('payment_schedules').update({
        'status': 'missed',
        'missed_at': DateTime.now().toIso8601String(),
      }).eq('id', id);
    }
  }

  /// Buyers with outstanding balance and no future scheduled collection.
  Future<List<CustomerPaymentSummary>> getVendorUnscheduledOutstanding(String vendorId) async {
    final summaries = await getVendorCustomerSummaries(vendorId);
    final next = <String, DateTime>{};
    try {
      final sched = await _supabase
          .from('payment_schedules')
          .select('buyer_id, scheduled_date')
          .eq('vendor_id', vendorId)
          .inFilter('status', ['scheduled', 'future_scheduled', 'rescheduled']);

      final today = DateTime.now();
      final todayDate = DateTime(today.year, today.month, today.day);
      for (final raw in sched as List) {
        final m = raw as Map<String, dynamic>;
        final bid = m['buyer_id'] as String;
        final sd = DateTime.tryParse(m['scheduled_date'] as String);
        if (sd == null) continue;
        final d = DateTime(sd.year, sd.month, sd.day);
        if (!d.isBefore(todayDate)) {
          next[bid] = d;
        }
      }
    } catch (_) {}

    return summaries.where((s) {
      if (s.balance <= 0) return false;
      return !next.containsKey(s.counterpartyId);
    }).toList();
  }

  /// Aggregated scheduled collection amounts for vendor dashboard (today / week / month).
  Future<VendorCollectionPeriodStats> getVendorCollectionPeriodStats(String vendorId) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final todayRows = await getSchedulesForVendorOnDate(vendorId: vendorId, date: today);

    final weekday = today.weekday;
    final weekStart = today.subtract(Duration(days: weekday - 1));
    final weekEnd = weekStart.add(const Duration(days: 6));

    final monthStart = DateTime(now.year, now.month, 1);
    final monthEnd = DateTime(now.year, now.month + 1, 0);

    List<Map<String, dynamic>> weekRows = [];
    List<Map<String, dynamic>> monthRows = [];
    try {
      weekRows = await getSchedulesForVendorInRange(
        vendorId: vendorId,
        start: weekStart,
        end: weekEnd,
      );
      monthRows = await getSchedulesForVendorInRange(
        vendorId: vendorId,
        start: monthStart,
        end: monthEnd,
      );
    } catch (_) {}

    double sumAmount(List<Map<String, dynamic>> rows) {
      var sum = 0.0;
      for (final r in rows) {
        if ((r['status'] as String?) == 'completed') continue;
        final a = r['amount'];
        if (a is num) sum += a.toDouble();
      }
      return sum;
    }

    int countActive(List<Map<String, dynamic>> rows) {
      return rows.where((r) => (r['status'] as String?) != 'completed').length;
    }

    return VendorCollectionPeriodStats(
      todayScheduledCount: countActive(todayRows),
      todayScheduledAmount: sumAmount(todayRows),
      weekScheduledCount: countActive(weekRows),
      weekScheduledAmount: sumAmount(weekRows),
      monthScheduledCount: countActive(monthRows),
      monthScheduledAmount: sumAmount(monthRows),
    );
  }
}

/// Scheduled collection totals for vendor dashboard (period views).
class VendorCollectionPeriodStats {
  final int todayScheduledCount;
  final double todayScheduledAmount;
  final int weekScheduledCount;
  final double weekScheduledAmount;
  final int monthScheduledCount;
  final double monthScheduledAmount;

  const VendorCollectionPeriodStats({
    required this.todayScheduledCount,
    required this.todayScheduledAmount,
    required this.weekScheduledCount,
    required this.weekScheduledAmount,
    required this.monthScheduledCount,
    required this.monthScheduledAmount,
  });
}
