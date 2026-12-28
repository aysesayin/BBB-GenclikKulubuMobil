import 'package:flutter/widgets.dart';

import '../../../core/utils/formatters.dart';

/// Etkinlik tarih biçimleri (yerel ayara göre; Türkçede "18 Eki Paz · 08:30"). Biçimleyiciler [Fmt.pattern]'dan:
/// kart ve gün şeridi her çizimde çağırır, DateFormat her seferinde baştan kurulmaz.
abstract final class EventFormat {
  static String _loc(BuildContext context) => Localizations.localeOf(context).languageCode;

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// Kart rozeti: tek gün → "18 Eki Paz · 08:30", çok gün → "24–26 Eki".
  static String cardWhen(BuildContext context, DateTime start, DateTime? end) {
    final l = _loc(context);
    if (end == null || _sameDay(start, end)) {
      return '${Fmt.pattern('d MMM E', l).format(start)} · ${Fmt.pattern('Hm', l).format(start)}';
    }
    return _range(start, end, 'MMM', l);
  }

  /// Detay satırı: "18 Ekim Pazar · 08:30–14:00" ya da "24–26 Ekim".
  static String detailWhen(BuildContext context, DateTime start, DateTime? end) {
    final l = _loc(context);
    if (end == null) return '${Fmt.pattern('d MMMM EEEE', l).format(start)} · ${Fmt.pattern('Hm', l).format(start)}';
    if (_sameDay(start, end)) {
      return '${Fmt.pattern('d MMMM EEEE', l).format(start)} · ${Fmt.pattern('Hm', l).format(start)}–${Fmt.pattern('Hm', l).format(end)}';
    }
    return _range(start, end, 'MMMM', l);
  }

  /// Başlığın başındaki tesis adı atılır ("Tesis – Basketbol Spor Okulu – 5. Dönem" → "Basketbol Spor Okulu – 5. Dönem"):
  /// tesis yer satırında zaten yazıyor. Ayraç yoksa başlık olduğu gibi kalır.
  static String shortTitle(String title, String place) {
    final t = title.trim(), pl = place.trim();
    if (pl.isEmpty || !t.startsWith(pl)) return t;
    final m = RegExp(r'^\s*[–—\-·:|]\s*').firstMatch(t.substring(pl.length));
    if (m == null) return t;
    final rest = t.substring(pl.length + m.end).trim();
    return rest.length < 3 ? t : rest;
  }

  static String _range(DateTime start, DateTime end, String month, String l) {
    if (start.month == end.month && start.year == end.year) {
      final (from, to) = Fmt.dayRange(start, end, month, l);
      return '$from–$to';
    }
    return '${Fmt.pattern('d $month', l).format(start)} – ${Fmt.pattern('d $month', l).format(end)}';
  }

  static String dayMonth(BuildContext context, DateTime d) => Fmt.pattern('d MMMM', _loc(context)).format(d);
  static String monthYear(BuildContext context, DateTime d) => Fmt.pattern('yMMMM', _loc(context)).format(d);
  static String weekdayShort(BuildContext context, DateTime d) => Fmt.pattern('E', _loc(context)).format(d);
  static String fullDay(BuildContext context, DateTime d) => Fmt.pattern('d MMMM EEEE', _loc(context)).format(d);
}
