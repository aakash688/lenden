import 'package:flutter/material.dart';
import '../../../../../shared/models/chat_message_model.dart';

/// RFQ message bubble - blue card with summary
class RfqMessageBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isMe;

  const RfqMessageBubble({
    super.key,
    required this.message,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    final metadata = message.metadata ?? {};
    final number = metadata['number'] ?? 'N/A';
    final itemCount = metadata['itemCount'] ?? 0;
    final estimatedTotal = metadata['estimatedTotal'] ?? 0;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.blue.shade100,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Row(
              children: [
                Icon(Icons.request_quote, color: Colors.blue.shade700),
                const SizedBox(width: 8),
                const Text(
                  'Request for Quotation',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                if (estimatedTotal > 0)
                  Text(
                    '~₹$estimatedTotal',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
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
                Text('RFQ #$number'),
                const SizedBox(height: 4),
                Text(
                  '$itemCount items',
                  style: TextStyle(color: Colors.grey[700]),
                ),
              ],
            ),
          ),

          // Action button
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  // TODO: Navigate to RFQ detail
                  Navigator.pushNamed(
                    context,
                    '/rfq-detail',
                    arguments: message.referenceId,
                  );
                },
                icon: const Icon(Icons.visibility),
                label: const Text('View Details'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.blue.shade700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
