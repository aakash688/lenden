import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../shared/models/rfq_model.dart';
import '../../../shared/models/quote_model.dart';
import '../../../shared/models/purchase_order_model.dart';
import '../../../shared/models/delivery_challan_model.dart';
import '../../chat/data/chat_repository.dart';
import '../../chat/domain/services/chat_notification_service.dart';
import '../domain/services/order_completion_service.dart';
import '../../invoices/data/invoice_repository.dart';
import '../../payments/data/credit_repository.dart';

/// Repository for orders operations (RFQ, Quote, PO, DC)
class OrdersRepository {
  final SupabaseClient _supabase;
  final _uuid = const Uuid();

  OrdersRepository(this._supabase);

  // ==================== RFQ Methods ====================

  /// Create a new RFQ (Request for Quote)
  Future<RfqModel> createRFQ({
    required String buyerId,
    required String vendorId,
    required List<Map<String, dynamic>> items,
    String? notes,
  }) async {
    try {
      print('📝 Creating RFQ...');
      
      final rfqId = _uuid.v4();
      final now = DateTime.now().toIso8601String();
      
      // Generate RFQ number
      final rfqNumber = 'RFQ-${DateTime.now().millisecondsSinceEpoch}';

    // Insert RFQ
    final rfqData = {
      'id': rfqId,
        'rfq_number': rfqNumber,
      'buyer_id': buyerId,
      'vendor_id': vendorId,
        'status': 'pending',
      'notes': notes,
        'created_at': now,
        'updated_at': now,
    };

    await _supabase.from('rfqs').insert(rfqData);

    // Insert RFQ items
      final itemsData = items.map((item) {
        final itemId = item['item_id'] ?? item['itemId'];
        final quantity = item['quantity'];
        
        // Ensure quantity is a number, not null or 0
        final qtyValue = quantity is num ? quantity.toDouble() : (double.tryParse(quantity.toString()) ?? 0.0);
        
        print('📦 Inserting RFQ item: itemId=$itemId, quantity=$qtyValue (type: ${quantity.runtimeType})');
        
        if (qtyValue <= 0) {
          throw Exception('Invalid quantity for item $itemId: $qtyValue');
        }
        
      return {
          'id': _uuid.v4(),
        'rfq_id': rfqId,
          'item_id': itemId,
          'quantity': qtyValue,
          // Note: 'notes' column doesn't exist in rfq_items table, so we don't include it
      };
    }).toList();

      print('📋 Inserting ${itemsData.length} RFQ items');
      await _supabase.from('rfq_items').insert(itemsData);
      print('✅ RFQ items inserted successfully');
      
      print('✅ RFQ created: $rfqNumber');
      
      // Fetch and return the created RFQ
      final rfq = await getRFQById(rfqId);
      
      // Send chat notification
      try {
        final chatService = ChatNotificationService(_supabase, ChatRepository(_supabase));
        await chatService.onRFQCreated(rfq);
      } catch (e) {
        print('⚠️ Warning: Failed to send chat notification: $e');
      }
      
      return rfq;
    } catch (e) {
      print('❌ Error creating RFQ: $e');
      throw Exception('Failed to create RFQ: $e');
    }
  }

  /// Get all RFQs for a user
  Future<List<RfqModel>> getRFQs(String userId, {String? status}) async {
    try {
      print('📋 Fetching RFQs for user: $userId');
      
      var query = _supabase
          .from('rfqs')
          .select('''
            *,
            buyer:buyer_id(id, business_name, owner_name, phone),
            vendor:vendor_id(id, business_name, owner_name, phone),
            items:rfq_items(*, item:item_id(*))
          ''')
          .or('buyer_id.eq.$userId,vendor_id.eq.$userId');
      
      if (status != null) {
        query = query.eq('status', status);
      }
      
      final response = await query.order('created_at', ascending: false);
      
      final rfqs = (response as List)
          .map((json) => RfqModel.fromJson(json))
          .toList();
      
      print('✅ Fetched ${rfqs.length} RFQs');
      return rfqs;
    } catch (e) {
      print('❌ Error fetching RFQs: $e');
      throw Exception('Failed to fetch RFQs: $e');
    }
  }

  /// Get single RFQ by ID
  Future<RfqModel> getRFQById(String rfqId) async {
    try {
    final response = await _supabase
        .from('rfqs')
          .select('''
            *,
            buyer:buyer_id(id, business_name, owner_name, phone),
            vendor:vendor_id(id, business_name, owner_name, phone),
            items:rfq_items(*, item:item_id(*))
          ''')
        .eq('id', rfqId)
        .single();

      print('📋 RFQ Response keys: ${response.keys.toList()}');
      print('📋 RFQ items data: ${response['items']}');
      if (response['items'] != null) {
        print('📋 RFQ items count: ${(response['items'] as List).length}');
        for (var item in (response['items'] as List)) {
          print('   - Item: ${item['item_id']}, Quantity: ${item['quantity']}');
        }
      }
      
      return RfqModel.fromJson(response);
    } catch (e) {
      print('❌ Error fetching RFQ: $e');
      throw Exception('Failed to fetch RFQ: $e');
    }
  }

  // ==================== Quote Methods ====================

  /// Create a quote from RFQ
  Future<QuoteModel> createQuote({
    required String rfqId,
    required String vendorId,
    required List<Map<String, dynamic>> items,
    required double subtotal,
    required double taxAmount,
    required double totalAmount,
    String? terms,
    int validityDays = 30,
  }) async {
    try {
      print('💰 Creating quote for RFQ: $rfqId');
      
      // Fetch RFQ to get buyer_id (required by quotes_buyer_info_check constraint)
      final rfqResponse = await _supabase
          .from('rfqs')
          .select('buyer_id')
          .eq('id', rfqId)
          .single();
      
      final buyerId = rfqResponse['buyer_id'] as String?;
      
      final quoteId = _uuid.v4();
      final now = DateTime.now().toIso8601String();
      
      // Generate quote number
      final quoteNumber = 'QT-${DateTime.now().millisecondsSinceEpoch}';

    // Insert quote
    final quoteData = {
      'id': quoteId,
        'quote_number': quoteNumber,
      'rfq_id': rfqId,
      'vendor_id': vendorId,
        'buyer_id': buyerId, // Required by quotes_buyer_info_check constraint
        // quotes_status_check allows only: sent, approved, rejected, expired, po_generated
        // Creating a quote from an RFQ should start as "sent".
        'status': 'sent',
      'subtotal': subtotal,
        'tax_amount': taxAmount,
      'total_amount': totalAmount,
        'payment_terms': terms, // Store terms in payment_terms column
        'created_at': now,
    };

    print('📨 Inserting quote: status=${quoteData['status']}, buyer_id=$buyerId, rfq_id=$rfqId');
    await _supabase.from('quotes').insert(quoteData);

    // Insert quote items
      final itemsData = items.map((item) => {
        'id': _uuid.v4(),
        'quote_id': quoteId,
        'item_id': item['itemId'] ?? item['item_id'],
        'quantity': item['quantity'],
        'unit_price': item['unitPrice'] ?? item['unit_price'],
        // quote_items schema uses total_price (not total)
        'total_price': item['totalPrice'] ??
            item['total_price'] ??
            item['total'] ??
            0,
        // Optional per-line tax rate (requires quote_items.tax_rate column)
        'tax_rate': item['taxRate'] ?? item['tax_rate'] ?? 0,
    }).toList();

      await _supabase.from('quote_items').insert(itemsData);

    // Update RFQ status
      await _supabase
          .from('rfqs')
          .update({'status': 'quoted', 'updated_at': now})
          .eq('id', rfqId);
      
      print('✅ Quote created: $quoteNumber');
      
      final quote = await getQuoteById(quoteId);
      
      // Send chat notification
      try {
        final chatService = ChatNotificationService(_supabase, ChatRepository(_supabase));
        await chatService.onQuoteSent(quote);
      } catch (e) {
        print('⚠️ Warning: Failed to send chat notification: $e');
      }
      
      return quote;
    } catch (e) {
      print('❌ Error creating quote: $e');
      throw Exception('Failed to create quote: $e');
    }
  }

  /// Get all quotes for a user
  Future<List<QuoteModel>> getQuotes(String userId, {String? status}) async {
    try {
      print('📋 Fetching quotes for user: $userId');
      
      var query = _supabase
          .from('quotes')
          .select('''
            *,
            vendor:vendor_id(id, business_name, owner_name, phone, role, status, created_at, updated_at),
            buyer:buyer_id(id, business_name, owner_name, phone, role, status, created_at, updated_at),
            quote_items(*, item:item_id(*))
          ''')
          .or('vendor_id.eq.$userId,buyer_id.eq.$userId');
      
      if (status != null) {
        query = query.eq('status', status);
      }
      
      final response = await query.order('created_at', ascending: false);
      
      final responseList = response as List;
      
      final quotes = <QuoteModel>[];
      for (var json in responseList) {
        try {
          if (json is! Map<String, dynamic>) {
            print('⚠️ Skipping invalid quote data: ${json.runtimeType}');
            continue;
          }
          quotes.add(QuoteModel.fromJson(json));
        } catch (e, stackTrace) {
          print('⚠️ Error parsing quote: $e');
          print('⚠️ Quote data: $json');
          print('⚠️ Stack trace: $stackTrace');
          // Continue with other quotes instead of failing completely
        }
      }
      
      print('✅ Fetched ${quotes.length} quotes');
      return quotes;
    } catch (e, stackTrace) {
      print('❌ Error fetching quotes: $e');
      print('❌ Stack trace: $stackTrace');
      throw Exception('Failed to fetch quotes: $e');
    }
  }

  /// Get single quote by ID
  Future<QuoteModel> getQuoteById(String quoteId) async {
    try {
      print('🔍 Fetching quote by ID: $quoteId');
      
    final response = await _supabase
        .from('quotes')
          .select('''
            *,
            vendor:vendor_id(id, business_name, owner_name, phone),
            buyer:buyer_id(id, business_name, owner_name, phone),
            rfq:rfq_id(*, buyer:buyer_id(id, business_name, owner_name)),
            quote_items(*, item:item_id(*))
          ''')
        .eq('id', quoteId)
        .single();

      print('📦 Quote data received: ${response.keys.toList()}');
      print('📦 RFQ ID: ${response['rfq_id']}');
      print('📦 Buyer ID: ${response['buyer_id']}');
      print('📦 Vendor ID: ${response['vendor_id']}');
      
    return QuoteModel.fromJson(response);
    } catch (e, stackTrace) {
      print('❌ Error fetching quote: $e');
      print('❌ Stack trace: $stackTrace');
      throw Exception('Failed to fetch quote: $e');
    }
  }

  /// Approve a quote
  Future<void> approveQuote(
    String quoteId, {
    required String actorId,
    required String actorRole, // buyer/vendor
    bool approvedOnBehalf = false,
  }) async {
    try {
      print('✅ Approving quote: $quoteId');
      
      // First, check current quote status to prevent duplicate approvals
      final currentQuote = await _supabase
          .from('quotes')
          .select('status')
          .eq('id', quoteId)
          .maybeSingle();
      
      if (currentQuote == null) {
        throw Exception('Quote not found');
      }
      
      final currentStatus = currentQuote['status'] as String?;
      
      // Prevent approving already approved/rejected quotes
      if (currentStatus == 'approved' || currentStatus == 'po_generated') {
        throw Exception('Quote has already been approved');
      }
      
      if (currentStatus == 'rejected') {
        throw Exception('Quote has been rejected and cannot be approved');
      }
      
      final now = DateTime.now().toIso8601String();

      // Update quote status (only if status hasn't changed)
      var updateQuery = _supabase
          .from('quotes')
          .update({
            'status': 'approved',
            'approved_at': now,
            'approved_by_id': actorId,
            'approved_by_role': actorRole,
            'approved_on_behalf': approvedOnBehalf,
            'updated_at': now,
          })
          .eq('id', quoteId);
      
      // Only add status filter if currentStatus is not null
      final statusValue = currentStatus;
      if (statusValue != null) {
        updateQuery = updateQuery.eq('status', statusValue);
      }
      
      await updateQuery;
      
      // Auto-generate PO
      await generatePO(quoteId);

      // Update the existing quote chat message metadata (no new message)
      try {
        final chatRepo = ChatRepository(_supabase);
        await chatRepo.updateTransactionMessageMetadata(
          referenceId: quoteId,
          referenceType: 'quote',
          patch: {
            'status': 'approved',
            'statusChangedAt': now,
            'approvedAt': now,
            'approvedById': actorId,
            'approvedByRole': actorRole,
            'approvedOnBehalf': approvedOnBehalf,
          },
        );
      } catch (e) {
        print('⚠️ Warning: Failed to update quote message metadata: $e');
      }
      
      print('✅ Quote approved and PO generated');
    } catch (e) {
      print('❌ Error approving quote: $e');
      throw Exception('Failed to approve quote: $e');
    }
  }

  /// Reject a quote
  Future<void> rejectQuote(String quoteId, String reason) async {
    try {
      print('❌ Rejecting quote: $quoteId');
      
      // First, check current quote status to prevent duplicate rejections
      final currentQuote = await _supabase
          .from('quotes')
          .select('status')
          .eq('id', quoteId)
          .maybeSingle();
      
      if (currentQuote == null) {
        throw Exception('Quote not found');
      }
      
      final currentStatus = currentQuote['status'] as String?;
      
      // Prevent rejecting already approved/rejected quotes
      if (currentStatus == 'approved' || currentStatus == 'po_generated') {
        throw Exception('Quote has already been approved and cannot be rejected');
      }
      
      if (currentStatus == 'rejected') {
        throw Exception('Quote has already been rejected');
      }
      
      // Update quote status (only if status hasn't changed)
      var updateQuery = _supabase
          .from('quotes')
          .update({
            'status': 'rejected',
            'rejection_reason': reason,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', quoteId);
      
      // Only add status filter if currentStatus is not null
      final statusValue = currentStatus;
      if (statusValue != null) {
        updateQuery = updateQuery.eq('status', statusValue);
      }
      
      await updateQuery;

      // Update the existing quote chat message metadata (no new message)
      try {
        final chatRepo = ChatRepository(_supabase);
        await chatRepo.updateTransactionMessageMetadata(
          referenceId: quoteId,
          referenceType: 'quote',
          patch: {
            'status': 'rejected',
            'rejectionReason': reason,
            'statusChangedAt': DateTime.now().toIso8601String(),
          },
        );
      } catch (e) {
        print('⚠️ Warning: Failed to update quote message metadata: $e');
      }
      
      print('✅ Quote rejected');
    } catch (e) {
      print('❌ Error rejecting quote: $e');
      throw Exception('Failed to reject quote: $e');
    }
  }

  // ==================== Purchase Order Methods ====================

  /// Generate PO from approved quote
  Future<PurchaseOrderModel> generatePO(String quoteId) async {
    try {
      print('📄 Generating PO from quote: $quoteId');
      
      // Fetch quote
      final quote = await getQuoteById(quoteId);
      
      // Check credit limit before PO generation
      if (quote.buyerId != null) {
        try {
          final creditRepo = CreditRepository(_supabase);
          final creditCheck = await creditRepo.checkCreditLimit(
            quote.buyerId!,
            quote.totalAmount,
          );
          
          if (!creditCheck.allowed) {
            throw Exception(creditCheck.message ?? 'Credit limit exceeded. Available credit: ₹${creditCheck.availableCredit.toStringAsFixed(2)}');
          }
          
          print('✅ Credit check passed - Available: ₹${creditCheck.availableCredit.toStringAsFixed(2)}');
        } catch (e) {
          print('❌ Credit check failed: $e');
          rethrow;
        }
      }
      
      // Try to auto-link buyer if they registered with the phone number
      String? linkedBuyerId = quote.buyerId;
      if (linkedBuyerId == null && quote.buyerPhone != null) {
        print('🔍 Checking if buyer has registered with phone: ${quote.buyerPhone}');
        try {
          final userResponse = await _supabase
              .from('users')
              .select('id')
              .eq('phone', quote.buyerPhone!)
              .maybeSingle();
          
          if (userResponse != null) {
            linkedBuyerId = userResponse['id'] as String;
            print('✅ Auto-linked buyer: $linkedBuyerId');
            
            // Update the quote with the linked buyer_id
            await _supabase
                .from('quotes')
                .update({'buyer_id': linkedBuyerId})
                .eq('id', quoteId);
          }
        } catch (e) {
          print('⚠️ Could not auto-link buyer: $e');
        }
      }
      
      final poId = _uuid.v4();
      final now = DateTime.now().toIso8601String();
      
      // Generate PO number
      final poNumber = 'PO-${DateTime.now().millisecondsSinceEpoch}';
      
      // Insert PO (buyer_id can be null for unregistered buyers)
    final poData = {
      'id': poId,
        'po_number': poNumber,
      'quote_id': quoteId,
        'buyer_id': linkedBuyerId,  // Can be null
      'vendor_id': quote.vendorId,
        // PO is generated because quote was approved by buyer.
        // Use an allowed "approved" state so DC/invoice flows can proceed.
        'status': 'approved',
        'subtotal': quote.subtotal,
        'tax_amount': quote.taxAmount,
        'total_amount': quote.totalAmount,
        'terms': quote.terms,
        'created_at': now,
        'updated_at': now,
    };

    await _supabase.from('purchase_orders').insert(poData);

      // Insert PO items from quote items
      final itemsData = quote.items.map((item) => {
        'id': _uuid.v4(),
        'po_id': poId,
        'item_id': item.itemId,
        'quantity': item.quantity,
        'unit_price': item.unitPrice,
        'tax_rate': item.taxRate,
        'total_price': item.total,
        'total': item.total,  // Both columns needed
    }).toList();

      await _supabase.from('po_items').insert(itemsData);

    // Update quote status
      await _supabase
          .from('quotes')
          .update({'status': 'po_generated', 'updated_at': now})
          .eq('id', quoteId);
      
      print('✅ PO generated: $poNumber');
      
      final po = await getPOById(poId);
      
      return po;
    } catch (e) {
      print('❌ Error generating PO: $e');
      throw Exception('Failed to generate PO: $e');
    }
  }

  /// Get all purchase orders for a user
  Future<List<PurchaseOrderModel>> getPOs(String userId, {String? status}) async {
    try {
      print('📋 Fetching POs for user: $userId');
      
      var query = _supabase
          .from('purchase_orders')
          .select('''
            *,
            buyer:buyer_id(id, business_name, owner_name, phone),
            vendor:vendor_id(id, business_name, owner_name, phone),
            quote:quote_id(*, rfq:rfq_id(*)),
            po_items(*, item:item_id(*))
          ''')
          .or('buyer_id.eq.$userId,vendor_id.eq.$userId');
      
      if (status != null) {
        query = query.eq('status', status);
      }
      
      final response = await query.order('created_at', ascending: false);
      
      final pos = (response as List)
          .map((json) => PurchaseOrderModel.fromJson(json))
          .toList();
      
      print('✅ Fetched ${pos.length} POs');
      return pos;
    } catch (e) {
      print('❌ Error fetching POs: $e');
      throw Exception('Failed to fetch POs: $e');
    }
  }

  /// Get single PO by ID
  Future<PurchaseOrderModel> getPOById(String poId) async {
    try {
    final response = await _supabase
        .from('purchase_orders')
          .select('''
            *,
            buyer:buyer_id(id, business_name, owner_name, phone),
            vendor:vendor_id(id, business_name, owner_name, phone),
            quote:quote_id(*, rfq:rfq_id(*)),
            po_items(*, item:item_id(*))
          ''')
        .eq('id', poId)
        .single();

    return PurchaseOrderModel.fromJson(response);
    } catch (e) {
      print('❌ Error fetching PO: $e');
      throw Exception('Failed to fetch PO: $e');
    }
  }

  /// Update PO status
  Future<void> updatePOStatus(String poId, POStatus newStatus) async {
    try {
      print('🔄 Updating PO status: $poId → ${newStatus.value}');
      
      // Get PO before update to capture old status
      final po = await getPOById(poId);
      final oldStatus = po.status.value;
      
      await _supabase
          .from('purchase_orders')
          .update({
            'status': newStatus.value,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', poId);
      
      print('✅ PO status updated to: ${newStatus.value}');
      
      // Send chat notification
      try {
        final updatedPO = await getPOById(poId);
        final chatService = ChatNotificationService(_supabase, ChatRepository(_supabase));
        await chatService.onPOStatusChanged(updatedPO, oldStatus, newStatus.value);
      } catch (e) {
        print('⚠️ Warning: Failed to send chat notification: $e');
      }
    } catch (e) {
      print('❌ Error updating PO status: $e');
      throw Exception('Failed to update PO status: $e');
    }
  }

  // ==================== Delivery Challan Methods ====================

  /// Create delivery challan from PO
  Future<DeliveryChallanModel> createDC({
    required String poId,
    required String vendorId,
    required List<Map<String, dynamic>> items,
    String? notes,
    String? transportDetails,
    String? vehicleNumber,
    String? driverName,
    String? driverPhone,
    DateTime? expectedDeliveryAt,
  }) async {
    try {
      print('🚚 Creating DC for PO: $poId');
      
      // Fetch PO
      final po = await getPOById(poId);
      
      final dcId = _uuid.v4();
      final now = DateTime.now().toIso8601String();
      
      // Generate DC number
      final dcNumber = 'DC-${DateTime.now().millisecondsSinceEpoch}';
      
      // Insert DC
      final dcData = {
        'id': dcId,
        'dc_number': dcNumber,
        'po_id': poId,
        'vendor_id': vendorId,
        'buyer_id': po.buyerId,  // Can be null for unregistered buyers
        'status': 'pending',
        'notes': notes,
        'transport_details': transportDetails,
        'vehicle_number': vehicleNumber,
        'driver_name': driverName,
        'driver_phone': driverPhone,
        'expected_delivery_at': expectedDeliveryAt?.toIso8601String(),
        'created_at': now,
        'updated_at': now,
      };
      
      await _supabase.from('delivery_challans').insert(dcData);
      
      // Insert DC items
      final itemsData = items.map((item) => {
        'id': _uuid.v4(),
        'dc_id': dcId,
        'item_id': item['itemId'] ?? item['item_id'],
        'quantity': item['quantity'],
      }).toList();
      
      await _supabase.from('dc_items').insert(itemsData);
      
      // Update PO status only if current status allows transition to dispatched
      // Check current status first
      final currentPO = await _supabase
          .from('purchase_orders')
          .select('status')
          .eq('id', poId)
          .single();
      
      final currentStatus = currentPO['status'] as String?;
      
      // Only update to dispatched if current status is approved or in_progress
      if (currentStatus == 'approved' || currentStatus == 'in_progress') {
        await _supabase
        .from('purchase_orders')
            .update({'status': 'dispatched', 'updated_at': now})
            .eq('id', poId);
      } else {
        print('⚠️ Warning: Cannot transition PO from $currentStatus to dispatched');
      }
      
      print('✅ DC created: $dcNumber');
      
      final dc = await getDCById(dcId);
      
      // 1. Send chat notification
      try {
        final chatService = ChatNotificationService(_supabase, ChatRepository(_supabase));
        await chatService.onDCCreated(dc, po);
      } catch (e) {
        print('⚠️ Warning: Failed to send chat notification: $e');
      }
      
      // Inventory is deducted when the invoice is created (see InvoiceRepository),
      // so DC dispatch does not reduce stock again (avoids double counting).

      // 2. Check PO completion and auto-generate invoice if needed
      try {
        final invoiceRepo = InvoiceRepository(_supabase);
        final chatService = ChatNotificationService(_supabase, ChatRepository(_supabase));
        final completionService = OrderCompletionService(
          _supabase,
          this,
          invoiceRepo,
          chatService,
        );
        await completionService.checkPOCompletion(poId);
      } catch (e) {
        print('⚠️ Warning: Failed to check PO completion: $e');
      }
      
      return dc;
    } catch (e) {
      print('❌ Error creating DC: $e');
      throw Exception('Failed to create DC: $e');
    }
  }

  /// Get all delivery challans for a user
  Future<List<DeliveryChallanModel>> getDCs(String userId, {String? status}) async {
    try {
      print('📋 Fetching DCs for user: $userId');
      
      var query = _supabase
          .from('delivery_challans')
          .select('''
            *,
            vendor:vendor_id(id, business_name, owner_name, phone),
            buyer:buyer_id(id, business_name, owner_name, phone),
            po:po_id(*, quote:quote_id(*, rfq:rfq_id(*))),
            dc_items(*, item:item_id(*))
          ''')
          .or('vendor_id.eq.$userId,buyer_id.eq.$userId');
      
      if (status != null) {
        query = query.eq('status', status);
      }
      
      final response = await query.order('created_at', ascending: false);
      
      final dcs = (response as List)
          .map((json) => DeliveryChallanModel.fromJson(json))
          .toList();
      
      print('✅ Fetched ${dcs.length} DCs');
      return dcs;
    } catch (e) {
      print('❌ Error fetching DCs: $e');
      throw Exception('Failed to fetch DCs: $e');
    }
  }

  /// Get single DC by ID
  Future<DeliveryChallanModel> getDCById(String dcId) async {
    try {
    final response = await _supabase
          .from('delivery_challans')
          .select('''
            *,
            vendor:vendor_id(id, business_name, owner_name, phone),
            buyer:buyer_id(id, business_name, owner_name, phone),
            po:po_id(*, quote:quote_id(*, rfq:rfq_id(*))),
            dc_items(*, item:item_id(*))
          ''')
          .eq('id', dcId)
          .single();
      
      return DeliveryChallanModel.fromJson(response);
    } catch (e) {
      print('❌ Error fetching DC: $e');
      throw Exception('Failed to fetch DC: $e');
    }
  }

  /// Mark delivery challan as delivered
  Future<void> markDCDelivered(String dcId) async {
    try {
      print('✅ Marking DC as delivered: $dcId');
      
      final now = DateTime.now().toIso8601String();
      
      // Get DC to find related PO
      final dc = await getDCById(dcId);
      
      // Update DC status
      await _supabase
          .from('delivery_challans')
          .update({
            'status': 'delivered',
            'delivered_at': now,
            'updated_at': now,
          })
          .eq('id', dcId);

      // Recompute PO status using the completion logic (PO statuses are constrained).
      // DO NOT set purchase_orders.status = 'delivered' (invalid by constraint).
      try {
        final invoiceRepo = InvoiceRepository(_supabase);
        final chatService = ChatNotificationService(_supabase, ChatRepository(_supabase));
        final completionService = OrderCompletionService(
          _supabase,
          this,
          invoiceRepo,
          chatService,
        );
        await completionService.checkPOCompletion(dc.poId);
      } catch (e) {
        print('⚠️ Warning: Failed to update PO completion after DC delivery: $e');
      }
      
      print('✅ DC marked as delivered');
    } catch (e) {
      print('❌ Error marking DC as delivered: $e');
      throw Exception('Failed to mark DC as delivered: $e');
    }
  }

  /// Create standalone quote (without RFQ) for manual workflows
  Future<QuoteModel> createStandaloneQuote({
    required String vendorId,
    String? buyerId,
    String? buyerPhone,
    String? buyerTempName,
    required List<Map<String, dynamic>> items,
    required double subtotal,
    required double discountPercentage,
    required double discountAmount,
    required double otherCharges,
    required bool gstApplicable,
    required double gstAmount,
    required double totalAmount,
    required int validityDays,
    required String paymentTerms,
    required String deliveryTerms,
  }) async {
    try {
      print('📝 Creating standalone quote...');

      final quoteId = _uuid.v4();
      final now = DateTime.now().toIso8601String();
      final quoteNumber = 'QT-${DateTime.now().millisecondsSinceEpoch}';

      // Insert quote
      final quoteData = {
        'id': quoteId,
        'quote_number': quoteNumber,
        'rfq_id': null, // Standalone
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
        'status': 'sent',
        'source': 'app_vendor_manual',
        'created_at': now,
      };

      await _supabase.from('quotes').insert(quoteData);

      // Insert quote items
      final itemsData = items.map((item) {
        return {
          'id': _uuid.v4(),
          'quote_id': quoteId,
          'item_id': item['item_id'],
          'quantity': item['quantity'],
          'unit_price': item['unit_price'],
          'total_price': item['total_price'],
          'created_at': now,
        };
      }).toList();

      await _supabase.from('quote_items').insert(itemsData);

      // Fetch complete quote
      final quote = await getQuoteById(quoteId);

      print('✅ Standalone quote created: $quoteNumber');
      
      // Send chat notification
      try {
        final chatService = ChatNotificationService(_supabase, ChatRepository(_supabase));
        await chatService.onQuoteSent(quote);
      } catch (e) {
        print('⚠️ Warning: Failed to send chat notification: $e');
      }
      
      return quote;
    } catch (e) {
      print('❌ Error creating standalone quote: $e');
      throw Exception('Failed to create standalone quote: $e');
    }
  }

  /// Create standalone PO (without quote) for direct orders
  Future<PurchaseOrderModel> createStandalonePO({
    required String vendorId,
    required String buyerId,
    required List<Map<String, dynamic>> items,
    required double subtotal,
    required double discountAmount,
    required double otherCharges,
    required bool gstApplicable,
    required double gstAmount,
    required double totalAmount,
    required String paymentTerms,
    required String deliveryTerms,
    String? shippingAddress,
  }) async {
    try {
      print('📦 Creating standalone PO...');

      final poId = _uuid.v4();
      final now = DateTime.now().toIso8601String();
      final poNumber = 'PO-${DateTime.now().millisecondsSinceEpoch}';

      // Insert PO
      final poData = {
        'id': poId,
        'po_number': poNumber,
        'quote_id': null, // Standalone
        'vendor_id': vendorId,
        'buyer_id': buyerId,
        'subtotal': subtotal,
        'discount_amount': discountAmount,
        'other_charges': otherCharges,
        'gst_amount': gstAmount,
        'total_amount': totalAmount,
        'payment_terms': paymentTerms,
        'delivery_terms': deliveryTerms,
        'status': 'pending_approval',
        'source': 'app_vendor_manual',
        'is_direct_order': true,
        'created_at': now,
      };

      await _supabase.from('purchase_orders').insert(poData);

      // Insert PO items
      final itemsData = items.map((item) {
        return {
          'id': _uuid.v4(),
          'po_id': poId,
          'item_id': item['item_id'],
          'quantity': item['quantity'],
          'delivered_quantity': 0,
          'unit_price': item['unit_price'],
          'tax_rate': item['tax_rate'] ?? 0,
          'total_price': item['total_price'],
          'total': item['total_price'],  // Both columns needed
          'created_at': now,
        };
      }).toList();

      await _supabase.from('po_items').insert(itemsData);

      // Fetch complete PO
      final po = await getPOById(poId);

      print('✅ Standalone PO created: $poNumber');
      
      // Send chat notification for standalone PO creation
      try {
        final chatService = ChatNotificationService(_supabase, ChatRepository(_supabase));
        await chatService.onStandalonePOCreated(po);
      } catch (e) {
        print('⚠️ Warning: Failed to send chat notification: $e');
      }
      
      return po;
    } catch (e) {
      print('❌ Error creating standalone PO: $e');
      throw Exception('Failed to create standalone PO: $e');
    }
  }
}
