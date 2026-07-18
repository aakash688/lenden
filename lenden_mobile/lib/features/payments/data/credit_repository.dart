import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../core/config/supabase_config.dart';

/// Provider for credit repository
final creditRepositoryProvider = Provider<CreditRepository>((ref) {
  return CreditRepository(supabase);
});

/// Credit check result
class CreditCheckResult {
  final bool allowed;
  final double creditLimit;
  final double outstandingBalance;
  final double availableCredit;
  final String? message;

  CreditCheckResult({
    required this.allowed,
    required this.creditLimit,
    required this.outstandingBalance,
    required this.availableCredit,
    this.message,
  });

  bool get isExceeded => !allowed;
}

/// Credit transaction model
class CreditTransaction {
  final String id;
  final String buyerId;
  final String vendorId;
  final String transactionType; // 'invoice', 'payment', 'adjustment'
  final double amount;
  final String? referenceId;
  final String? referenceType;
  final double balanceAfter;
  final DateTime createdAt;

  CreditTransaction({
    required this.id,
    required this.buyerId,
    required this.vendorId,
    required this.transactionType,
    required this.amount,
    this.referenceId,
    this.referenceType,
    required this.balanceAfter,
    required this.createdAt,
  });

  factory CreditTransaction.fromJson(Map<String, dynamic> json) {
    return CreditTransaction(
      id: json['id'] as String,
      buyerId: json['buyer_id'] as String,
      vendorId: json['vendor_id'] as String,
      transactionType: json['transaction_type'] as String,
      amount: (json['amount'] as num).toDouble(),
      referenceId: json['reference_id'] as String?,
      referenceType: json['reference_type'] as String?,
      balanceAfter: (json['balance_after'] as num).toDouble(),
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

/// Credit Repository - Manages credit limits and outstanding balances
class CreditRepository {
  final SupabaseClient _supabase;
  final _uuid = const Uuid();

  CreditRepository(this._supabase);

  /// Calculate outstanding balance for a buyer
  Future<double> calculateOutstanding(String buyerId) async {
    try {
      print('💰 Calculating outstanding balance for buyer: $buyerId');

      // Sum all unpaid invoices
      final response = await _supabase
          .from('invoices')
          .select('total_amount, paid_amount')
          .eq('buyer_id', buyerId)
          .neq('status', 'paid');

      double outstanding = 0;
      for (final invoice in (response as List)) {
        final total = (invoice['total_amount'] as num?)?.toDouble() ?? 0;
        final paid = (invoice['paid_amount'] as num?)?.toDouble() ?? 0;
        outstanding += (total - paid);
      }

      print('✅ Outstanding balance: ₹$outstanding');
      return outstanding;
    } catch (e) {
      print('❌ Error calculating outstanding: $e');
      throw Exception('Failed to calculate outstanding balance: $e');
    }
  }

  /// Check if buyer's credit limit allows a new order
  Future<CreditCheckResult> checkCreditLimit(
    String buyerId,
    double orderAmount,
  ) async {
    try {
      print('🔍 Checking credit limit for buyer: $buyerId (Order: ₹$orderAmount)');

      // Get buyer's credit info
      final userResponse = await _supabase
          .from('users')
          .select('credit_limit, outstanding_balance, blocked_for_credit')
          .eq('id', buyerId)
          .single();

      final creditLimit = (userResponse['credit_limit'] as num?)?.toDouble() ?? 0;
      final outstandingBalance = (userResponse['outstanding_balance'] as num?)?.toDouble() ?? 0;
      final blockedForCredit = userResponse['blocked_for_credit'] as bool? ?? false;

      // Check if blocked
      if (blockedForCredit) {
        return CreditCheckResult(
          allowed: false,
          creditLimit: creditLimit,
          outstandingBalance: outstandingBalance,
          availableCredit: 0,
          message: 'Account blocked for credit issues',
        );
      }

      // Check if unlimited credit (creditLimit = 0 means unlimited)
      if (creditLimit == 0) {
        return CreditCheckResult(
          allowed: true,
          creditLimit: creditLimit,
          outstandingBalance: outstandingBalance,
          availableCredit: double.infinity,
          message: 'Unlimited credit',
        );
      }

      // Calculate available credit
      final availableCredit = creditLimit - outstandingBalance;
      final allowed = (outstandingBalance + orderAmount) <= creditLimit;

      String? message;
      if (!allowed) {
        message = 'Order amount exceeds available credit. Available: ₹${availableCredit.toStringAsFixed(2)}';
      }

      print('✅ Credit check: ${allowed ? "ALLOWED" : "DENIED"}');
      print('   Credit Limit: ₹$creditLimit');
      print('   Outstanding: ₹$outstandingBalance');
      print('   Available: ₹$availableCredit');

      return CreditCheckResult(
        allowed: allowed,
        creditLimit: creditLimit,
        outstandingBalance: outstandingBalance,
        availableCredit: availableCredit,
        message: message,
      );
    } catch (e) {
      print('❌ Error checking credit limit: $e');
      throw Exception('Failed to check credit limit: $e');
    }
  }

  /// Update outstanding balance for a buyer
  Future<void> updateOutstandingBalance(String buyerId) async {
    try {
      final outstanding = await calculateOutstanding(buyerId);

      await _supabase
          .from('users')
          .update({'outstanding_balance': outstanding})
          .eq('id', buyerId);

      print('✅ Outstanding balance updated: ₹$outstanding');
    } catch (e) {
      print('❌ Error updating outstanding balance: $e');
      throw Exception('Failed to update outstanding balance: $e');
    }
  }

  /// Record a credit transaction
  Future<void> recordCreditTransaction({
    required String buyerId,
    required String vendorId,
    required String transactionType,
    required double amount,
    String? referenceId,
    String? referenceType,
  }) async {
    try {
      print('📝 Recording credit transaction: $transactionType for ₹$amount');

      // Calculate new balance
      final outstanding = await calculateOutstanding(buyerId);

      await _supabase.from('credit_transactions').insert({
        'id': _uuid.v4(),
        'buyer_id': buyerId,
        'vendor_id': vendorId,
        'transaction_type': transactionType,
        'amount': amount,
        'reference_id': referenceId,
        'reference_type': referenceType,
        'balance_after': outstanding,
        'created_at': DateTime.now().toIso8601String(),
      });

      // Update outstanding balance
      await updateOutstandingBalance(buyerId);

      print('✅ Credit transaction recorded');
    } catch (e) {
      print('❌ Error recording credit transaction: $e');
      throw Exception('Failed to record credit transaction: $e');
    }
  }

  /// Get credit history for a buyer
  Future<List<CreditTransaction>> getCreditHistory(
    String buyerId, {
    int limit = 50,
  }) async {
    try {
      final response = await _supabase
          .from('credit_transactions')
          .select()
          .eq('buyer_id', buyerId)
          .order('created_at', ascending: false)
          .limit(limit);

      return (response as List)
          .map((json) => CreditTransaction.fromJson(json))
          .toList();
    } catch (e) {
      print('❌ Error fetching credit history: $e');
      throw Exception('Failed to fetch credit history: $e');
    }
  }

  /// Set credit limit for a buyer
  Future<void> setCreditLimit(String buyerId, double creditLimit) async {
    try {
      await _supabase
          .from('users')
          .update({'credit_limit': creditLimit})
          .eq('id', buyerId);

      print('✅ Credit limit set to ₹$creditLimit');
    } catch (e) {
      print('❌ Error setting credit limit: $e');
      throw Exception('Failed to set credit limit: $e');
    }
  }

  /// Block/unblock buyer for credit
  Future<void> setBlockedForCredit(String buyerId, bool blocked) async {
    try {
      await _supabase
          .from('users')
          .update({'blocked_for_credit': blocked})
          .eq('id', buyerId);

      print('✅ Buyer ${blocked ? "blocked" : "unblocked"} for credit');
    } catch (e) {
      print('❌ Error updating credit block status: $e');
      throw Exception('Failed to update credit block status: $e');
    }
  }
}
