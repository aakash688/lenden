import 'package:equatable/equatable.dart';

/// Stock status enum
enum StockStatus {
  inStock('in_stock'),
  outOfStock('out_of_stock');

  final String value;
  const StockStatus(this.value);

  static StockStatus fromString(String value) {
    return StockStatus.values.firstWhere(
      (status) => status.value == value,
      orElse: () => StockStatus.inStock,
    );
  }
}

/// Item model (catalog/product)
class ItemModel extends Equatable {
  final String id;
  final String vendorId;
  final String? categoryId;
  final String name;
  final String? description;
  final String unit;
  final String? hsnCode;
  final double gstPercentage;
  final String? sku;
  final StockStatus stockStatus;
  final double minOrderQty;
  final List<String> images;
  final DateTime createdAt;
  final DateTime updatedAt;
  // Phase 6: Stock Management fields
  final double? stockQuantity;
  final double? lowStockThreshold;
  final bool trackStock;
  final double? reorderQuantity;
  // Phase 3: Cart & Pricing fields
  final double? price;

  const ItemModel({
    required this.id,
    required this.vendorId,
    this.categoryId,
    required this.name,
    this.description,
    required this.unit,
    this.hsnCode,
    this.gstPercentage = 0,
    this.sku,
    this.stockStatus = StockStatus.inStock,
    this.minOrderQty = 1,
    this.images = const [],
    required this.createdAt,
    required this.updatedAt,
    this.stockQuantity,
    this.lowStockThreshold,
    this.trackStock = false,
    this.reorderQuantity,
    this.price,
  });

  /// Check if item is in stock
  bool get isInStock => stockStatus == StockStatus.inStock;

  /// Get primary image
  String? get primaryImage => images.isNotEmpty ? images.first : null;

  /// Create from JSON
  factory ItemModel.fromJson(Map<String, dynamic> json) {
    return ItemModel(
      id: json['id'] as String,
      vendorId: json['vendor_id'] as String,
      categoryId: json['category_id'] as String?,
      name: json['name'] as String,
      description: json['description'] as String?,
      unit: json['unit'] as String,
      hsnCode: json['hsn_code'] as String?,
      gstPercentage: (json['gst_percentage'] as num?)?.toDouble() ?? 0,
      sku: json['sku'] as String?,
      stockStatus: StockStatus.fromString(json['stock_status'] as String? ?? 'in_stock'),
      minOrderQty: (json['min_order_qty'] as num?)?.toDouble() ?? 1,
      images: json['images'] != null
          ? (json['images'] is List
              ? List<String>.from(json['images'] as List)
              : [])
          : [],
      createdAt: json['created_at'] != null 
          ? DateTime.parse(json['created_at'] as String) 
          : DateTime.now(),
      updatedAt: json['updated_at'] != null 
          ? DateTime.parse(json['updated_at'] as String) 
          : DateTime.now(),
      stockQuantity: (json['stock_quantity'] as num?)?.toDouble(),
      lowStockThreshold: (json['low_stock_threshold'] as num?)?.toDouble(),
      trackStock: json['track_stock'] as bool? ?? false,
      reorderQuantity: (json['reorder_quantity'] as num?)?.toDouble(),
      price: (json['price'] as num?)?.toDouble(),
    );
  }

  /// Convert to JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'vendor_id': vendorId,
      'category_id': categoryId,
      'name': name,
      'description': description,
      'unit': unit,
      'hsn_code': hsnCode,
      'gst_percentage': gstPercentage,
      'sku': sku,
      'stock_status': stockStatus.value,
      'min_order_qty': minOrderQty,
      'images': images,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      'stock_quantity': stockQuantity,
      'low_stock_threshold': lowStockThreshold,
      'track_stock': trackStock,
      'reorder_quantity': reorderQuantity,
      'price': price,
    };
  }

  /// Copy with
  ItemModel copyWith({
    String? id,
    String? vendorId,
    String? categoryId,
    String? name,
    String? description,
    String? unit,
    String? hsnCode,
    double? gstPercentage,
    String? sku,
    StockStatus? stockStatus,
    double? minOrderQty,
    List<String>? images,
    DateTime? createdAt,
    DateTime? updatedAt,
    double? stockQuantity,
    double? lowStockThreshold,
    bool? trackStock,
    double? reorderQuantity,
    double? price,
  }) {
    return ItemModel(
      id: id ?? this.id,
      vendorId: vendorId ?? this.vendorId,
      categoryId: categoryId ?? this.categoryId,
      name: name ?? this.name,
      description: description ?? this.description,
      unit: unit ?? this.unit,
      hsnCode: hsnCode ?? this.hsnCode,
      gstPercentage: gstPercentage ?? this.gstPercentage,
      sku: sku ?? this.sku,
      stockStatus: stockStatus ?? this.stockStatus,
      minOrderQty: minOrderQty ?? this.minOrderQty,
      images: images ?? this.images,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      stockQuantity: stockQuantity ?? this.stockQuantity,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      trackStock: trackStock ?? this.trackStock,
      reorderQuantity: reorderQuantity ?? this.reorderQuantity,
      price: price ?? this.price,
    );
  }

  @override
  List<Object?> get props => [
        id,
        vendorId,
        categoryId,
        name,
        description,
        unit,
        hsnCode,
        gstPercentage,
        sku,
        stockStatus,
        minOrderQty,
        images,
        createdAt,
        updatedAt,
        stockQuantity,
        lowStockThreshold,
        trackStock,
        reorderQuantity,
        price,
      ];
}

/// Category model
class CategoryModel extends Equatable {
  final String id;
  final String name;
  final String? icon;
  final String? description;
  final DateTime createdAt;

  const CategoryModel({
    required this.id,
    required this.name,
    this.icon,
    this.description,
    required this.createdAt,
  });

  /// Create from JSON
  factory CategoryModel.fromJson(Map<String, dynamic> json) {
    return CategoryModel(
      id: json['id'] as String,
      name: json['name'] as String,
      icon: json['icon'] as String?,
      description: json['description'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  /// Convert to JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'icon': icon,
      'description': description,
      'created_at': createdAt.toIso8601String(),
    };
  }

  @override
  List<Object?> get props => [id, name, icon, description, createdAt];
}
