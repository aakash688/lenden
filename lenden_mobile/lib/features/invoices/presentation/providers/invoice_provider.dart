import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../../shared/models/invoice_model.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/invoice_repository.dart';

/// Invoice repository provider
final invoiceRepositoryProvider = Provider<InvoiceRepository>((ref) {
  return InvoiceRepository(supabase);
});

/// Invoice list provider
final invoiceListProvider = FutureProvider.autoDispose<List<InvoiceModel>>((ref) async {
  final repo = ref.watch(invoiceRepositoryProvider);
  final user = ref.watch(authStateProvider).user;
  
  if (user == null) return [];
  
  return repo.getInvoices(user.id);
});

/// Outstanding invoices provider
final outstandingInvoicesProvider = FutureProvider.autoDispose<List<InvoiceModel>>((ref) async {
  final repo = ref.watch(invoiceRepositoryProvider);
  final user = ref.watch(authStateProvider).user;
  
  if (user == null) return [];
  
  return repo.getOutstandingInvoices(user.id);
});

/// Total outstanding amount provider
final totalOutstandingProvider = FutureProvider.autoDispose<double>((ref) async {
  final repo = ref.watch(invoiceRepositoryProvider);
  final user = ref.watch(authStateProvider).user;
  
  if (user == null) return 0.0;
  
  return repo.getTotalOutstanding(user.id);
});

/// Single invoice provider
final invoiceDetailProvider = FutureProvider.autoDispose.family<InvoiceModel, String>((ref, invoiceId) async {
  final repo = ref.watch(invoiceRepositoryProvider);
  return repo.getInvoiceById(invoiceId);
});

/// Full invoice history for one counterparty (chronological).
final customerInvoiceHistoryProvider =
    FutureProvider.autoDispose.family<List<InvoiceModel>, String>((ref, counterpartyId) async {
  final repo = ref.watch(invoiceRepositoryProvider);
  final user = ref.watch(authStateProvider).user;
  if (user == null) return [];
  return repo.getInvoicesForCounterparty(
    userId: user.id,
    counterpartyId: counterpartyId,
    viewerIsVendor: user.isVendor,
  );
});

/// Invoice state notifier for creating/updating invoices
final invoiceStateProvider = StateNotifierProvider<InvoiceStateNotifier, InvoiceState>((ref) {
  final repo = ref.watch(invoiceRepositoryProvider);
  return InvoiceStateNotifier(repo);
});

/// Invoice state
class InvoiceState {
  final bool isLoading;
  final String? error;
  final String? successMessage;
  final Uint8List? pdfData;

  InvoiceState({
    this.isLoading = false,
    this.error,
    this.successMessage,
    this.pdfData,
  });

  InvoiceState copyWith({
    bool? isLoading,
    String? error,
    String? successMessage,
    Uint8List? pdfData,
  }) {
    return InvoiceState(
      isLoading: isLoading ?? this.isLoading,
      error: error,
      successMessage: successMessage,
      pdfData: pdfData ?? this.pdfData,
    );
  }
}

/// Invoice state notifier
class InvoiceStateNotifier extends StateNotifier<InvoiceState> {
  final InvoiceRepository _repo;

  InvoiceStateNotifier(this._repo) : super(InvoiceState());

  /// Generate invoice from PO (simplified)
  Future<InvoiceModel?> generateInvoiceFromPO({
    required String poId,
    String? dcId,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final invoice = await _repo.generateInvoiceFromPO(
        poId: poId,
        dcId: dcId,
      );

      state = state.copyWith(
        isLoading: false,
        successMessage: 'Invoice ${invoice.invoiceNumber} generated successfully',
      );

      return invoice;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return null;
    }
  }

  /// Create invoice from PO
  Future<InvoiceModel?> createInvoice({
    required String poId,
    required String vendorId,
    required String buyerId,
    String? notes,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final invoice = await _repo.createInvoice(
        poId: poId,
        vendorId: vendorId,
        buyerId: buyerId,
        notes: notes,
      );

      state = state.copyWith(
        isLoading: false,
        successMessage: 'Invoice created successfully',
      );

      return invoice;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return null;
    }
  }

  /// Mark invoice as paid
  Future<bool> markAsPaid(String invoiceId, String paymentId) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      await _repo.markAsPaid(invoiceId, paymentId);

      state = state.copyWith(
        isLoading: false,
        successMessage: 'Invoice marked as paid',
      );

      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  /// Generate PDF
  Future<void> generatePDF(String invoiceId) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final pdfData = await _repo.generateInvoicePDF(invoiceId);

      state = state.copyWith(
        isLoading: false,
        pdfData: pdfData,
        successMessage: 'PDF generated successfully',
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  /// Clear messages
  void clearMessages() {
    state = state.copyWith(error: null, successMessage: null);
  }

  /// Clear PDF data
  void clearPDF() {
    state = state.copyWith(pdfData: null);
  }
}
