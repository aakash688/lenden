import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../shared/models/chat_message_model.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../../../shared/models/user_model.dart';
import '../../../../orders/presentation/providers/orders_provider.dart';

/// Quote message bubble - green card with Accept/Decline buttons
class QuoteMessageBubble extends ConsumerWidget {
  final ChatMessageModel message;
  final bool isMe;

  const QuoteMessageBubble({
    super.key,
    required this.message,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(authStateProvider).user;
    final metadata = message.metadata ?? {};
    final number = metadata['number'] ?? 'N/A';
    final itemCount = metadata['itemCount'] ?? 0;
    final total = metadata['total'] ?? 0;
    final validUntil = metadata['validUntil'];
    final status = (metadata['status'] as String?) ?? 'sent';
    final statusChangedAt = metadata['statusChangedAt'];
    final canAct = status == 'sent';
    final canBuyerAccept = me?.role == UserRole.buyer;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.green.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.green.shade100,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Row(
              children: [
                Icon(Icons.receipt_long, color: Colors.green.shade700),
                const SizedBox(width: 8),
                const Text(
                  'Quote Received',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Text(
                  '₹$total',
                  style: const TextStyle(
                    fontSize: 18,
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
                Text('Quote #$number'),
                const SizedBox(height: 4),
                Text(
                  '$itemCount items',
                  style: TextStyle(color: Colors.grey[700]),
                ),
                if (validUntil != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Valid until: $validUntil',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ],
            ),
          ),

          // Action buttons
          if (!isMe) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pushNamed(
                          context,
                          '/quote-detail',
                          arguments: message.referenceId,
                        );
                      },
                      icon: const Icon(Icons.visibility),
                      label: const Text('View'),
                    ),
                  ),
                  if (canAct && canBuyerAccept) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          // Quick accept from chat (only while status is still sent)
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Accept Quote?'),
                              content: Text('Accept quote for ₹$total?'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('Cancel'),
                                ),
                                ElevatedButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('Accept'),
                                ),
                              ],
                            ),
                          );

                          if (confirmed == true && context.mounted) {
                            if (me == null) return;
                            await ref.read(ordersStateProvider.notifier).approveQuote(
                                  message.referenceId!,
                                  actorId: me.id,
                                  actorRole: 'buyer',
                                  approvedOnBehalf: false,
                                );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Quote accepted!')),
                              );
                            }
                          }
                        },
                        icon: const Icon(Icons.check),
                        label: const Text('Accept'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (!canAct)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Text(
                  statusChangedAt != null ? 'Status: $status (at $statusChangedAt)' : 'Status: $status',
                  style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
