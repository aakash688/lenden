import 'package:equatable/equatable.dart';
import 'item_model.dart';

/// Purchase Order status enum
enum PoStatus {
  pendingApproval('pending_approval'),
  approved('approved'),
  rejected('rejected'),
  inProgress('in_progress'),
  completed('completed'),
  cancelled('cancelled');

  final String value;
  const PoStatus(this.value);

  static PoStatus fromString(String value) {
    return PoStatus.values.firstWhere(
      (status) => status.value == value,
      orElse: () => PoStatus.pendingApproval,
    );
  }
}

/// Purchase Order model
class PurchaseOrderModel extends Equatable {
  final String id;
  final String poNumber;
  final String? quoteId;
  final String vendorId;
  final String buyerId;
  final double subtotal;
  final double discountAmount;
  final double otherCharges;
  final double gstAmount;
  final double totalAmount;
  final PoStatus status;
  final String? paymentTerms;
  final String? deliveryTerms;
  final List<PoItemModel> items;
  final DateTime createdAt;

  const PurchaseOrderModel({
    required this.id,
    required this.poNumber,
    this.quoteId,
    required this.vendorId,
    required this.buyerId,
    required this.subtotal,
    this.discountAmount = 0,
    this.otherCharges = 0,
    this.gstAmount = 0,
    required this.totalAmount,
    required this.status,
    this.paymentTerms,
    this.deliveryTerms,
    this.items = const [],
    required this.createdAt,
  });

  factory PurchaseOrderModel.fromJson(Map<String, dynamic> json) {
    return PurchaseOrderModel(
      id: json['id'] as String,
      poNumber: json['po_number'] as String,
      quoteId: json['quote_id'] as String?,
      vendorId: json['vendor_id'] as String,
      buyerId: json['buyer_id'] as String,
      subtotal: (json['subtotal'] as num).toDouble(),
      discountAmount: (json['discount_amount'] as num?)?.toDouble() ?? 0,
      otherCharges: (json['other_charges'] as num?)?.toDouble() ?? 0,
      gstAmount: (json['gst_amount'] as num?)?.toDouble() ?? 0,
      totalAmount: (json['total_amount'] as num).toDouble(),
      status: PoStatus.fromString(json['status'] as String? ?? 'pending_approval'),
      paymentTerms: json['payment_terms'] as String?,
      deliveryTerms: json['delivery_terms'] as String?,
      items: json['items'] != null
          ? (json['items'] as List).map((e) => PoItemModel.fromJson(e as Map<String, dynamic>)).toList()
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
      'gst_amount': gstAmount,
      'total_amount': totalAmount,
      'status': status.value,
      'payment_terms': paymentTerms,
      'delivery_terms': deliveryTerms,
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
        subtotal,
        discountAmount,
        otherCharges,
        gstAmount,
        totalAmount,
        status,
        paymentTerms,
        deliveryTerms,
        items,
        createdAt,
      ];
}

/// PO Item model
class PoItemModel extends Equatable {
  final String id;
  final String poId;
  final String itemId;
  final double quantity;
  final double deliveredQuantity;
  final double unitPrice;
  final double totalPrice;
  final ItemModel? item;

  const PoItemModel({
    required this.id,
    required this.poId,
    required this.itemId,
    required this.quantity,
    this.deliveredQuantity = 0,
    required this.unitPrice,
    required this.totalPrice,
    this.item,
  });

  /// Get pending delivery quantity
  double get pendingQuantity => quantity - deliveredQuantity;

  /// Check if fully delivered
  bool get isFullyDelivered => deliveredQuantity >= quantity;

  factory PoItemModel.fromJson(Map<String, dynamic> json) {
    return PoItemModel(
      id: json['id'] as String,
      poId: json['po_id'] as String,
      itemId: json['item_id'] as String,
      quantity: (json['quantity'] as num).toDouble(),
      deliveredQuantity: (json['delivered_quantity'] as num?)?.toDouble() ?? 0,
      unitPrice: (json['unit_price'] as num).toDouble(),
      totalPrice: (json['total_price'] as num).toDouble(),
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
    };
  }

  @override
  List<Object?> get props => [id, poId, itemId, quantity, deliveredQuantity, unitPrice, totalPrice, item];
}
