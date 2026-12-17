import 'package:intl/intl.dart';

/// Hızlı Parmak süre biçimi: saniye + salise, yerel ondalık ayracıyla ("18,42" / "18.42"). Birim ("sn") metinde
/// (`gameTapSeconds`) eklenir. Salise yuvarlanmaz, kesilir: ekrandaki sayaç gerçek süreyi hiç geçmez.
abstract final class SpeedTapFormat {
  static final Map<String, NumberFormat> _formats = {};

  /// 18421 ms → "18,42" (tr), "18.42" (en).
  static String millis(int ms, String locale) {
    final f = _formats.putIfAbsent(locale, () => NumberFormat('0.00', locale));
    final centis = (ms < 0 ? 0 : ms) ~/ 10;
    return f.format(centis / 100);
  }

  static String duration(Duration d, String locale) => millis(d.inMilliseconds, locale);
}
