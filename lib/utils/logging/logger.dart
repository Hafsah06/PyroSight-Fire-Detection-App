import 'package:logger/logger.dart';

class TLoggerHelper {
  static final logger = Logger(
    printer: PrettyPrinter(),

    //will customixe the log levels based on the needs
    level: Level.debug,
  );

  static void debug(String message) {
    logger.d(message);
  }

  static void info(String message) {
    logger.i(message);
  }

  static void warning(String message) {
    logger.w(message);
  }

  static void error(String message, [dynamic error]) {
    logger.e(message, error: error, stackTrace: StackTrace.current);
  }
}
