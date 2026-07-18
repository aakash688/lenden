import 'package:equatable/equatable.dart';
import 'user_model.dart';

/// Payment status enum
enum PaymentStatus {
  pending('pending'),
  pendingVendorConfirmation('pending_vendor_confirmation'),
  confirmed('confirmed'),
  rejected('rejected');

  final String value;
  const PaymentStatus(this.value);

  static PaymentStatus fromString(String value) {
    return PaymentStatus.values.firstWhere(
      (status) => status.value == value,
      orElse: () => PaymentStatus.pending,
    );
  }
}

/// Payment model
class PaymentModel extends Equatable {
  final String id;
  final String paymentReference;
  final String paymentNumber;
  final String buyerId;
  final String vendorId;
  final UserModel? buyer;
  final UserModel? vendor;
  final double amount;
  final String? paymentMode;
  final String? referenceNumber;
  final String? proofUrl;
  final PaymentStatus status;
  final String? notes;
  final DateTime? confirmedAt;
  final DateTime createdAt;
  final List<PaymentInvoiceMapping>? invoices;
  final List<PaymentAllocationModel>? allocations;

  const PaymentModel({
    required this.id,
    required this.paymentReference,
    required this.paymentNumber,
    required this.buyerId,
    required this.vendorId,
    this.buyer,
    this.vendor,
    required this.amount,
    this.paymentMode,
    this.referenceNumber,
    this.proofUrl,
    required this.status,
    this.notes,
    this.confirmedAt,
    required this.createdAt,
    this.invoices,
    this.allocations,
  });

  factory PaymentModel.fromJson(Map<String, dynamic> json) {
    final buyerRaw = json['buyer'];
    final vendorRaw = json['vendor'];

    return PaymentModel(
      id: json['id'] as String,
      paymentReference: (json['payment_reference'] as String?) ??
          (json['payment_number'] as String?) ??
          (json['paymentNumber'] as String?) ??
          '',
      paymentNumber: (json['payment_number'] as String?) ??
          (json['paymentReference'] as String?) ??
          '',
      buyerId: (json['buyer_id'] as String?) ?? '',
      vendorId: (json['vendor_id'] as String?) ?? '',
      buyer: buyerRaw is Map<String, dynamic> ? UserModel.fromJson(buyerRaw) : null,
      vendor: vendorRaw is Map<String, dynamic> ? UserModel.fromJson(vendorRaw) : null,
      amount: (json['amount'] as num).toDouble(),
      paymentMode: json['payment_mode'] as String?,
      referenceNumber: json['reference_number'] as String?,
      proofUrl: json['proof_url'] as String?,
      status: PaymentStatus.fromString(json['status'] as String? ?? 'pending'),
      notes: json['notes'] as String?,
      confirmedAt: json['confirmed_at'] != null ? DateTime.parse(json['confirmed_at'] as String) : null,
      createdAt: DateTime.parse((json['created_at'] as String?) ?? DateTime.now().toIso8601String()),
      invoices: json['payment_invoices'] != null
          ? (json['payment_invoices'] as List)
              .map((e) => PaymentInvoiceMapping.fromJson(e as Map<String, dynamic>))
              .toList()
          : null,
      allocations: _parseAllocations(json),
    );
  }

  static List<PaymentAllocationModel>? _parseAllocations(Map<String, dynamic> json) {
    if (json['payment_allocations'] != null) {
      return (json['payment_allocations'] as List)
          .map((e) => PaymentAllocationModel.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    if (json['payment_invoices'] != null) {
      return (json['payment_invoices'] as List)
          .map((e) => PaymentAllocationModel.fromJson(e as Map<String, dynamic>))
          .toList();
    }
    return null;
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'payment_reference': paymentReference,
      'payment_number': paymentNumber,
      'buyer_id': buyerId,
      'vendor_id': vendorId,
      'amount': amount,
      'payment_mode': paymentMode,
      'reference_number': referenceNumber,
      'proof_url': proofUrl,
      'status': status.value,
      'notes': notes,
      'confirmed_at': confirmedAt?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
    };
  }

  @override
  List<Object?> get props => [
        id,
        paymentReference,
        paymentNumber,
        buyerId,
        vendorId,
        buyer,
        vendor,
        amount,
        paymentMode,
        referenceNumber,
        proofUrl,
        status,
        notes,
        confirmedAt,
        createdAt,
        invoices,
        allocations,
      ];
}

/// Payment Allocation model
class PaymentAllocationModel extends Equatable {
  final String id;
  final String paymentId;
  final String invoiceId;
  final double amount;
  final DateTime createdAt;

  const PaymentAllocationModel({
    required this.id,
    required this.paymentId,
    required this.invoiceId,
    required this.amount,
    required this.createdAt,
  });

  factory PaymentAllocationModel.fromJson(Map<String, dynamic> json) {
    final amt = json['allocated_amount'] ?? json['amount'];
    return PaymentAllocationModel(
      id: json['id'] as String,
      paymentId: json['payment_id'] as String,
      invoiceId: json['invoice_id'] as String,
      amount: (amt as num).toDouble(),
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'payment_id': paymentId,
      'invoice_id': invoiceId,
      'allocated_amount': amount,
      'created_at': createdAt.toIso8601String(),
    };
  }

  @override
  List<Object?> get props => [id, paymentId, invoiceId, amount, createdAt];
}

/// Payment-Invoice mapping model
class PaymentInvoiceMapping extends Equatable {
  final String id;
  final String paymentId;
  final String invoiceId;
  final double allocatedAmount;

  const PaymentInvoiceMapping({
    required this.id,
    required this.paymentId,
    required this.invoiceId,
    required this.allocatedAmount,
  });

  factory PaymentInvoiceMapping.fromJson(Map<String, dynamic> json) {
    return PaymentInvoiceMapping(
      id: json['id'] as String,
      paymentId: json['payment_id'] as String,
      invoiceId: json['invoice_id'] as String,
      allocatedAmount: (json['allocated_amount'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'payment_id': paymentId,
      'invoice_id': invoiceId,
      'allocated_amount': allocatedAmount,
    };
  }

  @override
  List<Object?> get props => [id, paymentId, invoiceId, allocatedAmount];
}

/// Aggregated invoice totals for one counterparty (vendor→buyer or buyer→vendor).
class CustomerPaymentSummary extends Equatable {
  /// The other party’s user id (buyer when current user is vendor, vendor when buyer).
  final String counterpartyId;
  final String displayName;
  final double totalInvoiceAmount;
  final double paidAmount;
  final double balance;
  /// Next scheduled collection date, if any.
  final DateTime? nextScheduledDate;

  const CustomerPaymentSummary({
    required this.counterpartyId,
    required this.displayName,
    required this.totalInvoiceAmount,
    required this.paidAmount,
    required this.balance,
    this.nextScheduledDate,
  });

  @override
  List<Object?> get props =>
      [counterpartyId, displayName, totalInvoiceAmount, paidAmount, balance, nextScheduledDate];
}

/// Outstanding summary model
class OutstandingSummary {
  final double total;
  final double overdue0to30;
  final double overdue30to60;
  final double overdue60plus;

  OutstandingSummary({
    required this.total,
    required this.overdue0to30,
    required this.overdue30to60,
    required this.overdue60plus,
  });
}
