import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../../shared/models/invoice_model.dart';
import '../../../shared/models/purchase_order_model.dart';
import '../../chat/data/chat_repository.dart';
import '../../chat/domain/services/chat_notification_service.dart';
import '../../payments/data/credit_repository.dart';
import '../../orders/data/orders_repository.dart';
import '../../catalog/data/stock_repository.dart';

/// Repository for invoice operations
class InvoiceRepository {
  final SupabaseClient _supabase;
  final _uuid = const Uuid();

  InvoiceRepository(this._supabase);

  /// Generate invoice from Purchase Order (simplified wrapper)
  Future<InvoiceModel> generateInvoiceFromPO({
    required String poId,
    String? dcId,  // Optional DC reference
  }) async {
    try {
      print('📄 Generating invoice from PO: $poId');
      
      // Fetch PO to get vendor and buyer IDs
      final poResponse = await _supabase
          .from('purchase_orders')
          .select('vendor_id, buyer_id')
          .eq('id', poId)
          .single();
      
      final vendorId = poResponse['vendor_id'] as String;
      final buyerId = poResponse['buyer_id'] as String?;
      
      if (buyerId == null) {
        throw Exception('Cannot generate invoice: Buyer not registered');
      }
      
      // Use existing createInvoice method
      return await createInvoice(
        poId: poId,
        dcId: dcId,
        vendorId: vendorId,
        buyerId: buyerId,
      );
    } catch (e) {
      print('❌ Error generating invoice from PO: $e');
      throw Exception('Failed to generate invoice: $e');
    }
  }

  /// Create invoice from Purchase Order
  Future<InvoiceModel> createInvoice({
    required String poId,
    String? dcId,
    required String vendorId,
    required String buyerId,
    List<Map<String, dynamic>>? customItems,
    String? notes,
  }) async {
    try {
      print('📄 Creating invoice for PO: $poId');
      
      final invoiceId = _uuid.v4();
      final now = DateTime.now().toIso8601String();
      
      // Generate invoice number
      final invoiceNumber = 'INV-${DateTime.now().millisecondsSinceEpoch}';
      
      // Fetch PO to get items and amounts
      final poResponse = await _supabase
          .from('purchase_orders')
          .select('*, po_items(*, item:item_id(*))')
          .eq('id', poId)
          .single();
      
      final po = PurchaseOrderModel.fromJson(poResponse);
      
      // Calculate due date (30 days from now)
      final dueDate = DateTime.now().add(const Duration(days: 30));
      
      // Calculate GST amounts
      final gstAmount = po.taxAmount;
      final cgstAmount = gstAmount / 2;
      final sgstAmount = gstAmount / 2;
      
      // Insert invoice
      final invoiceData = {
        'id': invoiceId,
        'invoice_number': invoiceNumber,
        'po_id': poId,
        'dc_id': dcId,
        'vendor_id': vendorId,
        'buyer_id': buyerId,
        'status': 'unpaid',
        'subtotal': po.subtotal,
        'cgst_amount': cgstAmount,
        'sgst_amount': sgstAmount,
        'igst_amount': 0,
        'total_amount': po.totalAmount,
        // invoices.due_date is a DATE column
        'due_date': dueDate.toIso8601String().split('T').first,
        'notes': notes,
        'created_at': now,
        'updated_at': now,
      };
      
      await _supabase.from('invoices').insert(invoiceData);
      
      // Insert invoice items from PO items
      final itemsData = po.items.map((poItem) => {
        'id': _uuid.v4(),
        'invoice_id': invoiceId,
        'item_id': poItem.itemId,
        'quantity': poItem.quantity,
        'unit_price': poItem.unitPrice,
        'total_price': poItem.total,
      }).toList();
      
      await _supabase.from('invoice_items').insert(itemsData);

      // Deduct inventory when invoice is raised (includes walk-in / offline sales via invoice).
      try {
        final stockRepo = StockRepository(_supabase);
        final qtyByItem = <String, double>{};
        for (final poItem in po.items) {
          qtyByItem[poItem.itemId] =
              (qtyByItem[poItem.itemId] ?? 0) + poItem.quantity;
        }
        for (final e in qtyByItem.entries) {
          await stockRepo.updateStock(
            itemId: e.key,
            movementType: StockMovementType.sale,
            quantity: e.value,
            referenceId: invoiceId,
            referenceType: 'invoice',
            notes: 'Invoice $invoiceNumber',
            userId: vendorId,
          );
        }
      } catch (e) {
        print('⚠️ Warning: Failed to deduct inventory for invoice: $e');
      }
      
      print('✅ Invoice created: $invoiceNumber');
      
      final invoice = await getInvoiceById(invoiceId);
      
      // Record credit transaction
      try {
        final creditRepo = CreditRepository(_supabase);
        await creditRepo.recordCreditTransaction(
          buyerId: buyerId,
          vendorId: vendorId,
          transactionType: 'invoice',
          amount: po.totalAmount,
          referenceId: invoiceId,
          referenceType: 'invoice',
        );
        print('✅ Credit transaction recorded');
      } catch (e) {
        print('⚠️ Warning: Failed to record credit transaction: $e');
      }
      
      // Send chat notification
      try {
        final ordersRepo = OrdersRepository(_supabase);
        final po = await ordersRepo.getPOById(poId);
        final chatService = ChatNotificationService(_supabase, ChatRepository(_supabase));
        await chatService.onInvoiceGenerated(invoice, po);
      } catch (e) {
        print('⚠️ Warning: Failed to send chat notification: $e');
      }
      
      return invoice;
    } catch (e) {
      print('❌ Error creating invoice: $e');
      throw Exception('Failed to create invoice: $e');
    }
  }

  /// Get all invoices for a user
  Future<List<InvoiceModel>> getInvoices(
    String userId, {
    String? status,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    try {
      print('📋 Fetching invoices for user: $userId');
      
      var query = _supabase
          .from('invoices')
          .select('''
            *,
            vendor:vendor_id(id, business_name, owner_name, phone, gstin),
            buyer:buyer_id(id, business_name, owner_name, phone, gstin),
            po:po_id(*),
            invoice_items(*, item:item_id(*))
          ''')
          .or('vendor_id.eq.$userId,buyer_id.eq.$userId');
      
      if (status != null) {
        query = query.eq('status', status);
      }
      
      if (fromDate != null) {
        query = query.gte('created_at', fromDate.toIso8601String());
      }
      
      if (toDate != null) {
        query = query.lte('created_at', toDate.toIso8601String());
      }
      
      final response = await query.order('created_at', ascending: false);
      
      final invoices = (response as List)
          .map((json) => InvoiceModel.fromJson(json))
          .toList();
      
      print('✅ Fetched ${invoices.length} invoices');
      return invoices;
    } catch (e) {
      print('❌ Error fetching invoices: $e');
      throw Exception('Failed to fetch invoices: $e');
    }
  }

  /// All invoices between the current user and one counterparty (buyer↔vendor).
  Future<List<InvoiceModel>> getInvoicesForCounterparty({
    required String userId,
    required String counterpartyId,
    required bool viewerIsVendor,
  }) async {
    var query = _supabase
        .from('invoices')
        .select('''
          *,
          vendor:vendor_id(id, business_name, owner_name, phone, gstin),
          buyer:buyer_id(id, business_name, owner_name, phone, gstin),
          invoice_items(*, item:item_id(*))
        ''');

    if (viewerIsVendor) {
      query = query.eq('vendor_id', userId).eq('buyer_id', counterpartyId);
    } else {
      query = query.eq('buyer_id', userId).eq('vendor_id', counterpartyId);
    }

    final response = await query.order('created_at', ascending: false);
    return (response as List)
        .map((json) => InvoiceModel.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  /// Get single invoice by ID
  Future<InvoiceModel> getInvoiceById(String invoiceId) async {
    try {
      final response = await _supabase
          .from('invoices')
          .select('''
            *,
            vendor:vendor_id(id, business_name, owner_name, phone, gstin, address),
            buyer:buyer_id(id, business_name, owner_name, phone, gstin, address),
            po:po_id(*),
            invoice_items(*, item:item_id(*))
          ''')
          .eq('id', invoiceId)
          .single();
      
      return InvoiceModel.fromJson(response);
    } catch (e) {
      print('❌ Error fetching invoice: $e');
      throw Exception('Failed to fetch invoice: $e');
    }
  }

  /// Mark invoice as paid
  Future<void> markAsPaid(String invoiceId, String paymentId) async {
    try {
      print('💰 Marking invoice as paid: $invoiceId');
      
      final now = DateTime.now().toIso8601String();
      
      await _supabase
          .from('invoices')
          .update({
            'status': 'paid',
            'paid_at': now,
            'payment_id': paymentId,
            'updated_at': now,
          })
          .eq('id', invoiceId);
      
      print('✅ Invoice marked as paid');
    } catch (e) {
      print('❌ Error marking invoice as paid: $e');
      throw Exception('Failed to mark invoice as paid: $e');
    }
  }

  /// Mark invoice as overdue
  Future<void> markAsOverdue(String invoiceId) async {
    try {
      final now = DateTime.now().toIso8601String();
      
      await _supabase
          .from('invoices')
          .update({
            'status': 'overdue',
            'updated_at': now,
          })
          .eq('id', invoiceId);
      
      print('⚠️ Invoice marked as overdue: $invoiceId');
    } catch (e) {
      print('❌ Error marking invoice as overdue: $e');
    }
  }

  /// Get outstanding invoices for a buyer
  Future<List<InvoiceModel>> getOutstandingInvoices(String buyerId) async {
    try {
      final response = await _supabase
          .from('invoices')
          .select('''
            *,
            vendor:vendor_id(id, business_name, owner_name),
            invoice_items(*, item:item_id(*))
          ''')
          .eq('buyer_id', buyerId)
          .inFilter('status', ['unpaid', 'partially_paid', 'overdue'])
          .order('due_date', ascending: true);
      
      return (response as List)
          .map((json) => InvoiceModel.fromJson(json))
          .toList();
    } catch (e) {
      print('❌ Error fetching outstanding invoices: $e');
      throw Exception('Failed to fetch outstanding invoices: $e');
    }
  }

  /// Calculate total outstanding amount for a buyer
  Future<double> getTotalOutstanding(String buyerId) async {
    try {
      final invoices = await getOutstandingInvoices(buyerId);
      return invoices.fold<double>(0.0, (sum, invoice) => sum + invoice.outstandingAmount);
    } catch (e) {
      print('❌ Error calculating outstanding: $e');
      return 0.0;
    }
  }

  /// Generate invoice PDF
  Future<Uint8List> generateInvoicePDF(String invoiceId) async {
    try {
      print('📄 Generating PDF for invoice: $invoiceId');
      
      final invoice = await getInvoiceById(invoiceId);
      
      final pdf = pw.Document();
      
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // Header
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'INVOICE',
                      style: pw.TextStyle(
                        fontSize: 32,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text(
                          invoice.invoiceNumber,
                          style: pw.TextStyle(
                            fontSize: 18,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.Text(
                          'Date: ${invoice.createdAt.toString().split(' ')[0]}',
                          style: const pw.TextStyle(fontSize: 12),
                        ),
                        pw.Text(
                          'Due: ${invoice.dueDate?.toString().split(' ')[0] ?? 'N/A'}',
                          style: const pw.TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ],
                ),
                
                pw.SizedBox(height: 30),
                
                // Vendor and Buyer details
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    // Vendor (From)
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'FROM:',
                          style: pw.TextStyle(
                            fontSize: 12,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 5),
                        pw.Text(
                          invoice.vendor?.businessName ?? 'Unknown',
                          style: pw.TextStyle(
                            fontSize: 14,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.Text(invoice.vendor?.phone ?? '', style: const pw.TextStyle(fontSize: 12)),
                        if (invoice.vendor?.gstin != null)
                          pw.Text('GSTIN: ${invoice.vendor?.gstin}', style: const pw.TextStyle(fontSize: 12)),
                      ],
                    ),
                    
                    // Buyer (To)
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'TO:',
                          style: pw.TextStyle(
                            fontSize: 12,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 5),
                        pw.Text(
                          invoice.buyer?.businessName ?? 'Unknown',
                          style: pw.TextStyle(
                            fontSize: 14,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.Text(invoice.buyer?.phone ?? '', style: const pw.TextStyle(fontSize: 12)),
                        if (invoice.buyer?.gstin != null)
                          pw.Text('GSTIN: ${invoice.buyer?.gstin}', style: const pw.TextStyle(fontSize: 12)),
                      ],
                    ),
                  ],
                ),
                
                pw.SizedBox(height: 30),
                
                // Items table
                pw.Table(
                  border: pw.TableBorder.all(),
                  children: [
                    // Header
                    pw.TableRow(
                      decoration: const pw.BoxDecoration(color: PdfColors.grey300),
                      children: [
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(8),
                          child: pw.Text('Item', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(8),
                          child: pw.Text('Qty', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(8),
                          child: pw.Text('Rate', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(8),
                          child: pw.Text('Tax%', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(8),
                          child: pw.Text('Amount', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                        ),
                      ],
                    ),
                    // Items
                    ...invoice.items.map((item) {
                      return pw.TableRow(
                        children: [
                          pw.Padding(
                            padding: const pw.EdgeInsets.all(8),
                            child: pw.Text(item.item?.name ?? 'Item'),
                          ),
                          pw.Padding(
                            padding: const pw.EdgeInsets.all(8),
                            child: pw.Text('${item.quantity}'),
                          ),
                          pw.Padding(
                            padding: const pw.EdgeInsets.all(8),
                            child: pw.Text('₹${item.unitPrice.toStringAsFixed(2)}'),
                          ),
                          pw.Padding(
                            padding: const pw.EdgeInsets.all(8),
                            child: pw.Text('${item.taxRate}%'),
                          ),
                          pw.Padding(
                            padding: const pw.EdgeInsets.all(8),
                            child: pw.Text('₹${item.total.toStringAsFixed(2)}'),
                          ),
                        ],
                      );
                    }).toList(),
                  ],
                ),
                
                pw.SizedBox(height: 20),
                
                // Totals
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.end,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text('Subtotal: '),
                            pw.SizedBox(width: 20),
                            pw.Text('₹${invoice.subtotal.toStringAsFixed(2)}'),
                          ],
                        ),
                        pw.SizedBox(height: 5),
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text('Tax: '),
                            pw.SizedBox(width: 20),
                            pw.Text('₹${invoice.taxAmount.toStringAsFixed(2)}'),
                          ],
                        ),
                        pw.Divider(),
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text(
                              'Total: ',
                              style: pw.TextStyle(
                                fontSize: 16,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.SizedBox(width: 20),
                            pw.Text(
                              '₹${invoice.totalAmount.toStringAsFixed(2)}',
                              style: pw.TextStyle(
                                fontSize: 16,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
                
                pw.SizedBox(height: 30),
                
                // Notes
                if (invoice.notes != null) ...[
                  pw.Text(
                    'Notes:',
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 5),
                  pw.Text(invoice.notes!, style: const pw.TextStyle(fontSize: 10)),
                ],
                
                pw.Spacer(),
                
                // Footer
                pw.Divider(),
                pw.Text(
                  'Thank you for your business!',
                  style: const pw.TextStyle(fontSize: 10),
                  textAlign: pw.TextAlign.center,
                ),
              ],
            );
          },
        ),
      );
      
      print('✅ PDF generated successfully');
      return pdf.save();
    } catch (e) {
      print('❌ Error generating PDF: $e');
      throw Exception('Failed to generate PDF: $e');
    }
  }
}
