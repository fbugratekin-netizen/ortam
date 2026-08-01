abstract final class BackendParsers {
  static DateTime? dateTime(Object? value) {
    if (value is DateTime) return value;
    if (value is String && value.trim().isNotEmpty) {
      return DateTime.tryParse(value)?.toLocal();
    }
    return null;
  }

  static int epoch(Object? value) =>
      dateTime(value)?.millisecondsSinceEpoch ?? 0;

  static String string(Object? value, [String fallback = '']) {
    if (value == null) return fallback;
    final text = value.toString().trim();
    return text.isEmpty ? fallback : text;
  }

  static bool boolean(Object? value, [bool fallback = false]) {
    return value is bool ? value : fallback;
  }

  static int integer(Object? value, [int fallback = 0]) {
    return value is num ? value.toInt() : fallback;
  }

  static List<Map<String, dynamic>> rows(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }
}
