import 'package:flutter/material.dart';

/// Custom AppBar for message selection mode
/// Shows count of selected messages and action buttons
class SelectionAppBar extends StatelessWidget implements PreferredSizeWidget {
  final int selectedCount;
  final VoidCallback onClose;
  final VoidCallback onDelete;
  final VoidCallback? onStar;
  final VoidCallback? onForward;
  final bool canDeleteForEveryone;

  const SelectionAppBar({
    super.key,
    required this.selectedCount,
    required this.onClose,
    required this.onDelete,
    this.onStar,
    this.onForward,
    this.canDeleteForEveryone = false,
  });

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: Colors.blue[700],
      leading: IconButton(
        icon: const Icon(Icons.close, color: Colors.white),
        onPressed: onClose,
        tooltip: 'Cancel',
      ),
      title: Text(
        '$selectedCount selected',
        style: const TextStyle(color: Colors.white),
      ),
      actions: [
        // Star messages
        if (onStar != null)
          IconButton(
            icon: const Icon(Icons.star_border, color: Colors.white),
            onPressed: onStar,
            tooltip: 'Star',
          ),

        // Forward messages
        if (onForward != null)
          IconButton(
            icon: const Icon(Icons.forward, color: Colors.white),
            onPressed: onForward,
            tooltip: 'Forward',
          ),

        // Delete messages
        IconButton(
          icon: const Icon(Icons.delete, color: Colors.white),
          onPressed: onDelete,
          tooltip: 'Delete',
        ),

        const SizedBox(width: 8),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}
