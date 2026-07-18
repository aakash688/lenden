import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/fcm_service.dart';

/// Model for notification
class NotificationModel {
  final String id;
  final String type;
  final String title;
  final String body;
  final String? referenceId;
  final bool isRead;
  final DateTime createdAt;
  final Map<String, dynamic>? data;

  NotificationModel({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    this.referenceId,
    required this.isRead,
    required this.createdAt,
    this.data,
  });

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    return NotificationModel(
      id: json['id'] as String,
      type: json['type'] as String,
      title: json['title'] as String,
      body: json['body'] as String,
      referenceId: json['reference_id'] as String?,
      isRead: json['is_read'] as bool? ?? false,
      createdAt: DateTime.parse(json['created_at'] as String),
      data: json['data'] as Map<String, dynamic>?,
    );
  }
}

/// Provider for FCM service
final fcmServiceProvider = Provider<FCMService>((ref) {
  return FCMService(supabase);
});

/// Provider for notifications list
final notificationsProvider = FutureProvider.autoDispose<List<NotificationModel>>((ref) async {
  final user = ref.watch(authStateProvider).user;
  if (user == null) throw Exception('User not authenticated');

  final response = await supabase
      .from('notifications')
      .select()
      .eq('user_id', user.id)
      .order('created_at', ascending: false)
      .limit(50);

  return response.map<NotificationModel>((json) => NotificationModel.fromJson(json)).toList();
});

/// Provider for unread count
final unreadCountProvider = FutureProvider.autoDispose<int>((ref) async {
  final user = ref.watch(authStateProvider).user;
  if (user == null) return 0;

  final fcmService = ref.watch(fcmServiceProvider);
  return fcmService.getUnreadCount(user.id);
});

/// Notifications screen
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notificationsAsync = ref.watch(notificationsProvider);
    final user = ref.watch(authStateProvider).user;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            icon: const Icon(Icons.done_all),
            tooltip: 'Mark all as read',
            onPressed: () async {
              if (user != null) {
                final fcmService = ref.read(fcmServiceProvider);
                await fcmService.markAllAsRead(user.id);
                ref.invalidate(notificationsProvider);
                ref.invalidate(unreadCountProvider);

                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('All notifications marked as read'),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              }
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(notificationsProvider);
          ref.invalidate(unreadCountProvider);
        },
        child: notificationsAsync.when(
          data: (notifications) {
            if (notifications.isEmpty) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.notifications_off_outlined,
                      size: 80,
                      color: Colors.grey[400],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No notifications yet',
                      style: TextStyle(
                        fontSize: 18,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              );
            }

            // Group notifications by date
            final groupedNotifications = _groupByDate(notifications);

            return ListView.builder(
              itemCount: groupedNotifications.length,
              itemBuilder: (context, index) {
                final entry = groupedNotifications.entries.elementAt(index);
                final dateLabel = entry.key;
                final dayNotifications = entry.value;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Text(
                        dateLabel,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey[600],
                        ),
                      ),
                    ),
                    ...dayNotifications.map((notification) {
                      return _buildNotificationTile(
                        context,
                        ref,
                        notification,
                      );
                    }),
                  ],
                );
              },
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stack) => Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 60, color: Colors.red),
                const SizedBox(height: 16),
                Text('Error: $error'),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => ref.invalidate(notificationsProvider),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Map<String, List<NotificationModel>> _groupByDate(List<NotificationModel> notifications) {
    final Map<String, List<NotificationModel>> grouped = {};

    for (final notification in notifications) {
      final date = notification.createdAt;
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final yesterday = today.subtract(const Duration(days: 1));
      final notificationDate = DateTime(date.year, date.month, date.day);

      String label;
      if (notificationDate == today) {
        label = 'Today';
      } else if (notificationDate == yesterday) {
        label = 'Yesterday';
      } else {
        label = DateFormat('MMM dd, yyyy').format(date);
      }

      grouped.putIfAbsent(label, () => []);
      grouped[label]!.add(notification);
    }

    return grouped;
  }

  Widget _buildNotificationTile(
    BuildContext context,
    WidgetRef ref,
    NotificationModel notification,
  ) {
    final icon = _getIconForType(notification.type);
    final color = _getColorForType(notification.type);

    return Dismissible(
      key: Key(notification.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: Colors.red,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      onDismissed: (direction) {
        // Delete notification (you would implement this in FCMService)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${notification.title} dismissed'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () {
                // Undo deletion
                ref.invalidate(notificationsProvider);
              },
            ),
          ),
        );
      },
      child: Container(
        color: notification.isRead ? Colors.transparent : Colors.blue.withOpacity(0.05),
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: color.withOpacity(0.2),
            child: Icon(icon, color: color, size: 20),
          ),
          title: Text(
            notification.title,
            style: TextStyle(
              fontWeight: notification.isRead ? FontWeight.normal : FontWeight.bold,
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 4),
              Text(notification.body),
              const SizedBox(height: 4),
              Text(
                _formatTime(notification.createdAt),
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[600],
                ),
              ),
            ],
          ),
          trailing: !notification.isRead
              ? Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Colors.blue,
                    shape: BoxShape.circle,
                  ),
                )
              : null,
          onTap: () async {
            // Mark as read
            if (!notification.isRead) {
              final fcmService = ref.read(fcmServiceProvider);
              await fcmService.markAsRead(notification.id);
              ref.invalidate(notificationsProvider);
              ref.invalidate(unreadCountProvider);
            }

            // Navigate to relevant screen based on type and referenceId
            _handleNotificationTap(context, notification);
          },
        ),
      ),
    );
  }

  IconData _getIconForType(String type) {
    switch (type) {
      case 'rfq':
        return Icons.request_quote;
      case 'quote':
        return Icons.description;
      case 'po':
        return Icons.shopping_cart;
      case 'dc':
        return Icons.local_shipping;
      case 'invoice':
        return Icons.receipt;
      case 'payment':
        return Icons.payment;
      case 'chat':
        return Icons.chat;
      case 'status_update':
        return Icons.update;
      default:
        return Icons.notifications;
    }
  }

  Color _getColorForType(String type) {
    switch (type) {
      case 'rfq':
        return Colors.blue;
      case 'quote':
        return Colors.green;
      case 'po':
        return Colors.orange;
      case 'dc':
        return Colors.purple;
      case 'invoice':
        return Colors.red;
      case 'payment':
        return Colors.teal;
      case 'chat':
        return Colors.indigo;
      default:
        return Colors.grey;
    }
  }

  String _formatTime(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inMinutes < 1) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else {
      return DateFormat('MMM dd, HH:mm').format(dateTime);
    }
  }

  void _handleNotificationTap(BuildContext context, NotificationModel notification) {
    // Navigate based on notification type
    // This would need to be integrated with your routing system
    print('Tapped notification: ${notification.type} - ${notification.referenceId}');

    // Example navigation logic:
    // switch (notification.type) {
    //   case 'chat':
    //     Navigator.pushNamed(context, '/chat-detail', arguments: {...});
    //     break;
    //   case 'invoice':
    //     Navigator.pushNamed(context, '/invoice-detail', arguments: {...});
    //     break;
    //   // ... other cases
    // }
  }
}
