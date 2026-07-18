import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:postgrest/postgrest.dart';
import 'package:uuid/uuid.dart';
import '../../../shared/models/call_model.dart';

/// Repository for call operations
class CallRepository {
  final SupabaseClient _supabase;
  final _uuid = const Uuid();

  CallRepository(this._supabase);

  /// Create a new call
  Future<CallModel> createCall({
    required String chatId,
    required String callerId,
    required String calleeId,
    required CallType callType,
  }) async {
    try {
      print('📞 Creating ${callType.value} call for chat: $chatId');

      final callId = _uuid.v4();
      final now = DateTime.now().toIso8601String();

      final response = await _supabase.from('calls').insert({
        'id': callId,
        'chat_id': chatId,
        'caller_id': callerId,
        'callee_id': calleeId,
        'call_type': callType.value,
        'status': CallStatus.ringing.value,
        'created_at': now,
        'updated_at': now,
      }).select().single();

      print('✅ Call created: $callId');
      return CallModel.fromJson(response);
    } catch (e, stack) {
      print('❌ Error creating call: $e');
      print('Stack trace: $stack');
      rethrow;
    }
  }

  /// Update call status
  Future<CallModel> updateCallStatus({
    required String callId,
    required CallStatus status,
    DateTime? startedAt,
    DateTime? endedAt,
    int? durationSeconds,
    String? offerSdp,
    String? offerType,
    String? answerSdp,
    String? answerType,
  }) async {
    try {
      print('🔄 Updating call $callId status to ${status.value}');

      final updateData = <String, dynamic>{
        'status': status.value,
        'updated_at': DateTime.now().toIso8601String(),
      };

      if (startedAt != null) {
        updateData['started_at'] = startedAt.toIso8601String();
      }
      if (endedAt != null) {
        updateData['ended_at'] = endedAt.toIso8601String();
      }
      if (durationSeconds != null) {
        updateData['duration_seconds'] = durationSeconds;
      }
      if (offerSdp != null) {
        updateData['offer_sdp'] = offerSdp;
      }
      if (offerType != null) {
        updateData['offer_type'] = offerType;
      }
      if (answerSdp != null) {
        updateData['answer_sdp'] = answerSdp;
      }
      if (answerType != null) {
        updateData['answer_type'] = answerType;
      }

      try {
        final response = await _supabase
            .from('calls')
            .update(updateData)
            .eq('id', callId)
            .select()
            .single();

        print('✅ Call status updated');
        return CallModel.fromJson(response);
      } on PostgrestException catch (e, stack) {
        // Backwards compatibility:
        // Some deployments may not yet have signaling columns (offer_sdp/answer_sdp/etc).
        // In that case PostgREST returns PGRST204. Retry without those keys.
        final isMissingColumn = e.code == 'PGRST204' &&
            (e.message.contains('offer_sdp') ||
                e.message.contains('offer_type') ||
                e.message.contains('answer_sdp') ||
                e.message.contains('answer_type'));

        if (!isMissingColumn) {
          print('❌ Error updating call status: $e');
          print('Stack trace: $stack');
          rethrow;
        }

        print('⚠️ Signaling columns missing in Supabase. Retrying without offer/answer fields.');

        updateData.remove('offer_sdp');
        updateData.remove('offer_type');
        updateData.remove('answer_sdp');
        updateData.remove('answer_type');

        final response = await _supabase
            .from('calls')
            .update(updateData)
            .eq('id', callId)
            .select()
            .single();

        print('✅ Call status updated (without signaling columns)');
        return CallModel.fromJson(response);
      }
    } catch (e, stack) {
      print('❌ Error updating call status: $e');
      print('Stack trace: $stack');
      rethrow;
    }
  }

  /// Get a call by ID
  Future<CallModel?> getCallById(String callId) async {
    try {
      print('🔍 Fetching call: $callId');

      final response = await _supabase
          .from('calls')
          .select()
          .eq('id', callId)
          .maybeSingle();

      if (response == null) {
        print('⚠️ Call not found: $callId');
        return null;
      }

      return CallModel.fromJson(response);
    } catch (e, stack) {
      print('❌ Error fetching call: $e');
      print('Stack trace: $stack');
      return null;
    }
  }

  /// Get calls for a chat
  Future<List<CallModel>> getCallsForChat(
    String chatId, {
    int limit = 50,
  }) async {
    try {
      print('📞 Fetching calls for chat: $chatId');

      final response = await _supabase
          .from('calls')
          .select()
          .eq('chat_id', chatId)
          .order('created_at', ascending: false)
          .limit(limit);

      final calls = (response as List)
          .map((json) {
            try {
              return CallModel.fromJson(json);
            } catch (e) {
              print('⚠️ Warning: Failed to parse call: $e');
              return null;
            }
          })
          .whereType<CallModel>()
          .toList();

      print('✅ Fetched ${calls.length} calls');
      return calls;
    } catch (e, stack) {
      print('❌ Error fetching calls for chat: $e');
      print('Stack trace: $stack');
      return [];
    }
  }

  /// Get call history for a user (all calls they participated in)
  Future<List<CallModel>> getCallHistory({
    required String userId,
    int limit = 100,
  }) async {
    try {
      print('📜 Fetching call history for user: $userId');

      final response = await _supabase
          .from('calls')
          .select()
          .or('caller_id.eq.$userId,callee_id.eq.$userId')
          .order('created_at', ascending: false)
          .limit(limit);

      final calls = (response as List)
          .map((json) {
            try {
              return CallModel.fromJson(json);
            } catch (e) {
              print('⚠️ Warning: Failed to parse call: $e');
              return null;
            }
          })
          .whereType<CallModel>()
          .toList();

      print('✅ Fetched ${calls.length} calls in history');
      return calls;
    } catch (e, stack) {
      print('❌ Error fetching call history: $e');
      print('Stack trace: $stack');
      return [];
    }
  }

  /// Get active/ongoing calls for a user
  Future<List<CallModel>> getActiveCalls(String userId) async {
    try {
      print('🔔 Fetching active calls for user: $userId');

      final response = await _supabase
          .from('calls')
          .select()
          .or('caller_id.eq.$userId,callee_id.eq.$userId')
          .inFilter('status', ['ringing', 'connecting', 'active'])
          .order('created_at', ascending: false);

      final calls = (response as List)
          .map((json) {
            try {
              return CallModel.fromJson(json);
            } catch (e) {
              print('⚠️ Warning: Failed to parse active call: $e');
              return null;
            }
          })
          .whereType<CallModel>()
          .toList();

      print('✅ Found ${calls.length} active calls');
      return calls;
    } catch (e, stack) {
      print('❌ Error fetching active calls: $e');
      print('Stack trace: $stack');
      return [];
    }
  }

  /// End a call
  Future<CallModel> endCall({
    required String callId,
    required int durationSeconds,
  }) async {
    try {
      print('☎️ Ending call: $callId with duration: $durationSeconds seconds');

      return await updateCallStatus(
        callId: callId,
        status: CallStatus.ended,
        endedAt: DateTime.now(),
        durationSeconds: durationSeconds,
      );
    } catch (e, stack) {
      print('❌ Error ending call: $e');
      print('Stack trace: $stack');
      rethrow;
    }
  }

  /// Cancel a call
  Future<CallModel> cancelCall(String callId) async {
    try {
      print('📵 Cancelling call: $callId');

      return await updateCallStatus(
        callId: callId,
        status: CallStatus.cancelled,
      );
    } catch (e, stack) {
      print('❌ Error cancelling call: $e');
      print('Stack trace: $stack');
      rethrow;
    }
  }

  /// Reject a call
  Future<CallModel> rejectCall(String callId) async {
    try {
      print('🚫 Rejecting call: $callId');

      return await updateCallStatus(
        callId: callId,
        status: CallStatus.rejected,
      );
    } catch (e, stack) {
      print('❌ Error rejecting call: $e');
      print('Stack trace: $stack');
      rethrow;
    }
  }

  /// Mark call as missed
  Future<CallModel> missCall(String callId) async {
    try {
      print('📴 Marking call as missed: $callId');

      return await updateCallStatus(
        callId: callId,
        status: CallStatus.missed,
      );
    } catch (e, stack) {
      print('❌ Error marking call as missed: $e');
      print('Stack trace: $stack');
      rethrow;
    }
  }

  /// Accept call and mark as connecting
  Future<CallModel> acceptCall(String callId) async {
    try {
      print('✅ Accepting call: $callId');

      return await updateCallStatus(
        callId: callId,
        status: CallStatus.connecting,
      );
    } catch (e, stack) {
      print('❌ Error accepting call: $e');
      print('Stack trace: $stack');
      rethrow;
    }
  }

  /// Mark call as active (both parties connected)
  Future<CallModel> markCallActive(String callId) async {
    try {
      print('▶️ Marking call as active: $callId');

      return await updateCallStatus(
        callId: callId,
        status: CallStatus.active,
        startedAt: DateTime.now(),
      );
    } catch (e, stack) {
      print('❌ Error marking call as active: $e');
      print('Stack trace: $stack');
      rethrow;
    }
  }

  /// Delete old call records (cleanup)
  Future<void> deleteOldCalls({int daysOld = 90}) async {
    try {
      print('🗑️ Deleting calls older than $daysOld days');

      final cutoffDate = DateTime.now()
          .subtract(Duration(days: daysOld))
          .toIso8601String();

      await _supabase
          .from('calls')
          .delete()
          .lt('created_at', cutoffDate);

      print('✅ Old calls deleted');
    } catch (e, stack) {
      print('❌ Error deleting old calls: $e');
      print('Stack trace: $stack');
    }
  }
}
