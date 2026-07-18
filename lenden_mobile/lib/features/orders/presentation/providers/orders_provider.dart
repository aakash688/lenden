import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../../shared/models/rfq_model.dart';
import '../../../../shared/models/quote_model.dart';
import '../../../../shared/models/purchase_order_model.dart';
import '../../../../shared/models/delivery_challan_model.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/orders_repository.dart';

/// Orders repository provider
final ordersRepositoryProvider = Provider<OrdersRepository>((ref) {
  return OrdersRepository(supabase);
});

/// RFQ list provider
final rfqListProvider = FutureProvider.autoDispose<List<RfqModel>>((ref) async {
  final repo = ref.watch(ordersRepositoryProvider);
  final user = ref.watch(authStateProvider).user;
  
  if (user == null) return [];
  
  return repo.getRFQs(user.id);
});

/// Quotes list provider
final quotesListProvider = FutureProvider.autoDispose<List<QuoteModel>>((ref) async {
  final repo = ref.watch(ordersRepositoryProvider);
  final user = ref.watch(authStateProvider).user;
  
  if (user == null) return [];
  
  return repo.getQuotes(user.id);
});

/// Purchase orders list provider
final poListProvider = FutureProvider.autoDispose<List<PurchaseOrderModel>>((ref) async {
  final repo = ref.watch(ordersRepositoryProvider);
  final user = ref.watch(authStateProvider).user;
  
  if (user == null) return [];
  
  return repo.getPOs(user.id);
});

/// Delivery challans list provider
final dcListProvider = FutureProvider.autoDispose<List<DeliveryChallanModel>>((ref) async {
  final repo = ref.watch(ordersRepositoryProvider);
  final user = ref.watch(authStateProvider).user;
  
  if (user == null) return [];
  
  return repo.getDCs(user.id);
});

/// Single RFQ provider
final rfqDetailProvider = FutureProvider.autoDispose.family<RfqModel, String>((ref, rfqId) async {
  final repo = ref.watch(ordersRepositoryProvider);
  return repo.getRFQById(rfqId);
});

/// Single quote provider
final quoteDetailProvider = FutureProvider.autoDispose.family<QuoteModel, String>((ref, quoteId) async {
  final repo = ref.watch(ordersRepositoryProvider);
  return repo.getQuoteById(quoteId);
});

/// Single PO provider
final poDetailProvider = FutureProvider.autoDispose.family<PurchaseOrderModel, String>((ref, poId) async {
  final repo = ref.watch(ordersRepositoryProvider);
  return repo.getPOById(poId);
});

/// Single DC provider
final dcDetailProvider = FutureProvider.autoDispose.family<DeliveryChallanModel, String>((ref, dcId) async {
  final repo = ref.watch(ordersRepositoryProvider);
  return repo.getDCById(dcId);
});

/// Orders state notifier for creating/updating orders
final ordersStateProvider = StateNotifierProvider<OrdersStateNotifier, OrdersState>((ref) {
  final repo = ref.watch(ordersRepositoryProvider);
  return OrdersStateNotifier(repo);
});

/// Orders state
class OrdersState {
  final bool isLoading;
  final String? error;
  final String? successMessage;

  OrdersState({
    this.isLoading = false,
    this.error,
    this.successMessage,
  });

  OrdersState copyWith({
    bool? isLoading,
    String? error,
    String? successMessage,
  }) {
    return OrdersState(
      isLoading: isLoading ?? this.isLoading,
      error: error,
      successMessage: successMessage,
    );
  }
}

/// Orders state notifier
class OrdersStateNotifier extends StateNotifier<OrdersState> {
  final OrdersRepository _repo;

  OrdersStateNotifier(this._repo) : super(OrdersState());

  /// Create RFQ
  Future<RfqModel?> createRFQ({
    required String buyerId,
    required String vendorId,
    required List<Map<String, dynamic>> items,
    String? notes,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final rfq = await _repo.createRFQ(
        buyerId: buyerId,
        vendorId: vendorId,
        items: items,
        notes: notes,
      );

      state = state.copyWith(
        isLoading: false,
        successMessage: 'RFQ created successfully',
      );

      return rfq;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return null;
    }
  }

  /// Create quote
  Future<QuoteModel?> createQuote({
    required String rfqId,
    required String vendorId,
    required List<Map<String, dynamic>> items,
    required double subtotal,
    required double taxAmount,
    required double totalAmount,
    String? terms,
    int validityDays = 30,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final quote = await _repo.createQuote(
        rfqId: rfqId,
        vendorId: vendorId,
        items: items,
        subtotal: subtotal,
        taxAmount: taxAmount,
        totalAmount: totalAmount,
        terms: terms,
        validityDays: validityDays,
      );

      state = state.copyWith(
        isLoading: false,
        successMessage: 'Quote created successfully',
      );

      return quote;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return null;
    }
  }

  /// Approve quote
  Future<bool> approveQuote(
    String quoteId, {
    required String actorId,
    required String actorRole,
    bool approvedOnBehalf = false,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      await _repo.approveQuote(
        quoteId,
        actorId: actorId,
        actorRole: actorRole,
        approvedOnBehalf: approvedOnBehalf,
      );

      state = state.copyWith(
        isLoading: false,
        successMessage: 'Quote approved and PO generated',
      );

      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Reject quote
  Future<bool> rejectQuote(String quoteId, String reason) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      await _repo.rejectQuote(quoteId, reason);

      state = state.copyWith(
        isLoading: false,
        successMessage: 'Quote rejected',
      );

      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Update PO status
  Future<bool> updatePOStatus(String poId, POStatus newStatus) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      await _repo.updatePOStatus(poId, newStatus);

      state = state.copyWith(
        isLoading: false,
        successMessage: 'PO status updated to ${newStatus.value}',
      );

      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Create delivery challan
  Future<DeliveryChallanModel?> createDC({
    required String poId,
    required String vendorId,
    required List<Map<String, dynamic>> items,
    String? notes,
    String? transportDetails,
    String? vehicleNumber,
    String? driverName,
    String? driverPhone,
    DateTime? expectedDeliveryAt,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final dc = await _repo.createDC(
        poId: poId,
        vendorId: vendorId,
        items: items,
        notes: notes,
        transportDetails: transportDetails,
        vehicleNumber: vehicleNumber,
        driverName: driverName,
        driverPhone: driverPhone,
        expectedDeliveryAt: expectedDeliveryAt,
      );

      state = state.copyWith(
        isLoading: false,
        successMessage: 'Delivery challan created successfully',
      );

      return dc;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return null;
    }
  }

  /// Mark DC as delivered
  Future<bool> markDCDelivered(String dcId) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      await _repo.markDCDelivered(dcId);

      state = state.copyWith(
        isLoading: false,
        successMessage: 'Delivery confirmed',
      );

      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Create standalone quote (without RFQ)
  Future<QuoteModel?> createStandaloneQuote({
    required String vendorId,
    String? buyerId,
    String? buyerPhone,
    String? buyerTempName,
    required List<Map<String, dynamic>> items,
    required double subtotal,
    required double discountPercentage,
    required double discountAmount,
    required double otherCharges,
    required bool gstApplicable,
    required double gstAmount,
    required double totalAmount,
    required int validityDays,
    required String paymentTerms,
    required String deliveryTerms,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final quote = await _repo.createStandaloneQuote(
        vendorId: vendorId,
        buyerId: buyerId,
        buyerPhone: buyerPhone,
        buyerTempName: buyerTempName,
        items: items,
        subtotal: subtotal,
        discountPercentage: discountPercentage,
        discountAmount: discountAmount,
        otherCharges: otherCharges,
        gstApplicable: gstApplicable,
        gstAmount: gstAmount,
        totalAmount: totalAmount,
        validityDays: validityDays,
        paymentTerms: paymentTerms,
        deliveryTerms: deliveryTerms,
      );

      state = state.copyWith(
        isLoading: false,
        successMessage: 'Quote created successfully',
      );

      return quote;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return null;
    }
  }

  /// Create standalone PO (without quote)
  Future<PurchaseOrderModel?> createStandalonePO({
    required String vendorId,
    required String buyerId,
    required List<Map<String, dynamic>> items,
    required double subtotal,
    required double discountAmount,
    required double otherCharges,
    required bool gstApplicable,
    required double gstAmount,
    required double totalAmount,
    required String paymentTerms,
    required String deliveryTerms,
    String? shippingAddress,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final po = await _repo.createStandalonePO(
        vendorId: vendorId,
        buyerId: buyerId,
        items: items,
        subtotal: subtotal,
        discountAmount: discountAmount,
        otherCharges: otherCharges,
        gstApplicable: gstApplicable,
        gstAmount: gstAmount,
        totalAmount: totalAmount,
        paymentTerms: paymentTerms,
        deliveryTerms: deliveryTerms,
        shippingAddress: shippingAddress,
      );

      state = state.copyWith(
        isLoading: false,
        successMessage: 'Purchase order created successfully',
      );

      return po;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return null;
    }
  }

  /// Clear messages
  void clearMessages() {
    state = state.copyWith(error: null, successMessage: null);
  }
}
