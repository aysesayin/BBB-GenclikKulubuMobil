import 'package:intl/intl.dart';

import '../../../core/utils/formatters.dart';
import '../../../data/models/profile/exam_result.dart';

/// Sınav sonucu biçimleri (site `utils/sinavSonucu.ts` ile aynı kurallar).
abstract final class ExamResultFormat {
  // Sunucu puanı dört ondalığa kadar tutar: yuvarlanmaz.
  static final _number = NumberFormat.decimalPattern('tr')..maximumFractionDigits = 10;

  static String number(num v) => _number.format(v);

  /// "12 Ocak 2027 · Merinos Gençlik Merkezi"; tarihi ya da tesisi olmayan parça yazılmaz.
  static String subtitle(ExamResult r, String locale) =>
      [if (r.date case final d?) Fmt.fullDate(d, locale), if (r.placeName.isNotEmpty) r.placeName].join(' · ');

  /// Sayı ve tarih dile göre; beklenmeyen biçimdeki değer olduğu gibi yazılır.
  static String field(ExamResultField f, String locale) {
    switch (f.type) {
      case ExamFieldType.number:
        final n = num.tryParse(f.value);
        return n == null ? f.value : number(n);
      case ExamFieldType.date:
        final d = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(f.value) ? DateTime.tryParse(f.value) : null;
        return d == null ? f.value : Fmt.fullDate(d, locale);
      case ExamFieldType.text || ExamFieldType.choice:
        return f.value;
    }
  }
}
