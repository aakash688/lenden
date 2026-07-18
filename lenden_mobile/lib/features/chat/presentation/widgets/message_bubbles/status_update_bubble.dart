import 'package:flutter/material.dart';
import '../../../../../shared/models/chat_message_model.dart';
import 'package:intl/intl.dart';

/// Status update bubble - centered gray text for status changes
class StatusUpdateBubble extends StatelessWidget {
  final ChatMessageModel message;

  const StatusUpdateBubble({
    super.key,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    final metadata = message.metadata ?? {};
    final statusMessage = metadata['message'] ?? 'Status updated';

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.grey.shade200,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.info_outline,
                size: 16,
                color: Colors.grey.shade700,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  children: [
                    Text(
                      statusMessage,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade800,
                        fontWeight: FontWeight.w500,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      DateFormat.jm().format(message.createdAt),
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
