import 'package:flutter/material.dart';

/// Shows message sync status (pending, syncing, failed)
class MessageQueueIndicator extends StatelessWidget {
  final String status; // 'pending', 'syncing', 'sent', 'failed'
  final VoidCallback? onRetry;

  const MessageQueueIndicator({
    super.key,
    required this.status,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case 'pending':
      case 'queued':
        return _buildPendingIndicator();
      case 'syncing':
        return _buildSyncingIndicator();
      case 'failed':
        return _buildFailedIndicator();
      case 'sent':
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildPendingIndicator() {
    return const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(width: 4),
        Icon(Icons.schedule, size: 12, color: Colors.grey),
        SizedBox(width: 2),
        Text(
          'Waiting...',
          style: TextStyle(fontSize: 10, color: Colors.grey),
        ),
      ],
    );
  }

  Widget _buildSyncingIndicator() {
    return const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(width: 4),
        SizedBox(
          width: 10,
          height: 10,
          child: CircularProgressIndicator(
            strokeWidth: 1.5,
            valueColor: AlwaysStoppedAnimation<Color>(Colors.blue),
          ),
        ),
        SizedBox(width: 4),
        Text(
          'Sending...',
          style: TextStyle(fontSize: 10, color: Colors.blue),
        ),
      ],
    );
  }

  Widget _buildFailedIndicator() {
    return GestureDetector(
      onTap: onRetry,
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: 4),
          Icon(Icons.error, size: 12, color: Colors.red),
          SizedBox(width: 2),
          Text(
            'Tap to retry',
            style: TextStyle(fontSize: 10, color: Colors.red),
          ),
        ],
      ),
    );
  }
}
