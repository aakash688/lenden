import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/providers/chat_providers.dart';

/// Banner that shows when device is offline
/// Also shows pending message count
class ConnectionBanner extends ConsumerWidget {
  const ConnectionBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connectionStatus = ref.watch(connectionStatusProvider);
    final pendingCount = ref.watch(pendingMessageCountProvider);

    return connectionStatus.when(
      data: (isOnline) {
        if (isOnline) {
          // Show syncing banner briefly if there are pending messages
          return pendingCount.when(
            data: (count) {
              if (count > 0) {
                return _buildSyncingBanner(count);
              }
              return const SizedBox.shrink();
            },
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          );
        } else {
          // Show offline banner
          return pendingCount.when(
            data: (count) => _buildOfflineBanner(count),
            loading: () => _buildOfflineBanner(0),
            error: (_, __) => _buildOfflineBanner(0),
          );
        }
      },
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
    );
  }

  Widget _buildOfflineBanner(int pendingCount) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Colors.orange[100],
      child: Row(
        children: [
          const Icon(
            Icons.cloud_off,
            size: 16,
            color: Colors.orange,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              pendingCount > 0
                  ? 'No connection. $pendingCount message${pendingCount > 1 ? 's' : ''} will send when online.'
                  : 'No connection. Messages will send when online.',
              style: const TextStyle(
                fontSize: 12,
                color: Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSyncingBanner(int pendingCount) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Colors.blue[50],
      child: Row(
        children: [
          SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.blue[700]!),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Syncing $pendingCount message${pendingCount > 1 ? 's' : ''}...',
              style: TextStyle(
                fontSize: 12,
                color: Colors.blue[900],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
