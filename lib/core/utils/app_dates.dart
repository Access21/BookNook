import 'package:intl/intl.dart';

/// Date helpers. Calendar dates (started, finished, added) are stored as
/// `yyyy-MM-dd` strings; timestamps (created, updated) as UTC ISO-8601.
abstract final class AppDates {
  static DateTime dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static String toDbDate(DateTime value) {
    final y = value.year.toString().padLeft(4, '0');
    final m = value.month.toString().padLeft(2, '0');
    final d = value.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime? fromDbDate(Object? raw) {
    if (raw is! String || raw.isEmpty) {
      return null;
    }
    final parts = raw.split('-');
    if (parts.length == 3) {
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final d = int.tryParse(
        parts[2].length > 2 ? parts[2].substring(0, 2) : parts[2],
      );
      if (y != null && m != null && d != null) {
        return DateTime(y, m, d);
      }
    }
    final parsed = DateTime.tryParse(raw);
    return parsed == null ? null : dateOnly(parsed.toLocal());
  }

  static String toDbTimestamp(DateTime value) =>
      value.toUtc().toIso8601String();

  static DateTime fromDbTimestamp(Object? raw, DateTime fallback) {
    if (raw is! String) {
      return fallback;
    }
    return DateTime.tryParse(raw)?.toLocal() ?? fallback;
  }

  /// Whole calendar days from [from] to [to]. Uses UTC midnights so daylight
  /// saving changes never shave a day off.
  static int daysBetween(DateTime from, DateTime to) {
    final a = DateTime.utc(from.year, from.month, from.day);
    final b = DateTime.utc(to.year, to.month, to.day);
    return b.difference(a).inDays;
  }

  static bool isAfterDay(DateTime a, DateTime b) => daysBetween(b, a) > 0;

  static String formatDate(DateTime value) => DateFormat.yMMMd().format(value);

  static String formatMonthShort(int month) =>
      DateFormat.MMM().format(DateTime(2000, month));

  static String formatMonthYear(DateTime value) =>
      DateFormat.yMMM().format(value);

  static String describeDays(int days) {
    if (days <= 0) {
      return 'Same day';
    }
    if (days == 1) {
      return '1 day';
    }
    return '$days days';
  }

  static String describeMinutes(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h == 0) {
      return '${m}m';
    }
    if (m == 0) {
      return '${h}h';
    }
    return '${h}h ${m}m';
  }
}
