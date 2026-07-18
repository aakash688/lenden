import 'package:equatable/equatable.dart';
import 'item_model.dart';
import 'user_model.dart';

/// RFQ status enum
enum RfqStatus {
  pending('pending'),
  quoted('quoted'),
  approved('approved'),
  rejected('rejected'),
  expired('expired');

  final String value;
  const RfqStatus(this.value);

  static RfqStatus fromString(String value) {
    return RfqStatus.values.firstWhere(
      (status) => status.value == value,
      orElse: () => RfqStatus.pending,
    );
  }
}

/// RFQ model
class RfqModel extends Equatable {
  final String id;
  final String rfqNumber;
  final String buyerId;
  final String vendorId;
  final UserModel? buyer;
  final UserModel? vendor;
  final RfqStatus status;
  final String? notes;
  final List<RfqItemModel> items;
  final DateTime createdAt;

  const RfqModel({
    required this.id,
    required this.rfqNumber,
    required this.buyerId,
    required this.vendorId,
    this.buyer,
    this.vendor,
    required this.status,
    this.notes,
    this.items = const [],
    required this.createdAt,
  });

  factory RfqModel.fromJson(Map<String, dynamic> json) {
    // Handle both 'items' and 'rfq_items' keys (Supabase returns 'rfq_items' by default, but we alias it as 'items' in queries)
    final itemsData = json['items'] ?? json['rfq_items'];
    
    print('📦 RfqModel.fromJson - itemsData: $itemsData');
    print('📦 RfqModel.fromJson - itemsData type: ${itemsData.runtimeType}');
    
    List<RfqItemModel> parsedItems = [];
    if (itemsData != null) {
      if (itemsData is List) {
        print('📦 Parsing ${itemsData.length} RFQ items');
        for (var itemData in itemsData) {
          try {
            if (itemData is Map<String, dynamic>) {
              final item = RfqItemModel.fromJson(itemData);
              print('   ✅ Parsed item: ${item.itemId}, quantity: ${item.quantity}');
              parsedItems.add(item);
            }
          } catch (e, stackTrace) {
            print('⚠️ Error parsing RFQ item: $e');
            print('   Item data: $itemData');
            print('   Stack: $stackTrace');
          }
        }
      } else {
        print('⚠️ itemsData is not a List: ${itemsData.runtimeType}');
      }
    } else {
      print('⚠️ No items data found in RFQ JSON');
    }
    
    print('📦 Final parsed items count: ${parsedItems.length}');
    
    return RfqModel(
      id: json['id'] as String,
      rfqNumber: json['rfq_number'] as String,
      buyerId: json['buyer_id'] as String,
      vendorId: json['vendor_id'] as String,
      buyer: json['buyer'] != null ? UserModel.fromJson(json['buyer'] as Map<String, dynamic>) : null,
      vendor: json['vendor'] != null ? UserModel.fromJson(json['vendor'] as Map<String, dynamic>) : null,
      status: RfqStatus.fromString(json['status'] as String? ?? 'pending'),
      notes: json['notes'] as String?,
      items: parsedItems,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'rfq_number': rfqNumber,
      'buyer_id': buyerId,
      'vendor_id': vendorId,
      'status': status.value,
      'notes': notes,
      'created_at': createdAt.toIso8601String(),
    };
  }

  @override
  List<Object?> get props => [id, rfqNumber, buyerId, vendorId, buyer, vendor, status, notes, items, createdAt];
}

/// RFQ Item model
class RfqItemModel extends Equatable {
  final String id;
  final String rfqId;
  final String itemId;
  final double quantity;
  final String? notes;
  final ItemModel? item; // Joined data

  const RfqItemModel({
    required this.id,
    required this.rfqId,
    required this.itemId,
    required this.quantity,
    this.notes,
    this.item,
  });

  factory RfqItemModel.fromJson(Map<String, dynamic> json) {
    // Parse quantity - handle both numeric and string types
    final quantityValue = json['quantity'];
    double quantity;
    if (quantityValue is num) {
      quantity = quantityValue.toDouble();
    } else if (quantityValue is String) {
      quantity = double.tryParse(quantityValue) ?? 0.0;
    } else {
      print('⚠️ Invalid quantity type: ${quantityValue.runtimeType}, value: $quantityValue');
      quantity = 0.0;
    }
    
    print('📦 RfqItemModel.fromJson - itemId: ${json['item_id']}, quantity: $quantity (from $quantityValue)');
    
    return RfqItemModel(
      id: json['id'] as String,
      rfqId: json['rfq_id'] as String,
      itemId: json['item_id'] as String,
      quantity: quantity,
      notes: json['notes'] as String?,
      item: json['item'] != null ? ItemModel.fromJson(json['item'] as Map<String, dynamic>) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'rfq_id': rfqId,
      'item_id': itemId,
      'quantity': quantity,
      'notes': notes,
    };
  }

  @override
  List<Object?> get props => [id, rfqId, itemId, quantity, notes, item];
}
