import 'package:flutter/material.dart';
import '../../../../../shared/models/chat_message_model.dart';

/// Payment message bubble - green success card
class PaymentMessageBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isMe;

  const PaymentMessageBubble({
    super.key,
    required this.message,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    final metadata = message.metadata ?? {};
    final number = metadata['number'] ?? 'N/A';
    final amount = metadata['amount'] ?? 0;
    final invoiceNumber = metadata['invoiceNumber'] ?? '';
    final method = metadata['method'] ?? 'cash';

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.green.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green.shade300, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with checkmark
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.green.shade100,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Row(
              children: [
                Icon(Icons.check_circle, color: Colors.green.shade700, size: 28),
                const SizedBox(width: 8),
                const Text(
                  'Payment Received',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ),

          // Content
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '₹$amount',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.green,
                  ),
                ),
                const SizedBox(height: 8),
                Text('Payment #$number'),
                const SizedBox(height: 4),
                Text(
                  'For Invoice #$invoiceNumber',
                  style: TextStyle(color: Colors.grey[700], fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  'Method: ${method.toUpperCase()}',
                  style: TextStyle(color: Colors.grey[600], fontSize: 12),
                ),
              ],
            ),
          ),

          // View details button
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pushNamed(
                    context,
                    '/payment-detail',
                    arguments: message.referenceId,
                  );
                },
                icon: const Icon(Icons.visibility),
                label: const Text('View Details'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.green.shade700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
