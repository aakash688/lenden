import 'package:flutter/material.dart';

/// Dialog shown when user wants to delete messages
/// Offers "Delete for me" and "Delete for everyone" options
class DeleteMessageDialog extends StatelessWidget {
  final int messageCount;
  final bool canDeleteForEveryone;
  final VoidCallback onDeleteForMe;
  final VoidCallback? onDeleteForEveryone;

  const DeleteMessageDialog({
    super.key,
    required this.messageCount,
    required this.canDeleteForEveryone,
    required this.onDeleteForMe,
    this.onDeleteForEveryone,
  });

  @override
  Widget build(BuildContext context) {
    final isPlural = messageCount > 1;
    
    return AlertDialog(
      title: Text(
        'Delete ${isPlural ? '$messageCount messages' : 'message'}?',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            canDeleteForEveryone
                ? 'Choose how to delete ${isPlural ? 'these messages' : 'this message'}:'
                : 'This will delete ${isPlural ? 'these messages' : 'this message'} for you. Other participants will still see ${isPlural ? 'them' : 'it'}.',
          ),
          if (canDeleteForEveryone) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.orange[50],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange[200]!),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 16, color: Colors.orange[700]),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'You can only delete for everyone within 5 minutes',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.orange[900],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
      actions: [
        // Cancel
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),

        // Delete for me
        TextButton(
          onPressed: () {
            Navigator.pop(context);
            onDeleteForMe();
          },
          child: const Text(
            'Delete for Me',
            style: TextStyle(color: Colors.orange),
          ),
        ),

        // Delete for everyone (only if allowed)
        if (canDeleteForEveryone && onDeleteForEveryone != null)
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              onDeleteForEveryone!();
            },
            style: TextButton.styleFrom(
              foregroundColor: Colors.red,
            ),
            child: const Text('Delete for Everyone'),
          ),
      ],
    );
  }

  /// Show the dialog
  static Future<void> show(
    BuildContext context, {
    required int messageCount,
    required bool canDeleteForEveryone,
    required VoidCallback onDeleteForMe,
    VoidCallback? onDeleteForEveryone,
  }) {
    return showDialog(
      context: context,
      builder: (context) => DeleteMessageDialog(
        messageCount: messageCount,
        canDeleteForEveryone: canDeleteForEveryone,
        onDeleteForMe: onDeleteForMe,
        onDeleteForEveryone: onDeleteForEveryone,
      ),
    );
  }
}
