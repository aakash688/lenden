/// Message input validation and sanitization
/// Prevents injection attacks, enforces limits, sanitizes content
class MessageValidator {
  // Constants for validation
  static const int maxMessageLength = 10000;
  static const int minMessageLength = 1;
  static const int maxMessagesPerMinute = 100;
  static const int maxBulkDeleteCount = 100;

  /// Validate and sanitize message content
  /// Throws Exception if invalid
  static String validateMessageContent(String content) {
    // Check empty
    if (content.trim().isEmpty) {
      throw Exception('Message cannot be empty');
    }

    // Check length
    if (content.length > maxMessageLength) {
      throw Exception(
        'Message too long (max $maxMessageLength characters)',
      );
    }

    if (content.length < minMessageLength) {
      throw Exception('Message too short');
    }

    // Sanitize: trim whitespace
    String sanitized = content.trim();

    // Remove null bytes (security)
    sanitized = sanitized.replaceAll('\u0000', '');

    // Remove excessive whitespace
    sanitized = sanitized.replaceAll(RegExp(r'\s+'), ' ');

    // Check if still has content after sanitization
    if (sanitized.isEmpty) {
      throw Exception('Message contains only whitespace');
    }

    return sanitized;
  }

  /// Validate chat ID
  static void validateChatId(String chatId) {
    if (chatId.isEmpty) {
      throw Exception('Chat ID cannot be empty');
    }

    // UUID format check (basic)
    if (!RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    ).hasMatch(chatId)) {
      throw Exception('Invalid chat ID format');
    }
  }

  /// Validate user ID
  static void validateUserId(String userId) {
    if (userId.isEmpty) {
      throw Exception('User ID cannot be empty');
    }

    // UUID format check (basic)
    if (!RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    ).hasMatch(userId)) {
      throw Exception('Invalid user ID format');
    }
  }

  /// Validate pagination limit
  static int validateLimit(int limit) {
    if (limit < 1) {
      return 50; // Default
    }
    if (limit > 100) {
      return 100; // Max
    }
    return limit;
  }

  /// Validate bulk delete count
  static void validateBulkDeleteCount(int count) {
    if (count < 1) {
      throw Exception('Must delete at least 1 message');
    }
    if (count > maxBulkDeleteCount) {
      throw Exception(
        'Cannot delete more than $maxBulkDeleteCount messages at once',
      );
    }
  }

  /// Validate message IDs for bulk operations
  static void validateMessageIds(List<String> messageIds) {
    if (messageIds.isEmpty) {
      throw Exception('No message IDs provided');
    }

    validateBulkDeleteCount(messageIds.length);

    for (final id in messageIds) {
      if (id.isEmpty) {
        throw Exception('Invalid message ID in list');
      }
    }
  }

  /// Check if content contains potentially harmful patterns
  /// (XSS, SQL injection attempts, etc.)
  static bool containsSuspiciousPatterns(String content) {
    // Check for common injection patterns
    final suspiciousPatterns = [
      RegExp(r'<script', caseSensitive: false),
      RegExp(r'javascript:', caseSensitive: false),
      RegExp(r'onerror=', caseSensitive: false),
      RegExp(r'onclick=', caseSensitive: false),
      RegExp(r'<iframe', caseSensitive: false),
      RegExp(r'eval\(', caseSensitive: false),
      RegExp(r'DROP\s+TABLE', caseSensitive: false),
      RegExp(r'DELETE\s+FROM', caseSensitive: false),
      RegExp(r'INSERT\s+INTO', caseSensitive: false),
      RegExp(r'UPDATE\s+.*\s+SET', caseSensitive: false),
    ];

    for (final pattern in suspiciousPatterns) {
      if (pattern.hasMatch(content)) {
        return true;
      }
    }

    return false;
  }

  /// Validate and sanitize with security check
  static String validateAndSanitize(String content) {
    // First sanitize
    final sanitized = validateMessageContent(content);

    // Check for suspicious patterns
    if (containsSuspiciousPatterns(sanitized)) {
      // Log this as potential attack
      print('⚠️ SECURITY: Suspicious content detected and blocked');
      throw Exception('Message contains invalid content');
    }

    return sanitized;
  }

  /// Rate limiting check (simple in-memory)
  static final Map<String, List<DateTime>> _userMessageTimestamps = {};

  /// Check if user is within rate limit
  static bool checkRateLimit(String userId) {
    final now = DateTime.now();
    final oneMinuteAgo = now.subtract(const Duration(minutes: 1));

    // Initialize if needed
    _userMessageTimestamps[userId] ??= [];

    // Remove old timestamps
    _userMessageTimestamps[userId]!
        .removeWhere((timestamp) => timestamp.isBefore(oneMinuteAgo));

    // Check count
    final count = _userMessageTimestamps[userId]!.length;
    if (count >= maxMessagesPerMinute) {
      return false; // Rate limit exceeded
    }

    // Add current timestamp
    _userMessageTimestamps[userId]!.add(now);

    return true; // Within limit
  }

  /// Clean up old rate limit data (call periodically)
  static void cleanupRateLimitData() {
    final tenMinutesAgo = DateTime.now().subtract(const Duration(minutes: 10));

    _userMessageTimestamps.removeWhere((userId, timestamps) {
      return timestamps.isEmpty ||
          timestamps.every((t) => t.isBefore(tenMinutesAgo));
    });
  }
}
