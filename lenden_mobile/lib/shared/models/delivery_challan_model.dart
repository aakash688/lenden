import 'package:equatable/equatable.dart';
import 'item_model.dart';

/// Delivery Challan status enum
enum DCStatus {
  pending('pending'),
  inTransit('in_transit'),
  delivered('delivered'),
  cancelled('cancelled');

  final String value;
  const DCStatus(this.value);

  static DCStatus fromString(String value) {
    return DCStatus.values.firstWhere(
      (status) => status.value == value,
      orElse: () => DCStatus.pending,
    );
  }
}

/// Delivery Challan model
class DeliveryChallanModel extends Equatable {
  final String id;
  final String dcNumber;
  final String poId;
  final String vendorId;
  final String? buyerId;  // Nullable for unregistered buyers
  final String? vehicleNumber;
  final String? driverName;
  final String? driverPhone;
  final DateTime? expectedDeliveryAt;
  final String? transportDetails;
  final DCStatus status;
  final DateTime? deliveredAt;
  final String? notes;
  final List<DCItemModel> items;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const DeliveryChallanModel({
    required this.id,
    required this.dcNumber,
    required this.poId,
    required this.vendorId,
    this.buyerId,  // Now optional
    this.vehicleNumber,
    this.driverName,
    this.driverPhone,
    this.expectedDeliveryAt,
    this.transportDetails,
    required this.status,
    this.deliveredAt,
    this.notes,
    this.items = const [],
    required this.createdAt,
    this.updatedAt,
  });

  factory DeliveryChallanModel.fromJson(Map<String, dynamic> json) {
    // Safely handle status field which might be null
    final statusValue = json['status'];
    final statusString = statusValue is String 
        ? statusValue 
        : (statusValue?.toString() ?? 'pending');
    
    return DeliveryChallanModel(
      id: (json['id'] as String?) ?? '',
      dcNumber: (json['dc_number'] as String?) ?? 'DC-UNKNOWN',
      poId: (json['po_id'] as String?) ?? '',
      vendorId: (json['vendor_id'] as String?) ?? '',
      buyerId: json['buyer_id'] as String?,  // Now nullable
      vehicleNumber: json['vehicle_number'] as String?,
      driverName: json['driver_name'] as String?,
      driverPhone: json['driver_phone'] as String?,
      expectedDeliveryAt: json['expected_delivery_at'] != null
          ? DateTime.parse(json['expected_delivery_at'] as String)
          : null,
      transportDetails: json['transport_details'] as String?,
      status: DCStatus.fromString(statusString),
      deliveredAt: json['delivered_at'] != null 
          ? DateTime.parse(json['delivered_at'] as String) 
          : null,
      notes: json['notes'] as String?,
      items: json['dc_items'] != null
          ? (json['dc_items'] as List).map((e) => DCItemModel.fromJson(e as Map<String, dynamic>)).toList()
          : [],
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : null,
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
      'transport_details': transportDetails,
      'status': status.value,
      'delivered_at': deliveredAt?.toIso8601String(),
      'notes': notes,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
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
        transportDetails,
        status,
        deliveredAt,
        notes,
        items,
        createdAt,
        updatedAt,
      ];
}

/// Delivery Challan Item model
class DCItemModel extends Equatable {
  final String id;
  final String dcId;
  final String itemId;
  final double quantity;
  final ItemModel? item;

  const DCItemModel({
    required this.id,
    required this.dcId,
    required this.itemId,
    required this.quantity,
    this.item,
  });

  factory DCItemModel.fromJson(Map<String, dynamic> json) {
    return DCItemModel(
      id: (json['id'] as String?) ?? '',
      dcId: (json['dc_id'] as String?) ?? '',
      itemId: (json['item_id'] as String?) ?? '',
      quantity: (json['quantity'] as num).toDouble(),
      item: json['item'] != null 
          ? ItemModel.fromJson(json['item'] as Map<String, dynamic>) 
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'dc_id': dcId,
      'item_id': itemId,
      'quantity': quantity,
    };
  }

  @override
  List<Object?> get props => [id, dcId, itemId, quantity, item];
}
