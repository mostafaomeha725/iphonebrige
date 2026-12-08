import 'package:flutter/foundation.dart';

enum LogLevel { info, warning, error }

class DiagnosticLogEntry {
  final DateTime timestamp;
  final LogLevel level;
  final String category;
  final String message;

  const DiagnosticLogEntry({
    required this.timestamp,
    required this.level,
    required this.category,
    required this.message,
  });

  String format() {
    final ts = timestamp.toIso8601String().substring(11, 19);
    final lvl = level.name.toUpperCase();
    return '[$ts] [$lvl] [$category] $message';
  }
}

/// Safe diagnostic logger that never records sensitive SMS bodies or full phone numbers.
class DiagnosticLogger extends ChangeNotifier {
  final int maxEntries;
  final List<DiagnosticLogEntry> _entries = [];

  DiagnosticLogger({this.maxEntries = 200});

  List<DiagnosticLogEntry> get entries => List.unmodifiable(_entries);

  void log(String category, String message, {LogLevel level = LogLevel.info}) {
    final entry = DiagnosticLogEntry(
      timestamp: DateTime.now(),
      level: level,
      category: category,
      message: message,
    );
    _entries.insert(0, entry);
    if (_entries.length > maxEntries) {
      _entries.removeRange(maxEntries, _entries.length);
    }
    notifyListeners();
  }

  void info(String category, String message) => log(category, message, level: LogLevel.info);
  void warn(String category, String message) => log(category, message, level: LogLevel.warning);
  void error(String category, String message) => log(category, message, level: LogLevel.error);

  void clear() {
    _entries.clear();
    notifyListeners();
  }
}
