import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../shared/models/payment_model.dart';
import '../../../shared/models/payment_mode.dart';
import '../../../core/config/imagekit_config.dart';
import '../../chat/data/chat_repository.dart';
import '../../chat/domain/services/chat_notification_service.dart';
import '../../invoices/data/invoice_repository.dart';
import 'credit_repository.dart';

/// Repository for payment operations
class PaymentRepository {
  final SupabaseClient _supabase;
  final _uuid = const Uuid();

  PaymentRepository(this._supabase);

  /// Record a new payment
  Future<PaymentModel> recordPayment({
    required String buyerId,
    required String vendorId,
    required List<String> invoiceIds,
    required double amount,
    required PaymentMode mode,
    File? proofFile,
    String? referenceNumber,
    String? notes,
  }) async {
    try {
      print('💰 Recording payment...');
      
      final paymentId = _uuid.v4();
      final now = DateTime.now().toIso8601String();
      
      // Generate payment reference
      final paymentRef = 'PAY-${DateTime.now().millisecondsSinceEpoch}';
      
      // Upload proof if provided
      String? proofUrl;
      if (proofFile != null) {
        proofUrl = await uploadPaymentProof(proofFile);
      }
      
      // Insert payment
      final paymentData = {
        'id': paymentId,
        'payment_reference': paymentRef,
        'buyer_id': buyerId,
        'vendor_id': vendorId,
        'amount': amount,
        'payment_mode': mode.value,
        'status': 'pending',
        'proof_url': proofUrl,
        'reference_number': referenceNumber,
        'notes': notes,
        'created_at': now,
        'updated_at': now,
      };
      
      await _supabase.from('payments').insert(paymentData);
      
      // Create payment allocations (table is named payment_invoices in database)
      final allocations = invoiceIds.map((invoiceId) => {
        'id': _uuid.v4(),
        'payment_id': paymentId,
        'invoice_id': invoiceId,
        'amount': amount / invoiceIds.length, // Distribute equally (can be customized)
        'created_at': now,
      }).toList();
      
      await _supabase.from('payment_invoices').insert(allocations);
      
      print('✅ Payment recorded: $paymentRef');
      
      final payment = await getPaymentById(paymentId);
      
      // Update credit for payment (negative amount reduces outstanding)
      try {
        final creditRepo = CreditRepository(_supabase);
        await creditRepo.recordCreditTransaction(
          buyerId: buyerId,
          vendorId: vendorId,
          transactionType: 'payment',
          amount: -amount, // Negative because it reduces outstanding
          referenceId: paymentId,
          referenceType: 'payment',
        );
        print('✅ Credit transaction recorded for payment');
      } catch (e) {
        print('⚠️ Warning: Failed to record credit transaction: $e');
      }
      
      // Send chat notification
      try {
        final invoiceRepo = InvoiceRepository(_supabase);
        final invoice = await invoiceRepo.getInvoiceById(invoiceIds.first);
        final chatService = ChatNotificationService(_supabase, ChatRepository(_supabase));
        await chatService.onPaymentReceived(payment, invoice);
      } catch (e) {
        print('⚠️ Warning: Failed to send chat notification: $e');
      }
      
      return payment;
    } catch (e) {
      print('❌ Error recording payment: $e');
      throw Exception('Failed to record payment: $e');
    }
  }

  /// Get all payments for a user
  Future<List<PaymentModel>> getPayments(
    String userId, {
    String? status,
  }) async {
    try {
      print('📋 Fetching payments for user: $userId');
      
      var query = _supabase
          .from('payments')
          .select('''
            *,
            buyer:buyer_id(id, business_name, owner_name, phone),
            vendor:vendor_id(id, business_name, owner_name, phone),
            payment_invoices(*, invoice:invoice_id(*))
          ''')
          .or('buyer_id.eq.$userId,vendor_id.eq.$userId');
      
      if (status != null) {
        query = query.eq('status', status);
      }
      
      final response = await query.order('created_at', ascending: false);
      
      final payments = (response as List)
          .map((json) => PaymentModel.fromJson(json))
          .toList();
      
      print('✅ Fetched ${payments.length} payments');
      return payments;
    } catch (e) {
      print('❌ Error fetching payments: $e');
      throw Exception('Failed to fetch payments: $e');
    }
  }

  /// Get single payment by ID
  Future<PaymentModel> getPaymentById(String paymentId) async {
    try {
      final response = await _supabase
          .from('payments')
          .select('''
            *,
            buyer:buyer_id(id, business_name, owner_name, phone),
            vendor:vendor_id(id, business_name, owner_name, phone),
            payment_invoices(*, invoice:invoice_id(*))
          ''')
          .eq('id', paymentId)
          .single();
      
      return PaymentModel.fromJson(response);
    } catch (e) {
      print('❌ Error fetching payment: $e');
      throw Exception('Failed to fetch payment: $e');
    }
  }

  /// Confirm payment (vendor acknowledges receipt).
  ///
  /// Invoice updates are handled by DB trigger `update_invoice_on_payment`.
  Future<void> confirmPayment(String paymentId) async {
    try {
      print('✅ Confirming payment: $paymentId');

      final now = DateTime.now().toIso8601String();

      await _supabase.from('payments').update({
        'status': 'confirmed',
        'confirmed_at': now,
        'updated_at': now,
      }).eq('id', paymentId);

      print('✅ Payment confirmed');
    } catch (e) {
      print('❌ Error confirming payment: $e');
      throw Exception('Failed to confirm payment: $e');
    }
  }

  /// Reject payment
  Future<void> rejectPayment(String paymentId, String reason) async {
    try {
      print('❌ Rejecting payment: $paymentId');
      
      final now = DateTime.now().toIso8601String();
      
      await _supabase.from('payments').update({
        'status': 'rejected',
        'notes': reason,
        'updated_at': now,
      }).eq('id', paymentId);
      
      print('✅ Payment rejected');
    } catch (e) {
      print('❌ Error rejecting payment: $e');
      throw Exception('Failed to reject payment: $e');
    }
  }

  /// Upload payment proof
  Future<String> uploadPaymentProof(File proofFile) async {
    try {
      print('📸 Uploading payment proof...');
      
      final fileName = 'payment_proof_${DateTime.now().millisecondsSinceEpoch}.jpg';
      
      // Try ImageKit first
      try {
        final url = await ImageKitConfig.uploadImage(
          imageFile: proofFile,
          fileName: fileName,
          folder: '/payments',
        );
        
        print('✅ Payment proof uploaded to ImageKit: $url');
        return url;
      } catch (e) {
        print('⚠️ ImageKit failed, falling back to Supabase Storage: $e');
        
        // Fallback to Supabase storage
        final bytes = await proofFile.readAsBytes();
        
        await _supabase.storage
            .from('payment-proofs')
            .uploadBinary(fileName, bytes);
        
        final url = _supabase.storage
            .from('payment-proofs')
            .getPublicUrl(fileName);
        
        print('✅ Payment proof uploaded to Supabase: $url');
        return url;
      }
    } catch (e) {
      print('❌ Error uploading payment proof: $e');
      throw Exception('Failed to upload payment proof: $e');
    }
  }

  /// Get outstanding balance between buyer and vendor
  Future<double> getOutstandingBalance(String buyerId, String vendorId) async {
    try {
      print('💵 Calculating outstanding balance...');
      
      // Get all unpaid and overdue invoices
      final response = await _supabase
          .from('invoices')
          .select('total_amount')
          .eq('buyer_id', buyerId)
          .eq('vendor_id', vendorId)
          .inFilter('status', ['unpaid', 'overdue']);
      
      double total = 0.0;
      for (final invoice in response as List) {
        total += (invoice['total_amount'] as num).toDouble();
      }
      
      print('✅ Outstanding balance: ₹$total');
      return total;
    } catch (e) {
      print('❌ Error calculating outstanding: $e');
      return 0.0;
    }
  }

  /// Get credit limit for a buyer
  Future<double> getCreditLimit(String buyerId, String vendorId) async {
    try {
      // Check if there's a credit limit record
      final response = await _supabase
          .from('credit_limits')
          .select('limit_amount')
          .eq('buyer_id', buyerId)
          .eq('vendor_id', vendorId)
          .maybeSingle();
      
      if (response == null) {
        return 0.0; // No credit limit set
      }
      
      return (response['limit_amount'] as num).toDouble();
    } catch (e) {
      print('❌ Error fetching credit limit: $e');
      return 0.0;
    }
  }

  /// Get payment history between buyer and vendor
  Future<List<PaymentModel>> getPaymentHistory(
    String buyerId,
    String vendorId, {
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    try {
      var query = _supabase
          .from('payments')
          .select('''
            *,
            buyer:buyer_id(id, business_name),
            vendor:vendor_id(id, business_name),
            payment_invoices(*, invoice:invoice_id(*))
          ''')
          .eq('buyer_id', buyerId)
          .eq('vendor_id', vendorId);
      
      if (fromDate != null) {
        query = query.gte('created_at', fromDate.toIso8601String());
      }
      
      if (toDate != null) {
        query = query.lte('created_at', toDate.toIso8601String());
      }
      
      final response = await query.order('created_at', ascending: false);
      
      return (response as List)
          .map((json) => PaymentModel.fromJson(json))
          .toList();
    } catch (e) {
      print('❌ Error fetching payment history: $e');
      throw Exception('Failed to fetch payment history: $e');
    }
  }
}
