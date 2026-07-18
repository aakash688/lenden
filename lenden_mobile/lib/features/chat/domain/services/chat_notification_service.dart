import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../../shared/models/chat_message_model.dart';
import '../../../../shared/models/rfq_model.dart';
import '../../../../shared/models/quote_model.dart';
import '../../../../shared/models/purchase_order_model.dart';
import '../../../../shared/models/delivery_challan_model.dart';
import '../../../../shared/models/invoice_model.dart' hide DeliveryChallanModel;
import '../../../../shared/models/payment_model.dart';
import '../../../../core/config/supabase_config.dart';
import '../../data/chat_repository.dart';

/// Provider for chat repository
final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository(supabase);
});

/// Provider for chat notification service
final chatNotificationServiceProvider = Provider<ChatNotificationService>((ref) {
  final chatRepo = ref.read(chatRepositoryProvider);
  return ChatNotificationService(supabase, chatRepo);
});

/// Chat Notification Service - THE CORE SERVICE
/// Auto-creates chat messages for every business transaction
class ChatNotificationService {
  final SupabaseClient _supabase;
  final ChatRepository _chatRepo;
  ChatNotificationService(this._supabase, this._chatRepo);

  /// Called when RFQ is created
  Future<void> onRFQCreated(RfqModel rfq) async {
    try {
      print('🔔 RFQ Created: ${rfq.rfqNumber}');

      // Get or create chat between buyer and vendor
      final chatId = await _getOrCreateChat(rfq.buyerId, rfq.vendorId);

      // Create RFQ message in chat
      await _chatRepo.createTransactionMessage(
        chatId: chatId,
        senderId: rfq.buyerId,
        type: MessageType.rfq,
        referenceId: rfq.id,
        referenceType: 'rfq',
        metadata: {
          'number': rfq.rfqNumber,
          'itemCount': rfq.items.length,
        },
      );

      print('✅ RFQ notification sent');
    } catch (e) {
      print('❌ Error in onRFQCreated: $e');
    }
  }

  /// Called when Quote is sent
  Future<void> onQuoteSent(QuoteModel quote) async {
    try {
      print('🔔 Quote Sent: ${quote.quoteNumber}');

      // Get chat ID
      final chatId = await _getOrCreateChat(quote.vendorId, quote.buyerId ?? '');

      // Create quote message in chat
      await _chatRepo.createTransactionMessage(
        chatId: chatId,
        senderId: quote.vendorId,
        type: MessageType.quote,
        referenceId: quote.id,
        referenceType: 'quote',
        metadata: {
          'number': quote.quoteNumber,
          'itemCount': quote.items.length,
          'total': quote.totalAmount,
          'validUntil': quote.validUntil.toIso8601String(),
          // Used by the chat bubble to hide Accept/Reject after decision
          'status': quote.status.value,
          'statusChangedAt': quote.createdAt.toIso8601String(),
        },
      );

      print('✅ Quote notification sent');
    } catch (e) {
      print('❌ Error in onQuoteSent: $e');
    }
  }

  /// Called when Quote is approved
  Future<void> onQuoteApproved(QuoteModel quote, PurchaseOrderModel po) async {
    try {
      print('🔔 Quote Approved: ${quote.quoteNumber}');

      final chatId = await _getOrCreateChat(quote.vendorId, quote.buyerId ?? '');

      // Check if status update message already exists for this quote
      final existingMessages = await _chatRepo.getMessages(chatId);
      final hasExistingStatusUpdate = existingMessages.any((msg) =>
          msg.type == MessageType.statusUpdate &&
          msg.referenceId == quote.id &&
          msg.referenceType == 'quote' &&
          msg.metadata?['action'] == 'quote_approved');

      // Only create status update if it doesn't already exist
      if (!hasExistingStatusUpdate) {
        await _chatRepo.createTransactionMessage(
          chatId: chatId,
          senderId: quote.buyerId ?? 'system',
          type: MessageType.statusUpdate,
          referenceId: quote.id,
          referenceType: 'quote',
          metadata: {
            'message': 'Quote #${quote.quoteNumber} accepted',
            'action': 'quote_approved',
          },
        );
        print('✅ Status update message created for quote approval');
      } else {
        print('⚠️ Status update message already exists, skipping duplicate');
      }

      // Create PO message
      await _chatRepo.createTransactionMessage(
        chatId: chatId,
        senderId: 'system',
        type: MessageType.po,
        referenceId: po.id,
        referenceType: 'po',
        metadata: {
          'number': po.poNumber,
          'total': po.totalAmount,
        },
      );

      print('✅ Quote approval notifications sent');
    } catch (e) {
      print('❌ Error in onQuoteApproved: $e');
    }
  }

  /// Called when PO status changes
  Future<void> onPOStatusChanged(
    PurchaseOrderModel po,
    String oldStatus,
    String newStatus,
  ) async {
    try {
      print('🔔 PO Status Changed: ${po.poNumber} → $newStatus');

      final chatId = await _getOrCreateChat(po.vendorId, po.buyerId ?? '');

      // Create status update message
      await _chatRepo.createTransactionMessage(
        chatId: chatId,
        senderId: 'system',
        type: MessageType.statusUpdate,
        referenceId: po.id,
        referenceType: 'po',
        metadata: {
          'message': 'PO #${po.poNumber} status: $oldStatus → $newStatus',
          'oldStatus': oldStatus,
          'newStatus': newStatus,
        },
      );

      print('✅ PO status update notification sent');
    } catch (e) {
      print('❌ Error in onPOStatusChanged: $e');
    }
  }

  /// Called when DC is created
  Future<void> onDCCreated(DeliveryChallanModel dc, PurchaseOrderModel po) async {
    try {
      print('🔔 DC Created: ${dc.dcNumber}');

      final chatId = await _getOrCreateChat(po.vendorId, po.buyerId ?? '');

      // Create DC message
      await _chatRepo.createTransactionMessage(
        chatId: chatId,
        senderId: po.vendorId,
        type: MessageType.dc,
        referenceId: dc.id,
        referenceType: 'dc',
        metadata: {
          'number': dc.dcNumber,
          'poNumber': po.poNumber,
          'itemCount': dc.items.length,
          'status': dc.status.value,
        },
      );

      print('✅ DC notification sent');
    } catch (e) {
      print('❌ Error in onDCCreated: $e');
    }
  }

  /// Called when Invoice is generated
  Future<void> onInvoiceGenerated(InvoiceModel invoice, PurchaseOrderModel po) async {
    try {
      print('🔔 Invoice Generated: ${invoice.invoiceNumber}');

      final chatId = await _getOrCreateChat(invoice.vendorId, invoice.buyerId);

      // Create invoice message
      await _chatRepo.createTransactionMessage(
        chatId: chatId,
        senderId: invoice.vendorId,
        type: MessageType.invoice,
        referenceId: invoice.id,
        referenceType: 'invoice',
        metadata: {
          'number': invoice.invoiceNumber,
          'poNumber': po.poNumber,
          'total': invoice.totalAmount,
          'dueDate': invoice.dueDate?.toIso8601String(),
        },
      );

      print('✅ Invoice notification sent');
    } catch (e) {
      print('❌ Error in onInvoiceGenerated: $e');
    }
  }

  /// Called when Payment is recorded
  Future<void> onPaymentReceived(PaymentModel payment, InvoiceModel invoice) async {
    try {
      print('🔔 Payment Received: ${payment.paymentNumber}');

      final chatId = await _getOrCreateChat(invoice.vendorId, invoice.buyerId);

      // Create payment confirmation message
      await _chatRepo.createTransactionMessage(
        chatId: chatId,
        senderId: invoice.buyerId,
        type: MessageType.payment,
        referenceId: payment.id,
        referenceType: 'payment',
        metadata: {
          'number': payment.paymentNumber,
          'amount': payment.amount,
          'invoiceNumber': invoice.invoiceNumber,
          'mode': payment.paymentMode,
        },
      );

      print('✅ Payment notification sent');
    } catch (e) {
      print('❌ Error in onPaymentReceived: $e');
    }
  }

  /// Called when Standalone PO is created (vendor creates PO manually)
  Future<void> onStandalonePOCreated(PurchaseOrderModel po) async {
    try {
      print('🔔 Standalone PO Created: ${po.poNumber}');

      if (po.buyerId == null) {
        print('⚠️ PO has no buyer ID, skipping notification');
        return;
      }

      final chatId = await _getOrCreateChat(po.vendorId, po.buyerId!);

      // Create PO message in chat
      await _chatRepo.createTransactionMessage(
        chatId: chatId,
        senderId: po.vendorId,
        type: MessageType.po,
        referenceId: po.id,
        referenceType: 'po',
        metadata: {
          'number': po.poNumber,
          'total': po.totalAmount,
          'source': 'manual',
        },
      );

      print('✅ Standalone PO notification sent');
    } catch (e) {
      print('❌ Error in onStandalonePOCreated: $e');
    }
  }

  /// Get or create chat between two users (public for use in orders_repository)
  Future<String> _getOrCreateChat(String user1Id, String user2Id) async {
    try {
      // Check if chat exists
      final response = await _supabase
          .from('chats')
          .select('id')
          .or('and(user_id.eq.$user1Id,contact_id.eq.$user2Id),and(user_id.eq.$user2Id,contact_id.eq.$user1Id)')
          .limit(1);

      if (response.isNotEmpty) {
        return response[0]['id'] as String;
      }

      // Create new chat
      final uuid = const Uuid();
      final newChatId = uuid.v4();
      await _supabase.from('chats').insert({
        'id': newChatId,
        'user_id': user1Id,
        'contact_id': user2Id,
        'created_at': DateTime.now().toIso8601String(),
      });

      return newChatId;
    } catch (e) {
      print('❌ Error getting/creating chat: $e');
      rethrow;
    }
  }

  // NOTE:
  // We intentionally do NOT send push notifications from here.
  // `ChatRepository.createTransactionMessage()` already triggers the Edge Function
  // `send-fcm-notification` for RFQ/Quote/PO/DC/Invoice/Payment, which avoids
  // client-side `notifications` inserts that can fail due to RLS/auth role.
}
