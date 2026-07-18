import 'package:equatable/equatable.dart';
import 'item_model.dart';
import 'user_model.dart';

/// Quote status enum
enum QuoteStatus {
  sent('sent'),
  approved('approved'),
  rejected('rejected'),
  expired('expired'),
  poGenerated('po_generated');

  final String value;
  const QuoteStatus(this.value);

  static QuoteStatus fromString(String value) {
    return QuoteStatus.values.firstWhere(
      (status) => status.value == value,
      orElse: () => QuoteStatus.sent,
    );
  }
}

/// Quote model
class QuoteModel extends Equatable {
  final String id;
  final String quoteNumber;
  final String? rfqId; // Nullable for standalone quotes
  final String vendorId;
  final String? buyerId; // Nullable for new buyers (using phone instead)
  final String? buyerPhone; // Phone number for unregistered buyers
  final String? buyerTempName; // Temporary name for unregistered buyers
  final UserModel? vendor;
  final UserModel? buyer;
  final double subtotal;
  final double discountPercentage;
  final double discountAmount;
  final double otherCharges;
  final bool gstApplicable;
  final double gstAmount;
  final double totalAmount;
  final int validityDays;
  final String? paymentTerms;
  final String? deliveryTerms;
  final QuoteStatus status;
  final List<QuoteItemModel> items;
  final DateTime createdAt;
  final DateTime? approvedAt;
  final String? approvedById;
  final String? approvedByRole; // buyer/vendor
  final bool approvedOnBehalf;

  const QuoteModel({
    required this.id,
    required this.quoteNumber,
    this.rfqId, // Now optional
    required this.vendorId,
    this.buyerId, // Now optional
    this.buyerPhone, // For unregistered buyers
    this.buyerTempName, // For unregistered buyers
    this.vendor,
    this.buyer,
    required this.subtotal,
    this.discountPercentage = 0,
    this.discountAmount = 0,
    this.otherCharges = 0,
    this.gstApplicable = true,
    this.gstAmount = 0,
    required this.totalAmount,
    this.validityDays = 7,
    this.paymentTerms,
    this.deliveryTerms,
    required this.status,
    this.items = const [],
    required this.createdAt,
    this.approvedAt,
    this.approvedById,
    this.approvedByRole,
    this.approvedOnBehalf = false,
  });

  // Getter for combined terms
  String? get terms {
    final payment = paymentTerms ?? '';
    final delivery = deliveryTerms ?? '';
    if (payment.isEmpty && delivery.isEmpty) return null;
    return '$payment\n$delivery'.trim();
  }

  // Getter for tax amount
  double get taxAmount => gstAmount;

  // Getter for valid until date
  DateTime get validUntil => createdAt.add(Duration(days: validityDays));

  factory QuoteModel.fromJson(Map<String, dynamic> json) {
    // Handle items - can come as 'quote_items' or 'items'
    List<QuoteItemModel> itemsList = [];
    if (json['quote_items'] != null) {
      try {
        itemsList = (json['quote_items'] as List)
            .map((e) => QuoteItemModel.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (e) {
        print('⚠️ Error parsing quote_items: $e');
        itemsList = [];
      }
    } else if (json['items'] != null) {
      try {
        itemsList = (json['items'] as List)
            .map((e) => QuoteItemModel.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (e) {
        print('⚠️ Error parsing items: $e');
        itemsList = [];
      }
    }

    // Safely parse all fields with null handling
    return QuoteModel(
      id: (json['id'] as String?) ?? '',
      quoteNumber: (json['quote_number'] as String?) ?? 'QT-UNKNOWN',
      rfqId: json['rfq_id'] as String?, // Nullable
      vendorId: (json['vendor_id'] as String?) ?? '',
      buyerId: json['buyer_id'] as String?, // Nullable
      buyerPhone: json['buyer_phone'] as String?, // For unregistered buyers
      buyerTempName: json['buyer_temp_name'] as String?, // For unregistered buyers
      vendor: json['vendor'] != null && json['vendor'] is Map
          ? UserModel.fromJson(json['vendor'] as Map<String, dynamic>) 
          : null,
      buyer: json['buyer'] != null && json['buyer'] is Map
          ? UserModel.fromJson(json['buyer'] as Map<String, dynamic>) 
          : null,
      subtotal: (json['subtotal'] as num?)?.toDouble() ?? 0.0,
      discountPercentage: (json['discount_percentage'] as num?)?.toDouble() ?? 0,
      discountAmount: (json['discount_amount'] as num?)?.toDouble() ?? 0,
      otherCharges: (json['other_charges'] as num?)?.toDouble() ?? 0,
      gstApplicable: json['gst_applicable'] as bool? ?? true,
      gstAmount: (json['gst_amount'] as num?)?.toDouble() ?? 0,
      totalAmount: (json['total_amount'] as num?)?.toDouble() ?? 0.0,
      validityDays: json['validity_days'] as int? ?? 7,
      paymentTerms: json['payment_terms'] as String?,
      deliveryTerms: json['delivery_terms'] as String?,
      status: QuoteStatus.fromString(json['status'] as String? ?? 'sent'),
      items: itemsList,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
      approvedAt: json['approved_at'] != null
          ? DateTime.parse(json['approved_at'] as String)
          : null,
      approvedById: json['approved_by_id'] as String?,
      approvedByRole: json['approved_by_role'] as String?,
      approvedOnBehalf: json['approved_on_behalf'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'quote_number': quoteNumber,
      'rfq_id': rfqId,
      'vendor_id': vendorId,
      'buyer_id': buyerId,
      'buyer_phone': buyerPhone,
      'buyer_temp_name': buyerTempName,
      'subtotal': subtotal,
      'discount_percentage': discountPercentage,
      'discount_amount': discountAmount,
      'other_charges': otherCharges,
      'gst_applicable': gstApplicable,
      'gst_amount': gstAmount,
      'total_amount': totalAmount,
      'validity_days': validityDays,
      'payment_terms': paymentTerms,
      'delivery_terms': deliveryTerms,
      'status': status.value,
      'created_at': createdAt.toIso8601String(),
      'approved_at': approvedAt?.toIso8601String(),
      'approved_by_id': approvedById,
      'approved_by_role': approvedByRole,
      'approved_on_behalf': approvedOnBehalf,
    };
  }

  @override
  List<Object?> get props => [
        id,
        quoteNumber,
        rfqId,
        vendorId,
        buyerId,
        buyerPhone,
        buyerTempName,
        vendor,
        buyer,
        subtotal,
        discountPercentage,
        discountAmount,
        otherCharges,
        gstApplicable,
        gstAmount,
        totalAmount,
        validityDays,
        paymentTerms,
        deliveryTerms,
        status,
        items,
        createdAt,
        approvedAt,
        approvedById,
        approvedByRole,
        approvedOnBehalf,
      ];
}

/// Quote Item model
class QuoteItemModel extends Equatable {
  final String id;
  final String quoteId;
  final String itemId;
  final double quantity;
  final double unitPrice;
  final double totalPrice;
  final double taxRate;
  final ItemModel? item;

  const QuoteItemModel({
    required this.id,
    required this.quoteId,
    required this.itemId,
    required this.quantity,
    required this.unitPrice,
    required this.totalPrice,
    this.taxRate = 0,
    this.item,
  });

  // Getter for total (alias for totalPrice)
  double get total => totalPrice;

  factory QuoteItemModel.fromJson(Map<String, dynamic> json) {
    return QuoteItemModel(
      id: json['id'] as String,
      quoteId: json['quote_id'] as String,
      itemId: json['item_id'] as String,
      quantity: (json['quantity'] as num).toDouble(),
      unitPrice: (json['unit_price'] as num).toDouble(),
      totalPrice: (json['total_price'] as num).toDouble(),
      taxRate: (json['tax_rate'] as num?)?.toDouble() ?? 0,
      item: json['item'] != null ? ItemModel.fromJson(json['item'] as Map<String, dynamic>) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'quote_id': quoteId,
      'item_id': itemId,
      'quantity': quantity,
      'unit_price': unitPrice,
      'total_price': totalPrice,
      'tax_rate': taxRate,
    };
  }

  @override
  List<Object?> get props => [id, quoteId, itemId, quantity, unitPrice, totalPrice, taxRate, item];
}
