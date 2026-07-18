import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../shared/models/chat_message_model.dart';
import '../../../orders/presentation/screens/quote_detail_screen.dart';
import '../../../orders/presentation/screens/rfq_detail_screen.dart';
import '../../../orders/presentation/screens/po_detail_screen.dart';
import '../../../orders/presentation/screens/dc_detail_screen.dart';
import '../../../invoices/presentation/screens/invoice_detail_screen.dart';
import '../../../payments/presentation/screens/payment_detail_screen.dart';

/// WhatsApp-style message bubble
class MessageBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isMe;
  final BuildContext? context;

  const MessageBubble({
    super.key,
    required this.message,
    required this.isMe,
    this.context,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        decoration: BoxDecoration(
          color: isMe ? const Color(0xFFDCF8C6) : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(12),
            topRight: const Radius.circular(12),
            bottomLeft: isMe ? const Radius.circular(12) : const Radius.circular(0),
            bottomRight: isMe ? const Radius.circular(0) : const Radius.circular(12),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withValues(alpha: 0.2),
              blurRadius: 2,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Message content based on type
            _buildMessageContent(),

            const SizedBox(height: 4),

            // Time and status
            Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  DateFormat.jm().format(message.createdAt.toLocal()),
                  style: TextStyle(
                    fontSize: 11,
                    color: isMe ? Colors.green[800] : Colors.grey[600],
                  ),
                ),
                if (isMe) ...[
                  const SizedBox(width: 4),
                  // Show message status: single tick (sent), double tick (delivered), blue double tick (read)
                  _buildMessageStatusIcon(),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageContent() {
    switch (message.type) {
      case MessageType.text:
        return Text(
          message.content ?? '',
          style: const TextStyle(fontSize: 15),
        );

      case MessageType.image:
        return _buildStructuredMessage(
          icon: Icons.photo,
          title: 'Photo',
          subtitle: 'Tap to view',
          color: Colors.green,
          onTap: null, // Image rendering handled in dedicated chat bubbles
        );

      case MessageType.rfq:
        return _buildStructuredMessage(
          icon: Icons.request_quote,
          title: 'Request for Quote',
          subtitle: 'View details',
          color: Colors.orange,
          onTap: message.referenceId != null
              ? () => _navigateToRFQ(message.referenceId!)
              : null,
        );

      case MessageType.quote:
        return _buildStructuredMessage(
          icon: Icons.description,
          title: 'Quote',
          subtitle: 'View and approve',
          color: Colors.blue,
          onTap: message.referenceId != null
              ? () => _navigateToQuote(message.referenceId!)
              : null,
        );

      case MessageType.po:
        return _buildStructuredMessage(
          icon: Icons.shopping_cart,
          title: 'Purchase Order',
          subtitle: 'View order details',
          color: Colors.purple,
          onTap: message.referenceId != null
              ? () => _navigateToPO(message.referenceId!)
              : null,
        );

      case MessageType.dc:
        return _buildStructuredMessage(
          icon: Icons.local_shipping,
          title: 'Delivery Challan',
          subtitle: 'Track delivery',
          color: Colors.teal,
          onTap: message.referenceId != null
              ? () => _navigateToDC(message.referenceId!)
              : null,
        );

      case MessageType.invoice:
        return _buildStructuredMessage(
          icon: Icons.receipt_long,
          title: 'Invoice',
          subtitle: 'View invoice',
          color: Colors.red,
          onTap: message.referenceId != null
              ? () => _navigateToInvoice(message.referenceId!)
              : null,
        );

      case MessageType.payment:
        return _buildStructuredMessage(
          icon: Icons.payment,
          title: 'Payment',
          subtitle: 'View payment details',
          color: Colors.green,
          onTap: message.referenceId != null
              ? () => _navigateToPayment(message.referenceId!)
              : null,
        );

      case MessageType.statusUpdate:
        return _buildStructuredMessage(
          icon: Icons.update,
          title: 'Status Update',
          subtitle: message.content ?? 'Status changed',
          color: Colors.blue,
          onTap: message.referenceId != null && message.referenceType != null
              ? () => _navigateToReference(message.referenceId!, message.referenceType!)
              : null,
        );

      case MessageType.system:
        return Text(
          message.content ?? '',
          style: TextStyle(
            fontSize: 13,
            color: Colors.grey[600],
            fontStyle: FontStyle.italic,
          ),
          textAlign: TextAlign.center,
        );
    }
  }

  void _navigateToQuote(String quoteId) {
    if (context == null) return;
    Navigator.push(
      context!,
      MaterialPageRoute(
        builder: (_) => QuoteDetailScreen(quoteId: quoteId),
      ),
    );
  }

  void _navigateToRFQ(String rfqId) {
    if (context == null) return;
    Navigator.push(
      context!,
      MaterialPageRoute(
        builder: (_) => RfqDetailScreen(rfqId: rfqId),
      ),
    );
  }

  void _navigateToPO(String poId) {
    if (context == null) return;
    Navigator.push(
      context!,
      MaterialPageRoute(
        builder: (_) => PODetailScreen(poId: poId),
      ),
    );
  }

  void _navigateToDC(String dcId) {
    if (context == null) return;
    Navigator.push(
      context!,
      MaterialPageRoute(
        builder: (_) => DCDetailScreen(dcId: dcId),
      ),
    );
  }

  void _navigateToInvoice(String invoiceId) {
    if (context == null) return;
    Navigator.push(
      context!,
      MaterialPageRoute(
        builder: (_) => InvoiceDetailScreen(invoiceId: invoiceId),
      ),
    );
  }

  void _navigateToPayment(String paymentId) {
    if (context == null) return;
    Navigator.push(
      context!,
      MaterialPageRoute(
        builder: (_) => PaymentDetailScreen(paymentId: paymentId),
      ),
    );
  }

  void _navigateToReference(String referenceId, String referenceType) {
    if (context == null) return;
    switch (referenceType) {
      case 'rfq':
        _navigateToRFQ(referenceId);
        break;
      case 'quote':
        _navigateToQuote(referenceId);
        break;
      case 'po':
        _navigateToPO(referenceId);
        break;
      case 'dc':
        _navigateToDC(referenceId);
        break;
      case 'invoice':
        _navigateToInvoice(referenceId);
        break;
      case 'payment':
        _navigateToPayment(referenceId);
        break;
    }
  }

  Widget _buildStructuredMessage({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    VoidCallback? onTap,
  }) {
    Widget content = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[700],
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: color),
        ],
      ),
    );

    if (onTap != null && context != null) {
      return GestureDetector(
        onTap: onTap,
        child: content,
      );
    }

    return content;
  }

  /// Build message status icon (clock, single tick, double tick, blue double tick)
  /// WhatsApp-style status indicators
  Widget _buildMessageStatusIcon() {
    final status = message.messageStatus ?? 'sent';
    final isRead = message.isReadStatus;
    
    // Check metadata for offline/queued state
    final metadata = message.metadata;
    // NOTE: We only treat `queued` as a local-only hint.
    // Never trust/consume `synced` from metadata, because server rows might contain it
    // (older builds wrote local flags into server metadata).
    final metaQueued = metadata != null && metadata['queued'] == true;
    
    // Pending/Queued state (offline messages)
    final terminalStatus = status == 'sent' || status == 'delivered' || status == 'read';
    if (status == 'pending' || status == 'queued' || status == 'sending' || (metaQueued && !terminalStatus)) {
      // Clock icon (message queued, waiting to send)
      return Icon(
        Icons.access_time,
        size: 16,
        color: Colors.grey[600],
      );
    }
    
    // Read state
    if (status == 'read' || isRead) {
      // Blue double tick (read)
      return Icon(
        Icons.done_all,
        size: 16,
        color: Colors.blue,
      );
    } 
    
    // Delivered state
    if (status == 'delivered' || message.isDelivered) {
      // Gray double tick (delivered)
      return Icon(
        Icons.done_all,
        size: 16,
        color: Colors.grey[600],
      );
    } 
    
    // Default: Sent state
    // Single tick (sent but not yet delivered)
    return Icon(
      Icons.done,
      size: 16,
      color: Colors.grey[600],
    );
  }
}
