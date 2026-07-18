import 'package:equatable/equatable.dart';
import 'item_model.dart';
import 'user_model.dart';

/// Invoice status enum
enum InvoiceStatus {
  unpaid('unpaid'),
  partiallyPaid('partially_paid'),
  paid('paid'),
  overdue('overdue');

  final String value;
  const InvoiceStatus(this.value);

  static InvoiceStatus fromString(String value) {
    return InvoiceStatus.values.firstWhere(
      (status) => status.value == value,
      orElse: () => InvoiceStatus.unpaid,
    );
  }
}

/// Delivery Challan status enum
enum DcStatus {
  inTransit('in_transit'),
  delivered('delivered'),
  cancelled('cancelled');

  final String value;
  const DcStatus(this.value);

  static DcStatus fromString(String value) {
    return DcStatus.values.firstWhere(
      (status) => status.value == value,
      orElse: () => DcStatus.inTransit,
    );
  }
}

/// Delivery Challan model
class DeliveryChallanModel extends Equatable {
  final String id;
  final String dcNumber;
  final String poId;
  final String vendorId;
  final String buyerId;
  final String? vehicleNumber;
  final String? driverName;
  final String? driverPhone;
  final DateTime? expectedDeliveryAt;
  final DcStatus status;
  final DateTime? deliveredAt;
  final DateTime createdAt;

  const DeliveryChallanModel({
    required this.id,
    required this.dcNumber,
    required this.poId,
    required this.vendorId,
    required this.buyerId,
    this.vehicleNumber,
    this.driverName,
    this.driverPhone,
    this.expectedDeliveryAt,
    required this.status,
    this.deliveredAt,
    required this.createdAt,
  });

  factory DeliveryChallanModel.fromJson(Map<String, dynamic> json) {
    return DeliveryChallanModel(
      id: json['id'] as String,
      dcNumber: json['dc_number'] as String,
      poId: json['po_id'] as String,
      vendorId: json['vendor_id'] as String,
      buyerId: json['buyer_id'] as String,
      vehicleNumber: json['vehicle_number'] as String?,
      driverName: json['driver_name'] as String?,
      driverPhone: json['driver_phone'] as String?,
      expectedDeliveryAt: json['expected_delivery_at'] != null
          ? DateTime.parse(json['expected_delivery_at'] as String)
          : null,
      status: DcStatus.fromString(json['status'] as String? ?? 'in_transit'),
      deliveredAt: json['delivered_at'] != null ? DateTime.parse(json['delivered_at'] as String) : null,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'dc_number': dcNumber,
      'po_id': poId,
      'vendor_id': vendorId,
      'buyer_id': buyerId,
      'vehicle_number': vehicleNumber,
      'driver_name': driverName,
      'driver_phone': driverPhone,
      'expected_delivery_at': expectedDeliveryAt?.toIso8601String(),
      'status': status.value,
      'delivered_at': deliveredAt?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
    };
  }

  @override
  List<Object?> get props => [
        id,
        dcNumber,
        poId,
        vendorId,
        buyerId,
        vehicleNumber,
        driverName,
        driverPhone,
        expectedDeliveryAt,
        status,
        deliveredAt,
        createdAt,
      ];
}

/// Invoice model
class InvoiceModel extends Equatable {
  final String id;
  final String invoiceNumber;
  final String? poId;
  final String? dcId;
  final String vendorId;
  final String buyerId;
  final UserModel? vendor;
  final UserModel? buyer;
  final double subtotal;
  final double discountAmount;
  final double otherCharges;
  final bool gstApplicable;
  final double cgstAmount;
  final double sgstAmount;
  final double igstAmount;
  final double totalAmount;
  final DateTime? dueDate;
  final InvoiceStatus status;
  final double paidAmount;
  final String? notes;
  final List<InvoiceItemModel> items;
  final DateTime createdAt;

  const InvoiceModel({
    required this.id,
    required this.invoiceNumber,
    this.poId,
    this.dcId,
    required this.vendorId,
    required this.buyerId,
    this.vendor,
    this.buyer,
    required this.subtotal,
    this.discountAmount = 0,
    this.otherCharges = 0,
    this.gstApplicable = true,
    this.cgstAmount = 0,
    this.sgstAmount = 0,
    this.igstAmount = 0,
    required this.totalAmount,
    this.dueDate,
    required this.status,
    this.paidAmount = 0,
    this.notes,
    this.items = const [],
    required this.createdAt,
  });

  /// Get outstanding amount
  double get outstandingAmount => totalAmount - paidAmount;

  /// Check if fully paid
  bool get isPaid => status == InvoiceStatus.paid;

  /// Check if overdue
  bool get isOverdue => status == InvoiceStatus.overdue;

  /// Get total tax amount
  double get taxAmount => cgstAmount + sgstAmount + igstAmount;

  factory InvoiceModel.fromJson(Map<String, dynamic> json) {
    // Handle items list - can come as 'invoice_items' or 'items'
    List<InvoiceItemModel> itemsList = [];
    if (json['invoice_items'] != null) {
      try {
        itemsList = (json['invoice_items'] as List)
            .map((e) => InvoiceItemModel.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (e) {
        print('⚠️ Error parsing invoice_items: $e');
        itemsList = [];
      }
    } else if (json['items'] != null) {
      try {
        itemsList = (json['items'] as List)
            .map((e) => InvoiceItemModel.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (e) {
        print('⚠️ Error parsing items: $e');
        itemsList = [];
      }
    }

    return InvoiceModel(
      id: json['id'] as String,
      invoiceNumber: json['invoice_number'] as String,
      poId: json['po_id'] as String?,
      dcId: json['dc_id'] as String?,
      vendorId: json['vendor_id'] as String,
      buyerId: json['buyer_id'] as String,
      vendor: json['vendor'] != null ? UserModel.fromJson(json['vendor'] as Map<String, dynamic>) : null,
      buyer: json['buyer'] != null ? UserModel.fromJson(json['buyer'] as Map<String, dynamic>) : null,
      subtotal: (json['subtotal'] as num).toDouble(),
      discountAmount: (json['discount_amount'] as num?)?.toDouble() ?? 0,
      otherCharges: (json['other_charges'] as num?)?.toDouble() ?? 0,
      gstApplicable: json['gst_applicable'] as bool? ?? true,
      cgstAmount: (json['cgst_amount'] as num?)?.toDouble() ?? 0,
      sgstAmount: (json['sgst_amount'] as num?)?.toDouble() ?? 0,
      igstAmount: (json['igst_amount'] as num?)?.toDouble() ?? 0,
      totalAmount: (json['total_amount'] as num).toDouble(),
      dueDate: json['due_date'] != null ? DateTime.parse(json['due_date'] as String) : null,
      status: InvoiceStatus.fromString(json['status'] as String? ?? 'unpaid'),
      paidAmount: (json['paid_amount'] as num?)?.toDouble() ?? 0,
      notes: json['notes'] as String?,
      items: itemsList,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'invoice_number': invoiceNumber,
      'po_id': poId,
      'dc_id': dcId,
      'vendor_id': vendorId,
      'buyer_id': buyerId,
      'subtotal': subtotal,
      'discount_amount': discountAmount,
      'other_charges': otherCharges,
      'gst_applicable': gstApplicable,
      'cgst_amount': cgstAmount,
      'sgst_amount': sgstAmount,
      'igst_amount': igstAmount,
      'total_amount': totalAmount,
      'due_date': dueDate?.toIso8601String(),
      'status': status.value,
      'paid_amount': paidAmount,
      'notes': notes,
      'created_at': createdAt.toIso8601String(),
    };
  }

  @override
  List<Object?> get props => [
        id,
        invoiceNumber,
        poId,
        dcId,
        vendorId,
        buyerId,
        vendor,
        buyer,
        subtotal,
        discountAmount,
        otherCharges,
        gstApplicable,
        cgstAmount,
        sgstAmount,
        igstAmount,
        totalAmount,
        dueDate,
        status,
        paidAmount,
        notes,
        items,
        createdAt,
      ];
}

/// Invoice Item model
class InvoiceItemModel extends Equatable {
  final String id;
  final String invoiceId;
  final String itemId;
  final double quantity;
  final double unitPrice;
  final double totalPrice;
  final double taxRate;
  final ItemModel? item;

  const InvoiceItemModel({
    required this.id,
    required this.invoiceId,
    required this.itemId,
    required this.quantity,
    required this.unitPrice,
    required this.totalPrice,
    this.taxRate = 0,
    this.item,
  });

  /// Get total (alias for totalPrice)
  double get total => totalPrice;

  factory InvoiceItemModel.fromJson(Map<String, dynamic> json) {
    return InvoiceItemModel(
      id: json['id'] as String,
      invoiceId: json['invoice_id'] as String,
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
      'invoice_id': invoiceId,
      'item_id': itemId,
      'quantity': quantity,
      'unit_price': unitPrice,
      'total_price': totalPrice,
      'tax_rate': taxRate,
    };
  }

  @override
  List<Object?> get props => [id, invoiceId, itemId, quantity, unitPrice, totalPrice, taxRate, item];
}
