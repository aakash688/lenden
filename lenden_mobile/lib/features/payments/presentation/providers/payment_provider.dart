import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../../shared/models/payment_model.dart';
import '../../../../shared/models/payment_mode.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/payment_repository.dart';
import '../../data/payments_repository.dart';

/// Legacy payment repository (flat list / some flows).
final paymentRepositoryProvider = Provider<PaymentRepository>((ref) {
  return PaymentRepository(supabase);
});

/// Primary payments repository (confirm, aggregates, schedules).
final paymentsRepositoryProvider = Provider<PaymentsRepository>((ref) {
  return PaymentsRepository(supabase);
});

/// Payment list provider
final paymentListProvider = FutureProvider.autoDispose<List<PaymentModel>>((ref) async {
  final repo = ref.watch(paymentRepositoryProvider);
  final user = ref.watch(authStateProvider).user;

  if (user == null) return [];

  return repo.getPayments(user.id);
});

/// Aggregated rows per counterparty (vendor: buyers, buyer: vendors).
final customerPaymentSummariesProvider =
    FutureProvider.autoDispose<List<CustomerPaymentSummary>>((ref) async {
  final user = ref.watch(authStateProvider).user;
  if (user == null) return [];
  final repo = ref.watch(paymentsRepositoryProvider);
  if (user.isVendor) {
    return repo.getVendorCustomerSummaries(user.id);
  }
  return repo.getBuyerVendorSummaries(user.id);
});

/// Payment history for one counterparty (paired with current user).
final customerPaymentHistoryProvider =
    FutureProvider.autoDispose.family<List<PaymentModel>, String>((ref, counterpartyId) async {
  final user = ref.watch(authStateProvider).user;
  if (user == null) return [];
  final repo = ref.watch(paymentsRepositoryProvider);
  if (user.isVendor) {
    return repo.getPaymentsForBuyerVendor(buyerId: counterpartyId, vendorId: user.id);
  }
  return repo.getPaymentsForBuyerVendor(buyerId: user.id, vendorId: counterpartyId);
});

/// Vendor: today's scheduled collections (marks missed schedules first).
final todayCollectionSchedulesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final user = ref.watch(authStateProvider).user;
  if (user == null || !user.isVendor) return [];
  final repo = ref.watch(paymentsRepositoryProvider);
  await repo.refreshMissedSchedules(user.id);
  return repo.getSchedulesForVendorOnDate(vendorId: user.id, date: DateTime.now());
});

/// Vendor: schedules on a specific date.
final collectionSchedulesForDateProvider =
    FutureProvider.autoDispose.family<List<Map<String, dynamic>>, DateTime>((ref, date) async {
  final user = ref.watch(authStateProvider).user;
  if (user == null || !user.isVendor) return [];
  final repo = ref.watch(paymentsRepositoryProvider);
  return repo.getSchedulesForVendorOnDate(vendorId: user.id, date: date);
});

/// Vendor: outstanding balances with no future collection date.
final unscheduledOutstandingProvider =
    FutureProvider.autoDispose<List<CustomerPaymentSummary>>((ref) async {
  final user = ref.watch(authStateProvider).user;
  if (user == null || !user.isVendor) return [];
  return ref.watch(paymentsRepositoryProvider).getVendorUnscheduledOutstanding(user.id);
});

/// Vendor: today / week / month scheduled collection stats (dashboard).
final vendorCollectionPeriodStatsProvider =
    FutureProvider.autoDispose<VendorCollectionPeriodStats>((ref) async {
  final user = ref.watch(authStateProvider).user;
  if (user == null || !user.isVendor) {
    return const VendorCollectionPeriodStats(
      todayScheduledCount: 0,
      todayScheduledAmount: 0,
      weekScheduledCount: 0,
      weekScheduledAmount: 0,
      monthScheduledCount: 0,
      monthScheduledAmount: 0,
    );
  }
  return ref.watch(paymentsRepositoryProvider).getVendorCollectionPeriodStats(user.id);
});

/// Outstanding balance provider
final outstandingBalanceProvider = FutureProvider.autoDispose.family<double, String>((ref, vendorId) async {
  final repo = ref.watch(paymentRepositoryProvider);
  final user = ref.watch(authStateProvider).user;
  
  if (user == null) return 0.0;
  
  return repo.getOutstandingBalance(user.id, vendorId);
});

/// Single payment provider
final paymentDetailProvider = FutureProvider.autoDispose.family<PaymentModel, String>((ref, paymentId) async {
  final repo = ref.watch(paymentsRepositoryProvider);
  return repo.getPaymentById(paymentId);
});

/// Payment state notifier for creating/updating payments
final paymentStateProvider = StateNotifierProvider<PaymentStateNotifier, PaymentState>((ref) {
  final repo = ref.watch(paymentRepositoryProvider);
  return PaymentStateNotifier(repo);
});

/// Payment state
class PaymentState {
  final bool isLoading;
  final String? error;
  final String? successMessage;

  PaymentState({
    this.isLoading = false,
    this.error,
    this.successMessage,
  });

  PaymentState copyWith({
    bool? isLoading,
    String? error,
    String? successMessage,
  }) {
    return PaymentState(
      isLoading: isLoading ?? this.isLoading,
      error: error,
      successMessage: successMessage,
    );
  }
}

/// Payment state notifier
class PaymentStateNotifier extends StateNotifier<PaymentState> {
  final PaymentRepository _repo;

  PaymentStateNotifier(this._repo) : super(PaymentState());

  /// Record payment
  Future<PaymentModel?> recordPayment({
    required String buyerId,
    required String vendorId,
    required List<String> invoiceIds,
    required double amount,
    required PaymentMode mode,
    File? proofFile,
    String? referenceNumber,
    String? notes,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final payment = await _repo.recordPayment(
        buyerId: buyerId,
        vendorId: vendorId,
        invoiceIds: invoiceIds,
        amount: amount,
        mode: mode,
        proofFile: proofFile,
        referenceNumber: referenceNumber,
        notes: notes,
      );

      state = state.copyWith(
        isLoading: false,
        successMessage: 'Payment recorded successfully',
      );

      return payment;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return null;
    }
  }

  /// Confirm payment
  Future<bool> confirmPayment(String paymentId) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      await _repo.confirmPayment(paymentId);

      state = state.copyWith(
        isLoading: false,
        successMessage: 'Payment confirmed',
      );

      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Reject payment
  Future<bool> rejectPayment(String paymentId, String reason) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      await _repo.rejectPayment(paymentId, reason);

      state = state.copyWith(
        isLoading: false,
        successMessage: 'Payment rejected',
      );

      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Clear messages
  void clearMessages() {
    state = state.copyWith(error: null, successMessage: null);
  }
}
