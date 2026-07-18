import 'package:equatable/equatable.dart';

/// Type of call
enum CallType {
  voice('voice'),
  video('video');

  final String value;
  const CallType(this.value);

  static CallType fromString(String value) {
    return CallType.values.firstWhere(
      (type) => type.value == value,
      orElse: () => CallType.voice,
    );
  }
}

/// Status of call
enum CallStatus {
  ringing('ringing'),
  connecting('connecting'),
  active('active'),
  ended('ended'),
  missed('missed'),
  rejected('rejected'),
  cancelled('cancelled');

  final String value;
  const CallStatus(this.value);

  static CallStatus fromString(String value) {
    return CallStatus.values.firstWhere(
      (status) => status.value == value,
      orElse: () => CallStatus.ended,
    );
  }

  /// Returns true if the call is in an ongoing state
  bool get isOngoing =>
      this == CallStatus.ringing ||
      this == CallStatus.connecting ||
      this == CallStatus.active;

  /// Returns true if the call has ended (any final state)
  bool get isEnded =>
      this == CallStatus.ended ||
      this == CallStatus.missed ||
      this == CallStatus.rejected ||
      this == CallStatus.cancelled;
}

/// Model representing a voice or video call
class CallModel extends Equatable {
  final String id;
  final String chatId;
  final String callerId;
  final String calleeId;
  final CallType callType;
  final CallStatus status;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final int durationSeconds;
  final DateTime createdAt;
  final DateTime updatedAt;
  // WebRTC signaling data
  final String? offerSdp;
  final String? offerType;
  final String? answerSdp;
  final String? answerType;

  const CallModel({
    required this.id,
    required this.chatId,
    required this.callerId,
    required this.calleeId,
    required this.callType,
    required this.status,
    this.startedAt,
    this.endedAt,
    this.durationSeconds = 0,
    required this.createdAt,
    required this.updatedAt,
    this.offerSdp,
    this.offerType,
    this.answerSdp,
    this.answerType,
  });

  /// Factory to create from JSON (Supabase response)
  factory CallModel.fromJson(Map<String, dynamic> json) {
    return CallModel(
      id: json['id'] as String,
      chatId: json['chat_id'] as String,
      callerId: json['caller_id'] as String,
      calleeId: json['callee_id'] as String,
      callType: CallType.fromString(json['call_type'] as String),
      status: CallStatus.fromString(json['status'] as String),
      startedAt: json['started_at'] != null
          ? DateTime.parse(json['started_at'] as String)
          : null,
      endedAt: json['ended_at'] != null
          ? DateTime.parse(json['ended_at'] as String)
          : null,
      durationSeconds: json['duration_seconds'] as int? ?? 0,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      offerSdp: json['offer_sdp'] as String?,
      offerType: json['offer_type'] as String?,
      answerSdp: json['answer_sdp'] as String?,
      answerType: json['answer_type'] as String?,
    );
  }

  /// Convert to JSON for Supabase operations
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'chat_id': chatId,
      'caller_id': callerId,
      'callee_id': calleeId,
      'call_type': callType.value,
      'status': status.value,
      'started_at': startedAt?.toIso8601String(),
      'ended_at': endedAt?.toIso8601String(),
      'duration_seconds': durationSeconds,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  /// Copy with method for creating modified copies
  CallModel copyWith({
    String? id,
    String? chatId,
    String? callerId,
    String? calleeId,
    CallType? callType,
    CallStatus? status,
    DateTime? startedAt,
    DateTime? endedAt,
    int? durationSeconds,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return CallModel(
      id: id ?? this.id,
      chatId: chatId ?? this.chatId,
      callerId: callerId ?? this.callerId,
      calleeId: calleeId ?? this.calleeId,
      callType: callType ?? this.callType,
      status: status ?? this.status,
      startedAt: startedAt ?? this.startedAt,
      endedAt: endedAt ?? this.endedAt,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Get formatted duration string (e.g., "2:34", "1:05:23")
  String get formattedDuration {
    final hours = durationSeconds ~/ 3600;
    final minutes = (durationSeconds % 3600) ~/ 60;
    final seconds = durationSeconds % 60;

    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    } else {
      return '$minutes:${seconds.toString().padLeft(2, '0')}';
    }
  }

  /// Get display text for call in chat timeline (like WhatsApp)
  /// Examples: "Voice call 2:34", "Missed video call", "Cancelled call"
  String getDisplayText(String currentUserId) {
    final isOutgoing = callerId == currentUserId;
    final callTypeText = callType == CallType.voice ? 'Voice call' : 'Video call';

    switch (status) {
      case CallStatus.ended:
        return '$callTypeText $formattedDuration';
      case CallStatus.missed:
        return isOutgoing ? 'Cancelled call' : 'Missed $callTypeText';
      case CallStatus.rejected:
        return isOutgoing ? 'Call declined' : 'Declined call';
      case CallStatus.cancelled:
        return 'Cancelled call';
      case CallStatus.ringing:
      case CallStatus.connecting:
      case CallStatus.active:
        return callTypeText;
    }
  }

  /// Get icon for call status
  String getIconName() {
    switch (status) {
      case CallStatus.ended:
        return callType == CallType.voice ? 'phone' : 'videocam';
      case CallStatus.missed:
      case CallStatus.rejected:
        return callType == CallType.voice ? 'phone_missed' : 'videocam_off';
      case CallStatus.cancelled:
        return 'call_end';
      case CallStatus.ringing:
      case CallStatus.connecting:
      case CallStatus.active:
        return callType == CallType.voice ? 'phone_in_talk' : 'videocam';
    }
  }

  @override
  List<Object?> get props => [
        id,
        chatId,
        callerId,
        calleeId,
        callType,
        status,
        startedAt,
        endedAt,
        durationSeconds,
        createdAt,
        updatedAt,
        offerSdp,
        offerType,
        answerSdp,
        answerType,
      ];
}
