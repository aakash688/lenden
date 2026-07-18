import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/config/supabase_config.dart';
import '../../../payments/data/payments_repository.dart';
import '../../data/chat_repository.dart';

/// Debounced auto-reminders in chat for unscheduled outstanding (vendor side).
class CollectionReminderService {
  CollectionReminderService._();

  /// Sends at most [maxChats] reminders per day per device (free-tier friendly).
  static Future<void> maybeSendUnscheduledReminders({
    required String vendorId,
    int maxChats = 3,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateTime.now().toIso8601String().split('T').first;
    final paymentsRepo = PaymentsRepository(supabase);
    final chatRepo = ChatRepository(supabase);

    final outstanding = await paymentsRepo.getVendorUnscheduledOutstanding(vendorId);
    var sent = 0;
    for (final row in outstanding) {
      if (sent >= maxChats) break;
      final key = 'reminder_unsched_${vendorId}_${row.counterpartyId}_$today';
      if (prefs.getBool(key) == true) continue;

      final chatId = await chatRepo.findChatIdForUsers(vendorId, row.counterpartyId);
      if (chatId == null) continue;

      await chatRepo.sendSystemReminder(
        chatId: chatId,
        senderId: vendorId,
        body:
            'LenDen: Outstanding ₹${row.balance.toStringAsFixed(2)} for ${row.displayName}. Please schedule or record a payment.',
        kind: 'unscheduled_payment',
      );
      await prefs.setBool(key, true);
      sent++;
    }
  }
}
