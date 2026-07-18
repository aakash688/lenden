import 'package:equatable/equatable.dart';
import 'item_model.dart';
import 'user_model.dart';

/// Purchase Order status enum
enum POStatus {
  pending('pending'),
  approved('approved'),
  inProgress('in_progress'),
  partiallyCompleted('partially_completed'),
  dispatched('dispatched'),
  completed('completed'),
  cancelled('cancelled');

  final String value;
  const POStatus(this.value);

  static POStatus fromString(String value) {
    // Backward-compat mappings (older app/db values)
    if (value == 'accepted') return POStatus.approved;
    if (value == 'rejected') return POStatus.cancelled;
    return POStatus.values.firstWhere(
      (status) => status.value == value,
      orElse: () => POStatus.pending,
    );
  }
}

/// Purchase Order model
class PurchaseOrderModel extends Equatable {
  final String id;
  final String poNumber;
  final String quoteId;
  final String vendorId;
  final String? buyerId;  // Nullable for unregistered buyers
  final UserModel? vendor;
  final UserModel? buyer;
  final double subtotal;
  final double discountAmount;
  final double otherCharges;
  final bool gstApplicable;
  final double gstAmount;
  final double totalAmount;
  final String? paymentTerms;
  final String? deliveryTerms;
  final POStatus status;
  final List<POItemModel> items;
  final DateTime createdAt;

  const PurchaseOrderModel({
    required this.id,
    required this.poNumber,
    required this.quoteId,
    required this.vendorId,
    this.buyerId,  // Now optional
    this.vendor,
    this.buyer,
    required this.subtotal,
    this.discountAmount = 0,
    this.otherCharges = 0,
    this.gstApplicable = true,
    this.gstAmount = 0,
    required this.totalAmount,
    this.paymentTerms,
    this.deliveryTerms,
    required this.status,
    this.items = const [],
    required this.createdAt,
  });

  /// Get tax amount (alias for gstAmount)
  double get taxAmount => gstAmount;

  factory PurchaseOrderModel.fromJson(Map<String, dynamic> json) {
    return PurchaseOrderModel(
      id: json['id'] as String,
      poNumber: json['po_number'] as String,
      quoteId: json['quote_id'] as String,
      vendorId: json['vendor_id'] as String,
      buyerId: json['buyer_id'] as String?,  // Now nullable
      vendor: json['vendor'] != null ? UserModel.fromJson(json['vendor'] as Map<String, dynamic>) : null,
      buyer: json['buyer'] != null ? UserModel.fromJson(json['buyer'] as Map<String, dynamic>) : null,
      subtotal: (json['subtotal'] as num).toDouble(),
      discountAmount: (json['discount_amount'] as num?)?.toDouble() ?? 0,
      otherCharges: (json['other_charges'] as num?)?.toDouble() ?? 0,
      gstApplicable: json['gst_applicable'] as bool? ?? true,
      gstAmount: (json['gst_amount'] as num?)?.toDouble() ?? 0,
      totalAmount: (json['total_amount'] as num).toDouble(),
      paymentTerms: json['payment_terms'] as String?,
      deliveryTerms: json['delivery_terms'] as String?,
      status: POStatus.fromString(json['status'] as String? ?? 'pending'),
      items: json['items'] != null || json['po_items'] != null
          ? ((json['items'] ?? json['po_items']) as List).map((e) => POItemModel.fromJson(e as Map<String, dynamic>)).toList()
          : [],
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'po_number': poNumber,
      'quote_id': quoteId,
      'vendor_id': vendorId,
      'buyer_id': buyerId,
      'subtotal': subtotal,
      'discount_amount': discountAmount,
      'other_charges': otherCharges,
      'gst_applicable': gstApplicable,
      'gst_amount': gstAmount,
      'total_amount': totalAmount,
      'payment_terms': paymentTerms,
      'delivery_terms': deliveryTerms,
      'status': status.value,
      'created_at': createdAt.toIso8601String(),
    };
  }

  @override
  List<Object?> get props => [
        id,
        poNumber,
        quoteId,
        vendorId,
        buyerId,
        vendor,
        buyer,
        subtotal,
        discountAmount,
        otherCharges,
        gstApplicable,
        gstAmount,
        totalAmount,
        paymentTerms,
        deliveryTerms,
        status,
        items,
        createdAt,
      ];
}

/// Purchase Order Item model
class POItemModel extends Equatable {
  final String id;
  final String poId;
  final String itemId;
  final double quantity;
  final double deliveredQuantity;
  final double unitPrice;
  final double totalPrice;
  final double taxRate;
  final ItemModel? item;

  const POItemModel({
    required this.id,
    required this.poId,
    required this.itemId,
    required this.quantity,
    this.deliveredQuantity = 0,
    required this.unitPrice,
    required this.totalPrice,
    this.taxRate = 0,
    this.item,
  });

  /// Get total (alias for totalPrice)
  double get total => totalPrice;

  /// Get item name from nested item or empty string
  String get itemName => item?.name ?? '';

  /// Get item unit from nested item or empty string
  String get unit => item?.unit ?? '';

  factory POItemModel.fromJson(Map<String, dynamic> json) {
    return POItemModel(
      id: json['id'] as String,
      poId: json['po_id'] as String,
      itemId: json['item_id'] as String,
      quantity: (json['quantity'] as num).toDouble(),
      deliveredQuantity: (json['delivered_quantity'] as num?)?.toDouble() ?? 0,
      unitPrice: (json['unit_price'] as num).toDouble(),
      totalPrice: (json['total_price'] as num).toDouble(),
      taxRate: (json['tax_rate'] as num?)?.toDouble() ?? 0,
      item: json['item'] != null ? ItemModel.fromJson(json['item'] as Map<String, dynamic>) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'po_id': poId,
      'item_id': itemId,
      'quantity': quantity,
      'delivered_quantity': deliveredQuantity,
      'unit_price': unitPrice,
      'total_price': totalPrice,
      'tax_rate': taxRate,
    };
  }

  @override
  List<Object?> get props => [id, poId, itemId, quantity, deliveredQuantity, unitPrice, totalPrice, taxRate, item];
}
