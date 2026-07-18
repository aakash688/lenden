import 'package:flutter/material.dart';
import '../../../../shared/models/chat_message_model.dart';

/// Wrapper widget for message bubbles that handles selection mode
/// This allows long-press to select messages and tap to toggle selection
class MessageSelectionWrapper extends StatelessWidget {
  final ChatMessageModel message;
  final bool isMe;
  final bool selectionMode;
  final bool isSelected;
  final VoidCallback onLongPress;
  final VoidCallback onTap;
  final Widget child;

  const MessageSelectionWrapper({
    super.key,
    required this.message,
    required this.isMe,
    required this.selectionMode,
    required this.isSelected,
    required this.onLongPress,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPress: selectionMode ? null : onLongPress,
      onTap: selectionMode ? onTap : null,
      child: Stack(
        children: [
          // Original message bubble
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            decoration: BoxDecoration(
              border: isSelected
                  ? Border.all(color: Colors.blue, width: 2)
                  : null,
              borderRadius: BorderRadius.circular(12),
            ),
            child: child,
          ),

          // Selection checkbox (top-right corner)
          if (selectionMode)
            Positioned(
              top: 8,
              right: isMe ? 8 : null,
              left: !isMe ? 8 : null,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.2),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: isSelected ? Colors.blue : Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected ? Colors.blue : Colors.grey,
                      width: 2,
                    ),
                  ),
                  child: isSelected
                      ? const Icon(
                          Icons.check,
                          size: 16,
                          color: Colors.white,
                        )
                      : null,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
