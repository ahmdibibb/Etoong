import 'dart:developer' as developer;

/// Centralized application logger.
/// Uses dart:developer log() which is stripped in release builds,
/// keeping the APK lean and logs visible only during development.
class AppLogger {
  static void info(String message, {String tag = 'KOPRAS'}) {
    developer.log('[INFO] $message', name: tag);
  }

  static void warning(String message, {String tag = 'KOPRAS'}) {
    developer.log('[WARN] $message', name: tag);
  }

  static void error(
    String message, {
    String tag = 'KOPRAS',
    Object? error,
    StackTrace? stackTrace,
  }) {
    developer.log(
      '[ERROR] $message',
      name: tag,
      error: error,
      stackTrace: stackTrace,
    );
  }

  static void debug(String message, {String tag = 'KOPRAS'}) {
    developer.log('[DEBUG] $message', name: tag);
  }
}
