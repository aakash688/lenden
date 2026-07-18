import 'package:flutter/material.dart';
import '../../../../../shared/models/chat_message_model.dart';

/// DC message bubble - purple card with delivery status
class DCMessageBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isMe;

  const DCMessageBubble({
    super.key,
    required this.message,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    final metadata = message.metadata ?? {};
    final number = metadata['number'] ?? 'N/A';
    final poNumber = metadata['poNumber'] ?? '';
    final itemCount = metadata['itemCount'] ?? 0;
    final status = metadata['status'] ?? 'pending';

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.purple.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.purple.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.purple.shade100,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Row(
              children: [
                Icon(Icons.local_shipping, color: Colors.purple.shade700),
                const SizedBox(width: 8),
                const Text(
                  'Delivery Challan',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _getStatusColor(status),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    status.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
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
                Text('DC #$number'),
                const SizedBox(height: 4),
                Text(
                  'For PO #$poNumber',
                  style: TextStyle(color: Colors.grey[700], fontSize: 12),
                ),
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
                  Navigator.pushNamed(
                    context,
                    '/dc-detail',
                    arguments: message.referenceId,
                  );
                },
                icon: const Icon(Icons.visibility),
                label: const Text('View Details'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.purple.shade700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Colors.orange;
      case 'in_transit':
        return Colors.blue;
      case 'delivered':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }
}
