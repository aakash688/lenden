import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../core/config/supabase_config.dart';
import '../../../shared/models/item_model.dart';
import '../../notifications/data/enhanced_notification_service.dart';

/// Provider for stock repository
final stockRepositoryProvider = Provider<StockRepository>((ref) {
  return StockRepository(supabase);
});

/// Movement types for stock transactions
enum StockMovementType {
  purchase('purchase'),
  sale('sale'),
  adjustment('adjustment'),
  returnItem('return'),
  damage('damage');

  final String value;
  const StockMovementType(this.value);
}

/// Stock movement model
class StockMovement {
  final String id;
  final String itemId;
  final StockMovementType type;
  final double quantity;
  final String? referenceId; // Links to DC/PO/etc
  final String? referenceType;
  final String? notes;
  final String? createdBy;
  final DateTime createdAt;

  StockMovement({
    required this.id,
    required this.itemId,
    required this.type,
    required this.quantity,
    this.referenceId,
    this.referenceType,
    this.notes,
    this.createdBy,
    required this.createdAt,
  });

  factory StockMovement.fromJson(Map<String, dynamic> json) {
    return StockMovement(
      id: json['id'] as String,
      itemId: json['item_id'] as String,
      type: StockMovementType.values.firstWhere(
        (t) => t.value == json['movement_type'],
        orElse: () => StockMovementType.adjustment,
      ),
      quantity: (json['quantity'] as num).toDouble(),
      referenceId: json['reference_id'] as String?,
      referenceType: json['reference_type'] as String?,
      notes: json['notes'] as String?,
      createdBy: json['created_by'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

/// Stock Repository - Manages inventory tracking
class StockRepository {
  final SupabaseClient _supabase;
  final _uuid = const Uuid();

  StockRepository(this._supabase);

  /// Update stock quantity for an item
  Future<void> updateStock({
    required String itemId,
    required StockMovementType movementType,
    required double quantity,
    String? referenceId,
    String? referenceType,
    String? notes,
    String? userId,
  }) async {
    try {
      print('📦 Updating stock for item: $itemId ($movementType: $quantity)');

      // Get current stock
      final itemResponse = await _supabase
          .from('items')
          .select('stock_quantity, track_stock, low_stock_threshold, name')
          .eq('id', itemId)
          .single();

      final trackStock = itemResponse['track_stock'] as bool? ?? false;

      if (!trackStock) {
        print('ℹ️ Stock tracking disabled for this item');
        return;
      }

      final currentStock = (itemResponse['stock_quantity'] as num?)?.toDouble() ?? 0;
      final lowStockThreshold = _parseNum(itemResponse['low_stock_threshold']) ?? 10;
      final itemName = itemResponse['name'] as String? ?? 'Item';

      // Calculate new stock based on movement type
      double newStock;
      switch (movementType) {
        case StockMovementType.purchase:
        case StockMovementType.returnItem:
          newStock = currentStock + quantity;
          break;
        case StockMovementType.sale:
        case StockMovementType.damage:
          newStock = currentStock - quantity;
          break;
        case StockMovementType.adjustment:
          newStock = quantity; // Direct set
          break;
      }

      // Ensure stock doesn't go negative
      if (newStock < 0) {
        print('⚠️ Warning: Stock would be negative ($newStock). Setting to 0.');
        newStock = 0;
      }

      // Record stock movement
      await _supabase.from('stock_movements').insert({
        'id': _uuid.v4(),
        'item_id': itemId,
        'movement_type': movementType.value,
        'quantity': quantity,
        'reference_id': referenceId,
        'reference_type': referenceType,
        'notes': notes,
        'created_by': userId,
        'created_at': DateTime.now().toIso8601String(),
      });

      final stockStatus = newStock <= 0 ? 'out_of_stock' : 'in_stock';

      // Update item stock + status
      await _supabase.from('items').update({
        'stock_quantity': newStock,
        'stock_status': stockStatus,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', itemId);

      final wasAboveThreshold = currentStock > lowStockThreshold;
      final nowAtOrBelowThreshold = newStock <= lowStockThreshold;
      final wasAboveZero = currentStock > 0;

      if (wasAboveZero && newStock == 0) {
        print('⚠️ OUT OF STOCK: $itemName');
        await EnhancedNotificationService.showInventoryStockAlert(
          title: 'Out of stock: $itemName',
          body:
              'Inventory for "$itemName" is finished. Add stock or record purchases. For shop sales, create an invoice so inventory stays accurate.',
        );
      } else if (lowStockThreshold > 0 &&
          wasAboveThreshold &&
          nowAtOrBelowThreshold &&
          newStock > 0) {
        print(
            '⚠️ THRESHOLD ALERT: $itemName at $newStock (threshold: $lowStockThreshold)');
        await EnhancedNotificationService.showInventoryStockAlert(
          title: 'Low stock: $itemName',
          body:
              'Quantity reached your alert threshold ($lowStockThreshold). Current stock: $newStock.',
        );
      }

      print('✅ Stock updated: $currentStock → $newStock');
    } catch (e) {
      print('❌ Error updating stock: $e');
      throw Exception('Failed to update stock: $e');
    }
  }

  /// Check if sufficient stock is available
  Future<bool> isStockAvailable(String itemId, double requiredQuantity) async {
    try {
      final itemResponse = await _supabase
          .from('items')
          .select('stock_quantity, track_stock')
          .eq('id', itemId)
          .single();

      final trackStock = itemResponse['track_stock'] as bool? ?? false;

      if (!trackStock) {
        return true; // Always available if not tracking
      }

      final currentStock = (itemResponse['stock_quantity'] as num?)?.toDouble() ?? 0;
      return currentStock >= requiredQuantity;
    } catch (e) {
      print('❌ Error checking stock: $e');
      return false;
    }
  }

  /// Get low stock items for a vendor
  Future<List<ItemModel>> getLowStockItems(String vendorId) async {
    try {
      print('📊 Fetching low stock items for vendor: $vendorId');

      // Use raw SQL to compare stock_quantity with low_stock_threshold
      final response = await _supabase
          .from('items')
          .select('*')
          .eq('vendor_id', vendorId)
          .eq('track_stock', true)
          .order('stock_quantity', ascending: true);

      // Filter in Dart to compare stock_quantity <= low_stock_threshold
      final items = (response as List)
          .map((json) => ItemModel.fromJson(json))
          .where((item) => (item.stockQuantity ?? 0) <= (item.lowStockThreshold ?? 10))
          .toList();

      print('✅ Found ${items.length} low stock items');
      return items;
    } catch (e) {
      print('❌ Error fetching low stock items: $e');
      throw Exception('Failed to fetch low stock items: $e');
    }
  }

  /// Get stock history for an item
  Future<List<StockMovement>> getStockHistory(String itemId, {int limit = 50}) async {
    try {
      final response = await _supabase
          .from('stock_movements')
          .select()
          .eq('item_id', itemId)
          .order('created_at', ascending: false)
          .limit(limit);

      return (response as List)
          .map((json) => StockMovement.fromJson(json))
          .toList();
    } catch (e) {
      print('❌ Error fetching stock history: $e');
      throw Exception('Failed to fetch stock history: $e');
    }
  }

  /// Get stock status for multiple items
  Future<Map<String, double>> getStockStatus(List<String> itemIds) async {
    try {
      final response = await _supabase
          .from('items')
          .select('id, stock_quantity')
          .inFilter('id', itemIds);

      return Map.fromEntries(
        (response as List).map((item) => MapEntry(
          item['id'] as String,
          (item['stock_quantity'] as num?)?.toDouble() ?? 0,
        )),
      );
    } catch (e) {
      print('❌ Error fetching stock status: $e');
      return {};
    }
  }

  static double? _parseNum(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return null;
  }
}
