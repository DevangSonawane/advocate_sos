import 'package:intl/intl.dart';

/// Formatting rules from the M5–M8 API guide (§0, "Dates and times", "Money").
///
/// * A **date** (`2027-01-20`) is an India calendar day: shown as is, never
///   converted through UTC. Kept as a `String` in the models.
/// * A **time** is UTC on the wire; shown in IST (UTC+5:30) whatever the
///   phone's own time zone is.
/// * Money is whole **paise** (`int`), shown with Indian grouping.
abstract final class Fmt {
  static const ist = Duration(hours: 5, minutes: 30);

  /// Wall-clock IST for a UTC instant. The result's fields (hour, day…) are
  /// IST; don't call `.toLocal()` on it.
  static DateTime toIst(DateTime t) {
    final u = t.toUtc().add(ist);
    return DateTime(u.year, u.month, u.day, u.hour, u.minute, u.second);
  }

  /// Today in India, as a date-only `DateTime`.
  static DateTime todayIst() {
    final n = toIst(DateTime.now());
    return DateTime(n.year, n.month, n.day);
  }

  /// `YYYY-MM-DD` → date-only `DateTime` (no time zone).
  static DateTime day(String ymd) {
    final p = ymd.split('-');
    return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2].substring(0, 2)));
  }

  /// date-only `DateTime` → `YYYY-MM-DD`.
  static String ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// An IST wall-clock date and time sent with its offset:
  /// `2027-01-20T10:30:00+05:30`.
  static String istIso(DateTime wall) => '${ymd(wall)}T${wall.hour.toString().padLeft(2, '0')}:${wall.minute.toString().padLeft(2, '0')}:00+05:30';

  /// The instant of an IST wall-clock time picked in the app (UTC).
  static DateTime fromIst(DateTime wall) => DateTime.parse(istIso(wall));

  /// "Tomorrow, 3:30 PM" / "20 Jan, 3:30 PM" in IST for a UTC instant.
  static String when(DateTime utc) => '${relative(ymd(toIst(utc)))}, ${time(utc)}';

  /// "just now", "5 min ago", "3 h ago", then the day.
  static String ago(DateTime utc) {
    final d = DateTime.now().difference(utc);
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    if (d.inHours < 24) return '${d.inHours} h ago';
    return relative(ymd(toIst(utc)));
  }

  /// "21 Dec, 6:40 pm" in IST: always the date, for news that can be old.
  static String stamp(DateTime utc) {
    final t = toIst(utc);
    return '${DateFormat(t.year == todayIst().year ? 'd MMM' : 'd MMM y').format(t)}, ${DateFormat('h:mm a').format(t).toLowerCase()}';
  }

  /// "2 days left", "5 h left", "20 min left"; null when it has passed.
  static String? left(DateTime? utc) {
    if (utc == null) return null;
    final d = utc.difference(DateTime.now());
    if (d.isNegative) return null;
    if (d.inHours >= 48) return '${d.inDays} days left';
    if (d.inHours >= 1) return '${d.inHours} h left';
    return '${d.inMinutes < 1 ? 1 : d.inMinutes} min left';
  }

  /// "20 Jan 2027".
  static String date(String ymd) => DateFormat('d MMM y').format(day(ymd));

  /// "Wed, 20 Jan 2027".
  static String dateLong(String ymd) => DateFormat('EEE, d MMM y').format(day(ymd));

  /// "10 May – 6 Jun" (or one day when [end] is null).
  static String range(String start, String? end) {
    if (end == null || end == start) return DateFormat('d MMM').format(day(start));
    return '${DateFormat('d MMM').format(day(start))} – ${DateFormat('d MMM').format(day(end))}';
  }

  /// "10:30 AM" in IST.
  static String time(DateTime utc) => DateFormat('h:mm a').format(toIst(utc));

  /// "Today", "Tomorrow", "Yesterday", weekday within a week, else "20 Jan".
  static String relative(String ymd) {
    final d = day(ymd);
    final diff = d.difference(todayIst()).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Tomorrow';
    if (diff == -1) return 'Yesterday';
    if (diff > 1 && diff < 7) return DateFormat('EEEE').format(d);
    return DateFormat(d.year == todayIst().year ? 'd MMM' : 'd MMM y').format(d);
  }

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);

  /// `300050` → "₹3,000.50". Only for display; amounts stay `int` paise.
  static String rupees(int paise) => _inr.format(paise / 100);

  /// `19900` → "₹199", `15920` → "₹159.20": prices, without empty decimals.
  static String price(int paise) => paise % 100 == 0 ? _inrWhole.format(paise ~/ 100) : rupees(paise);
  static final _inrWhole = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

  /// "1 Jan" in IST for a UTC instant.
  static String dayMonth(DateTime utc) => DateFormat('d MMM').format(toIst(utc));

  /// "₹25,000" → `2500000`, or null when it isn't a positive amount with at
  /// most two decimals.
  static int? parsePaise(String s) {
    final t = s.replaceAll(RegExp(r'[₹,\s]'), '');
    final m = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(t);
    if (m == null) return null;
    final v = int.parse(m.group(1)!) * 100 + int.parse((m.group(2) ?? '0').padRight(2, '0'));
    return v > 0 ? v : null;
  }

  /// 42 → `0:42`, for recordings and videos.
  static String clock(int sec) => '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';

  /// "45 B", "1.2 MB", "5 GB".
  static String bytes(int b) {
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var v = b.toDouble();
    var i = 0;
    while (v >= 1024 && i < units.length - 1) {
      v /= 1024;
      i++;
    }
    final s = i == 0 || v >= 10 || v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);
    return '$s ${units[i]}';
  }
}
