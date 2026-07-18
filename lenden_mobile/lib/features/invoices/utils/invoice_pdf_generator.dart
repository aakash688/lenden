import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import '../../../shared/models/invoice_model.dart';

/// PDF generator for invoices
class InvoicePdfGenerator {
  /// Generate and share invoice PDF
  static Future<void> generateInvoice({
    required InvoiceModel invoice,
    required String vendorName,
    required String vendorAddress,
    required String? vendorGstin,
    required String buyerName,
    required String buyerAddress,
    required String? buyerGstin,
  }) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return [
            _buildHeader(invoice, vendorName, vendorGstin),
            pw.SizedBox(height: 20),
            _buildInvoiceDetails(invoice),
            pw.SizedBox(height: 20),
            _buildBuyerVendorDetails(
              vendorName,
              vendorAddress,
              vendorGstin,
              buyerName,
              buyerAddress,
              buyerGstin,
            ),
            pw.SizedBox(height: 20),
            _buildItemsTable(invoice),
            pw.SizedBox(height: 20),
            _buildTotals(invoice),
            pw.SizedBox(height: 40),
            _buildFooter(invoice),
          ];
        },
      ),
    );

    // Share PDF
    await Printing.sharePdf(
      bytes: await pdf.save(),
      filename: 'invoice-${invoice.invoiceNumber}.pdf',
    );
  }

  static pw.Widget _buildHeader(InvoiceModel invoice, String vendorName, String? gstin) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  vendorName,
                  style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold),
                ),
                if (gstin != null)
                  pw.Text(
                    'GSTIN: $gstin',
                    style: const pw.TextStyle(fontSize: 12),
                  ),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  invoice.gstApplicable ? 'TAX INVOICE' : 'INVOICE',
                  style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
                ),
              ],
            ),
          ],
        ),
        pw.Divider(thickness: 2),
      ],
    );
  }

  static pw.Widget _buildInvoiceDetails(InvoiceModel invoice) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('Invoice No: ${invoice.invoiceNumber}',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 4),
            pw.Text('Date: ${DateFormat.yMMMd().format(invoice.createdAt)}'),
            if (invoice.dueDate != null)
              pw.Text('Due Date: ${DateFormat.yMMMd().format(invoice.dueDate!)}'),
          ],
        ),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            _buildStatusBadge(invoice.status),
          ],
        ),
      ],
    );
  }

  static pw.Widget _buildStatusBadge(InvoiceStatus status) {
    PdfColor color;
    switch (status) {
      case InvoiceStatus.paid:
        color = PdfColors.green;
        break;
      case InvoiceStatus.partiallyPaid:
        color = PdfColors.orange;
        break;
      case InvoiceStatus.overdue:
        color = PdfColors.red;
        break;
      default:
        color = PdfColors.grey;
    }

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: pw.BoxDecoration(
        color: color,
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Text(
        status.value.toUpperCase(),
        style: pw.TextStyle(color: PdfColors.white, fontSize: 10, fontWeight: pw.FontWeight.bold),
      ),
    );
  }

  static pw.Widget _buildBuyerVendorDetails(
    String vendorName,
    String vendorAddress,
    String? vendorGstin,
    String buyerName,
    String buyerAddress,
    String? buyerGstin,
  ) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('From:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              pw.Text(vendorName, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              pw.Text(vendorAddress, style: const pw.TextStyle(fontSize: 10)),
              if (vendorGstin != null) pw.Text('GSTIN: $vendorGstin', style: const pw.TextStyle(fontSize: 10)),
            ],
          ),
        ),
        pw.SizedBox(width: 20),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('To:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              pw.Text(buyerName, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              pw.Text(buyerAddress, style: const pw.TextStyle(fontSize: 10)),
              if (buyerGstin != null) pw.Text('GSTIN: $buyerGstin', style: const pw.TextStyle(fontSize: 10)),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildItemsTable(InvoiceModel invoice) {
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300),
      children: [
        // Header
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColors.grey200),
          children: [
            _buildTableCell('Item', isHeader: true),
            _buildTableCell('Qty', isHeader: true),
            _buildTableCell('Unit', isHeader: true),
            _buildTableCell('Rate', isHeader: true, align: pw.TextAlign.right),
            _buildTableCell('Amount', isHeader: true, align: pw.TextAlign.right),
          ],
        ),
        // Items
        ...invoice.items.map((item) {
          return pw.TableRow(
            children: [
              _buildTableCell(item.item?.name ?? 'Item'),
              _buildTableCell('${item.quantity}'),
              _buildTableCell(item.item?.unit ?? '-'),
              _buildTableCell('₹${item.unitPrice.toStringAsFixed(2)}', align: pw.TextAlign.right),
              _buildTableCell('₹${item.totalPrice.toStringAsFixed(2)}', align: pw.TextAlign.right),
            ],
          );
        }),
      ],
    );
  }

  static pw.Widget _buildTableCell(String text, {bool isHeader = false, pw.TextAlign? align}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(8),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontWeight: isHeader ? pw.FontWeight.bold : pw.FontWeight.normal,
          fontSize: isHeader ? 12 : 10,
        ),
        textAlign: align,
      ),
    );
  }

  static pw.Widget _buildTotals(InvoiceModel invoice) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.end,
      children: [
        pw.Container(
          width: 250,
          child: pw.Column(
            children: [
              _buildTotalRow('Subtotal:', invoice.subtotal),
              if (invoice.discountAmount > 0) _buildTotalRow('Discount:', -invoice.discountAmount),
              if (invoice.otherCharges > 0) _buildTotalRow('Other Charges:', invoice.otherCharges),
              if (invoice.gstApplicable) ...[
                pw.Divider(),
                if (invoice.cgstAmount > 0) _buildTotalRow('CGST:', invoice.cgstAmount),
                if (invoice.sgstAmount > 0) _buildTotalRow('SGST:', invoice.sgstAmount),
                if (invoice.igstAmount > 0) _buildTotalRow('IGST:', invoice.igstAmount),
              ],
              pw.Divider(thickness: 2),
              _buildTotalRow('Total Amount:', invoice.totalAmount, isBold: true),
              if (invoice.paidAmount > 0) ...[
                _buildTotalRow('Paid:', -invoice.paidAmount),
                pw.Divider(),
                _buildTotalRow('Outstanding:', invoice.outstandingAmount, isBold: true),
              ],
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildTotalRow(String label, double amount, {bool isBold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal),
          ),
          pw.Text(
            '₹${amount.abs().toStringAsFixed(2)}',
            style: pw.TextStyle(fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildFooter(InvoiceModel invoice) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        if (invoice.gstApplicable)
          pw.Text(
            'This is a computer-generated invoice and requires no signature.',
            style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
        pw.SizedBox(height: 8),
        pw.Text(
          'Thank you for your business!',
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
        ),
      ],
    );
  }
}
