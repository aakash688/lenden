import 'package:flutter/material.dart';
import '../../../../../shared/models/chat_message_model.dart';
import 'package:intl/intl.dart';

/// Text message bubble - regular chat message
class TextMessageBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isMe;

  const TextMessageBubble({
    super.key,
    required this.message,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    final timeText = DateFormat.jm().format(message.createdAt);
    final status = message.messageStatus ?? 'sent';

    IconData? statusIcon;
    Color? statusColor;
    if (isMe) {
      if (status == 'read') {
        statusIcon = Icons.done_all;
        statusColor = Colors.blue;
      } else if (status == 'delivered') {
        statusIcon = Icons.done_all;
        statusColor = Colors.grey[600];
      } else {
        statusIcon = Icons.done;
        statusColor = Colors.grey[600];
      }
    }

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isMe ? Colors.green.shade100 : Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withValues(alpha: 0.2),
              blurRadius: 2,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              message.content ?? '',
              style: const TextStyle(fontSize: 15),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  timeText,
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey[600],
                  ),
                ),
                if (isMe && statusIcon != null) ...[
                  const SizedBox(width: 4),
                  Icon(
                    statusIcon,
                    size: 14,
                    color: statusColor,
                  ),
                ],
              ],
            )
          ],
        ),
      ),
    );
  }
}
