import 'package:intl/intl.dart';

/// Sayı / tarih / maske biçimleri (tr_TR: binlik ayırıcı nokta).
abstract final class Fmt {
  static final _int = NumberFormat.decimalPattern('tr');

  /// 12450 → "12.450"
  static String number(num v) => _int.format(v);

  /// Sağdan sola yazılan dilde (Arapça) işaretin sayının solunda kalması için önüne konan görünmez yön imi; öteki
  /// dillerde boş. Dil değişince `LocaleController` ayarlar (CLDR Arapça artı işareti de böyledir).
  static String signMark = '';

  /// 2000 → "+2.000", -8000 → "−8.000" (gerçek eksi işareti).
  static String signed(num v) => v >= 0 ? '$signMark+${number(v)}' : '$signMark−${number(v.abs())}';

  /// TCKN maskeleme (KVKK): 12345678901 → "1234*****01".
  static String maskTckn(String tckn) {
    final d = tckn.replaceAll(RegExp(r'\D'), '');
    if (d.length != 11) return '***********';
    return '${d.substring(0, 4)}*****${d.substring(9)}';
  }

  /// Telefon maskeleme: 05321234567 → "0532 *** ** 67".
  static String maskPhone(String phone) {
    final d = phone.replaceAll(RegExp(r'\D'), '');
    if (d.length < 10) return phone;
    final n = d.length == 10 ? '0$d' : d;
    return '${n.substring(0, 4)} *** ** ${n.substring(n.length - 2)}';
  }

  /// Telefonu yazarken gruplama: "0532 000 00 00".
  static String groupPhone(String digits) {
    final d = digits.replaceAll(RegExp(r'\D'), '');
    final b = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i == 4 || i == 7 || i == 9) b.write(' ');
      b.write(d[i]);
    }
    return b.toString();
  }

  /// "18 EKİ" / "18 OCT" kısaltması için ay (dilin büyük harf kuralıyla).
  static String monthShort(DateTime d, [String locale = 'tr']) =>
      upperIn(_date('MMM', locale, DateFormat.MMM).format(d), locale).replaceAll('.', '');

  static String dayMonth(DateTime d, [String locale = 'tr']) => _date('MMMMd', locale, DateFormat.MMMMd).format(d);
  static String time(DateTime d, [String locale = 'tr']) => _date('Hm', locale, DateFormat.Hm).format(d);
  static String weekdayShort(DateTime d, [String locale = 'tr']) => _date('E', locale, DateFormat.E).format(d);
  static String fullDate(DateTime d, [String locale = 'tr']) => _date('yMMMMd', locale, DateFormat.yMMMMd).format(d);
  static String monthYear(DateTime d, [String locale = 'tr']) => _date('yMMMM', locale, DateFormat.yMMMM).format(d);

  // Liste satırı başına her build'de yeniden kurulmasın; dil çalışırken
  // değişebildiği için anahtar (kalıp, locale) çiftidir.
  static final Map<String, DateFormat> _dateCache = {};
  static final Map<String, NumberFormat> _currencyCache = {};

  static DateFormat _date(String pattern, String locale, DateFormat Function([String? locale]) make) =>
      _dateCache.putIfAbsent('$pattern|$locale', () => make(locale));

  /// Serbest kalıplı tarih biçimleyicisi (ör. `'d MMM E'`), kalıp ve dil başına bir kez kurulur. Liste satırı, gün
  /// şeridi ve seans hücresi gibi her çizimde çağrılan yerlerde `DateFormat(kalıp, dil)` yerine.
  /// Kalıp Türkçe sırayla yazılır (`d MMM`); Almanca ve Çince kendi sırasına çevrilir ("23. Dez.", "12月23日").
  static DateFormat pattern(String pattern, [String? locale]) =>
      _dateCache.putIfAbsent('p:$pattern|${locale ?? ''}', () => DateFormat(_ordered(pattern, locale), locale));

  static final _dayMonth = RegExp(r'^(E+ )?d MMMM?( y+)?');

  static String _ordered(String pattern, String? locale) => pattern.replaceFirstMapped(_dayMonth, (m) {
        final day = m.group(1), year = m.group(2);
        if (locale?.startsWith('de') ?? false) return m.group(0)!.replaceFirst('d M', 'd. M');
        if (locale?.startsWith('zh') ?? false) return '${year == null ? '' : 'y年'}M月d日${day == null ? '' : ' ${day.trim()}'}';
        return m.group(0)!;
      });

  /// Aynı aydaki iki günün iki ucu, ay bir kez: "24" + "26 Ekim", "24." + "26. Oktober", "10月24日" + "26日".
  /// [month]: `MMM` ya da `MMMM`.
  static (String, String) dayRange(DateTime start, DateTime end, String month, String locale) {
    final f = pattern('d $month', locale);
    if (locale.startsWith('zh')) return (f.format(start), '${end.day}日');
    return ('${start.day}${locale.startsWith('de') ? '.' : ''}', f.format(end));
  }

  /// 5 dk sayaç: 274 sn → "04:34".
  static String mmss(Duration d) {
    final s = d.inSeconds.clamp(0, 359999);
    return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  }

  /// Uzun sayaç: 1s 2dk 5sn → "01:02:05"; bir saatten azsa mm:ss.
  static String hhmmss(Duration d) {
    final s = d.inSeconds.clamp(0, 359999);
    if (s < 3600) return mmss(d);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(s ~/ 3600)}:${two(s % 3600 ~/ 60)}:${two(s % 60)}';
  }

  /// Para: 120.5 → "120,50 ₺".
  static String currency(num v) {
    final digits = v % 1 == 0 ? 0 : 2; // yalnız 0/2 hane: iki biçim önbellekte
    return _currencyCache
        .putIfAbsent('tr|₺|$digits', () => NumberFormat.currency(locale: 'tr', symbol: '₺', decimalDigits: digits))
        .format(v);
  }
}

/// Türkçe büyük harf dönüşümü: i → İ, ı → I (String.toUpperCase bunu yapmaz). Yalnız dili her zaman Türkçe olan
/// metin için: kişi adı, Türkçe kelime oyunu harfi, kupon kodu. Ekrandaki çeviri ve sunucu metni dile göre büyür:
/// widget'ta `context.upper(metin)`, context yoksa [upperIn].
String trUpper(String s) => s.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();

/// Dilin kuralıyla büyük harf: Türkçede (`tr`, `tr_TR`) [trUpper], öteki dillerde düz `toUpperCase`
/// (İngilizcede "solution" → "SOLUTION", "SOLUTİON" değil).
String upperIn(String s, String locale) =>
    locale.toLowerCase().split(RegExp('[_-]')).first == 'tr' ? trUpper(s) : s.toUpperCase();

/// Türkçe küçük harf dönüşümü: İ → i, I → ı.
String trLower(String s) => s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();
