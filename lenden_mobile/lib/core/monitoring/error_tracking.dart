import 'dart:async';
import 'package:flutter/foundation.dart';

/// Error tracking and monitoring service
/// Production-ready error handling with detailed context
class ErrorTracking {
  static bool _initialized = false;
  static final List<ErrorReport> _errorHistory = [];
  static const int maxHistorySize = 100;

  /// Initialize error tracking
  /// Call this in main() before runApp()
  static Future<void> initialize({
    bool enableInDebug = false,
  }) async {
    if (_initialized) return;

    // Only track errors in release mode (unless enableInDebug is true)
    if (kDebugMode && !enableInDebug) {
      print('⚠️ Error tracking disabled in debug mode');
      return;
    }

    try {
      // TODO: Add Sentry initialization here
      // await SentryFlutter.init(
      //   (options) {
      //     options.dsn = 'YOUR_SENTRY_DSN';
      //     options.tracesSampleRate = 0.1;
      //     options.environment = kDebugMode ? 'debug' : 'production';
      //   },
      // );

      _initialized = true;
      print('✅ Error tracking initialized');
    } catch (e) {
      print('❌ Failed to initialize error tracking: $e');
    }
  }

  /// Track an error with context
  static Future<void> trackError(
    dynamic error,
    StackTrace? stackTrace, {
    String? context,
    Map<String, dynamic>? extra,
    ErrorSeverity severity = ErrorSeverity.error,
  }) async {
    try {
      final report = ErrorReport(
        error: error,
        stackTrace: stackTrace,
        context: context,
        extra: extra,
        severity: severity,
        timestamp: DateTime.now(),
      );

      // Add to history
      _errorHistory.add(report);
      if (_errorHistory.length > maxHistorySize) {
        _errorHistory.removeAt(0);
      }

      // Log to console
      _logError(report);

      // Send to error tracking service (Sentry, etc.)
      if (_initialized && !kDebugMode) {
        // TODO: Send to Sentry
        // await Sentry.captureException(
        //   error,
        //   stackTrace: stackTrace,
        //   hint: Hint.withMap({
        //     'context': context,
        //     'extra': extra,
        //   }),
        // );
      }
    } catch (e) {
      print('❌ Error tracking failed: $e');
    }
  }

  /// Track a message/event
  static Future<void> trackEvent(
    String event, {
    String? message,
    Map<String, dynamic>? properties,
  }) async {
    try {
      print('📊 Event: $event ${message != null ? '- $message' : ''}');
      
      if (_initialized && !kDebugMode) {
        // TODO: Send to analytics
        // await Sentry.captureMessage(
        //   message ?? event,
        //   level: SentryLevel.info,
        // );
      }
    } catch (e) {
      print('❌ Event tracking failed: $e');
    }
  }

  /// Track performance
  static Future<T> trackPerformance<T>(
    String operation,
    Future<T> Function() action, {
    Map<String, dynamic>? extra,
  }) async {
    final start = DateTime.now();
    
    try {
      final result = await action();
      final duration = DateTime.now().difference(start);
      
      print('⏱️ $operation: ${duration.inMilliseconds}ms');
      
      // Track slow operations
      if (duration.inMilliseconds > 1000) {
        await trackEvent(
          'slow_operation',
          message: '$operation took ${duration.inMilliseconds}ms',
          properties: {
            'operation': operation,
            'duration_ms': duration.inMilliseconds,
            ...?extra,
          },
        );
      }
      
      return result;
    } catch (e, stackTrace) {
      final duration = DateTime.now().difference(start);
      
      await trackError(
        e,
        stackTrace,
        context: 'Performance: $operation',
        extra: {
          'operation': operation,
          'duration_ms': duration.inMilliseconds,
          ...?extra,
        },
      );
      
      rethrow;
    }
  }

  /// Get error history (for debugging)
  static List<ErrorReport> getErrorHistory() {
    return List.unmodifiable(_errorHistory);
  }

  /// Clear error history
  static void clearErrorHistory() {
    _errorHistory.clear();
  }

  /// Log error to console with formatting
  static void _logError(ErrorReport report) {
    final severityEmoji = {
      ErrorSeverity.debug: '🐛',
      ErrorSeverity.info: 'ℹ️',
      ErrorSeverity.warning: '⚠️',
      ErrorSeverity.error: '❌',
      ErrorSeverity.critical: '🔥',
    };

    final emoji = severityEmoji[report.severity] ?? '❓';
    
    print('\n' + '=' * 60);
    print('$emoji ${report.severity.name.toUpperCase()} ERROR REPORT');
    print('=' * 60);
    print('Time: ${report.timestamp}');
    if (report.context != null) {
      print('Context: ${report.context}');
    }
    print('Error: ${report.error}');
    if (report.extra != null && report.extra!.isNotEmpty) {
      print('Extra:');
      report.extra!.forEach((key, value) {
        print('  $key: $value');
      });
    }
    if (report.stackTrace != null) {
      print('\nStack trace:');
      print(report.stackTrace);
    }
    print('=' * 60 + '\n');
  }
}

/// Error report data class
class ErrorReport {
  final dynamic error;
  final StackTrace? stackTrace;
  final String? context;
  final Map<String, dynamic>? extra;
  final ErrorSeverity severity;
  final DateTime timestamp;

  ErrorReport({
    required this.error,
    this.stackTrace,
    this.context,
    this.extra,
    required this.severity,
    required this.timestamp,
  });

  @override
  String toString() {
    return 'ErrorReport(error: $error, context: $context, severity: $severity, timestamp: $timestamp)';
  }
}

/// Error severity levels
enum ErrorSeverity {
  debug,
  info,
  warning,
  error,
  critical,
}

/// Extension for easy error tracking in try-catch blocks
extension ErrorTrackingExtension on Object {
  Future<void> track({
    String? context,
    Map<String, dynamic>? extra,
    ErrorSeverity severity = ErrorSeverity.error,
  }) async {
    await ErrorTracking.trackError(
      this,
      StackTrace.current,
      context: context,
      extra: extra,
      severity: severity,
    );
  }
}
