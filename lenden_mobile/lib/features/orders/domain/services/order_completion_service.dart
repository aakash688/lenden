import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../../shared/models/purchase_order_model.dart';
import '../../../../shared/models/delivery_challan_model.dart' as dc;
import '../../../invoices/data/invoice_repository.dart';
import '../../../invoices/presentation/providers/invoice_provider.dart';
import '../../../chat/domain/services/chat_notification_service.dart';
import '../../data/orders_repository.dart';
import '../../presentation/providers/orders_provider.dart';

/// Provider for order completion service
final orderCompletionServiceProvider = Provider<OrderCompletionService>((ref) {
  final ordersRepo = ref.read(ordersRepositoryProvider);
  final invoiceRepo = ref.read(invoiceRepositoryProvider);
  final chatNotificationService = ref.read(chatNotificationServiceProvider);
  return OrderCompletionService(supabase, ordersRepo, invoiceRepo, chatNotificationService);
});

/// Order Completion Service
/// Automatically handles PO completion logic and invoice generation
class OrderCompletionService {
  final SupabaseClient _supabase;
  final OrdersRepository _ordersRepo;
  final InvoiceRepository _invoiceRepo;
  final ChatNotificationService _chatNotificationService;

  OrderCompletionService(
    this._supabase,
    this._ordersRepo,
    this._invoiceRepo,
    this._chatNotificationService,
  );

  /// Check PO completion status after DC creation
  Future<void> checkPOCompletion(String poId) async {
    try {
      print('🔍 Checking PO completion: $poId');

      // Fetch PO with all items
      final po = await _ordersRepo.getPOById(poId);

      // Fetch all DCs for this PO
      final dcsResponse = await _supabase
          .from('delivery_challans')
          .select('*, dc_items(*)')
          .eq('po_id', poId);

      final dcs = (dcsResponse as List)
          .map((json) => dc.DeliveryChallanModel.fromJson(json))
          .toList();

      // Calculate delivered quantities per item
      final deliveredQuantities = <String, double>{};
      for (final dcItem in dcs) {
        // Access DC items from the model
        final dcItemsList = dcItem.items;
        for (final item in dcItemsList) {
          deliveredQuantities[item.itemId] =
              (deliveredQuantities[item.itemId] ?? 0) + item.quantity;
        }
      }

      // Check completion status
      bool allFullyDelivered = true;
      bool somePartiallyDelivered = false;
      int totalItems = po.items.length;
      int fullyDeliveredItems = 0;

      for (final poItem in po.items) {
        final delivered = deliveredQuantities[poItem.itemId] ?? 0;

        if (delivered == 0) {
          allFullyDelivered = false;
        } else if (delivered < poItem.quantity) {
          allFullyDelivered = false;
          somePartiallyDelivered = true;
        } else {
          fullyDeliveredItems++;
        }
      }

      // Calculate completion percentage
      final completionPercentage =
          ((fullyDeliveredItems / totalItems) * 100).round();

      // Determine new status
      POStatus newStatus;
      if (allFullyDelivered) {
        newStatus = POStatus.completed;
        print('✅ PO fully completed!');
      } else if (somePartiallyDelivered || fullyDeliveredItems > 0) {
        newStatus = POStatus.partiallyCompleted;
        print('⏳ PO partially completed ($completionPercentage%)');
      } else {
        // If at least one item is delivered (but none fully), keep in_progress.
        // Otherwise keep approved.
        final anyDelivered = deliveredQuantities.values.any((q) => q > 0);
        newStatus = anyDelivered ? POStatus.inProgress : POStatus.approved;
        print('🔄 PO ${newStatus.value}');
      }

      // Update PO status and completion percentage
      await _supabase.from('purchase_orders').update({
        'status': newStatus.value,
        'completion_percentage': completionPercentage,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', poId);

      // Send status update notification
      await _chatNotificationService.onPOStatusChanged(
        po,
        po.status.value,
        newStatus.value,
      );

      // If completed, auto-generate invoice
      if (allFullyDelivered) {
        await autoGenerateInvoice(po);
      }

      print('✅ PO completion check done: ${newStatus.value}');
    } catch (e) {
      print('❌ Error checking PO completion: $e');
    }
  }

  /// Auto-generate invoice when PO is completed
  Future<void> autoGenerateInvoice(PurchaseOrderModel po) async {
    try {
      print('📄 Auto-generating invoice for completed PO: ${po.poNumber}');

      // Check if invoice already exists manually
      final existingInvoices = await _supabase
          .from('invoices')
          .select('id')
          .eq('po_id', po.id)
          .maybeSingle();

      if (existingInvoices != null) {
        print('ℹ️ Invoice already exists for this PO');
        return;
      }

      // Generate invoice
      final invoice = await _invoiceRepo.generateInvoiceFromPO(poId: po.id);

      // Mark PO as auto-invoice generated
      await _supabase
          .from('purchase_orders')
          .update({'auto_invoice_generated': true}).eq('id', po.id);

      // Send notification
      await _chatNotificationService.onInvoiceGenerated(invoice, po);

      print('✅ Invoice auto-generated: ${invoice.invoiceNumber}');
    } catch (e) {
      print('❌ Error auto-generating invoice: $e');
      // Don't throw - invoice can be created manually later
    }
  }
}
