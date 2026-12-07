/// Minimal structured logger with redaction of values that must never reach
/// logs: access tokens, signatures, passwords and eTrack credentials.
class AppLogger {
  AppLogger({this.sink, this.minimumLevel = LogLevel.debug});

  final void Function(String line)? sink;
  final LogLevel minimumLevel;

  static final RegExp _sensitiveKey = RegExp(
    r'(access_token|token|password|signature|authorization|secret|key)\s*[=:]\s*([^\s&,;"'
    "'"
    r']+)',
    caseSensitive: false,
  );
  static final RegExp _longHex = RegExp(r'\b[0-9a-fA-F]{32,}\b');

  String redact(String input) {
    var output = input.replaceAllMapped(
      _sensitiveKey,
      (m) => '${m[1]}=<redacted>',
    );
    output = output.replaceAll(_longHex, '<redacted>');
    return output;
  }

  void log(
    LogLevel level,
    String message, [
    Object? error,
    StackTrace? stackTrace,
  ]) {
    if (level.index < minimumLevel.index) return;
    final buffer = StringBuffer(
      '[${level.name.toUpperCase()}] ${redact(message)}',
    );
    if (error != null) buffer.write(' error=${redact(error.toString())}');
    if (stackTrace != null) buffer.write('\n$stackTrace');
    sink?.call(buffer.toString());
  }

  void debug(String message) => log(LogLevel.debug, message);
  void info(String message) => log(LogLevel.info, message);
  void warning(String message, [Object? error]) =>
      log(LogLevel.warning, message, error);
  void error(String message, [Object? error, StackTrace? stackTrace]) =>
      log(LogLevel.error, message, error, stackTrace);
}

enum LogLevel { debug, info, warning, error }
