import 'package:flutter/foundation.dart';

/// App Store UGC (User-Generated Content) filtering compliance.
class ContentFilterService {
  ContentFilterService._();

  /// Basic list of keywords that might be considered objectionable.
  /// In a production app, this would ideally be done server-side or via a more robust library.
  static final List<String> _sensitiveKeywords = [
    'hakaret',
    'küfür',
    'şerefsiz',
    'aptal',
    'salak',
    'nefret',
    'şiddet',
    'taciz',
    'porn',
    'sex',
    'kumar',
    // Pro-actively adding more common offensive terms found in UGC moderate lists
    'terör',
    'ırkçı',
    'uyuşturucu',
  ];

  /// Checks if the content contains any objectionable words.
  static bool isObjectionable(String content) {
    if (content.isEmpty) return false;
    final lower = content.toLowerCase();
    for (final word in _sensitiveKeywords) {
      if (lower.contains(word)) return true;
    }
    return false;
  }

  /// Replaces objectionable words with asterisks or a warning.
  static String scrubContent(String content) {
    String scrubbed = content;
    final lower = content.toLowerCase();
    
    for (final word in _sensitiveKeywords) {
      if (lower.contains(word)) {
        final pattern = RegExp(RegExp.escape(word), caseSensitive: false);
        scrubbed = scrubbed.replaceAll(pattern, '***');
      }
    }
    return scrubbed;
  }
}
