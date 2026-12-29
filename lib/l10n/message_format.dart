import 'dart:convert';

import 'package:intl/intl.dart' show Intl;

/// Üretilen tablodaki dil metinleri: UTF-8 baytları karakter karakter (Latin-1) yazılır, U+0000 ile ayrılır. Düz yazılsaydı
/// tek Türkçe, Kiril ya da Arapça harf bütün tabloyu harf başına iki bayta çıkarırdı.
List<String> unpackTexts(String packed) => utf8.decode(latin1.encode(packed)).split('\u0000');

/// Çeviri metnini değerleriyle doldurur: `{ad}`, `{n, plural, =0{…} one{…} other{…}}`, `{tur, select, a{…} other{…}}`
/// (iç içe olabilir). Üretilen `AppLocalizations` kullanır (tool/codegen.dart): metinler pakette dil başına tek tablodur,
/// her metin için ayrı işlev derlenmez. Çoğul ve seçim kuralı intl'inkidir; metnin geçerliliğini üretimde gen-l10n denetler.
String formatMessage(String message, List<String> names, List<Object> args, String locale) =>
    message.contains('{') ? _MessageFormatter(message, names, args, locale).range(0, message.length) : message;

typedef _Range = ({int start, int end});

class _MessageFormatter {
  _MessageFormatter(this.message, this.names, this.args, this.locale);

  final String message;
  final List<String> names;
  final List<Object> args;
  final String locale;

  String range(int start, int end) {
    final out = StringBuffer();
    var i = start;
    while (i < end) {
      final open = message.indexOf('{', i);
      if (open < 0 || open >= end) {
        out.write(message.substring(i, end));
        break;
      }
      out.write(message.substring(i, open));
      final close = _closing(open);
      out.write(_expression(open + 1, close));
      i = close + 1;
    }
    return out.toString();
  }

  /// [start]–[end]: süslü ayraçların içi, ör. `ad` ya da `n, plural, =0{…} other{…}`.
  String _expression(int start, int end) {
    final comma = message.indexOf(',', start);
    if (comma < 0 || comma >= end) return '${_arg(start, end)}';
    final kindEnd = message.indexOf(',', comma + 1);
    final kind = message.substring(comma + 1, kindEnd).trim();
    final arg = _arg(start, comma);
    final cases = _cases(kindEnd + 1, end);
    final _Range chosen;
    if (kind == 'plural') {
      chosen = Intl.pluralLogic(
        arg as num,
        locale: locale,
        zero: cases['=0'] ?? cases['zero'],
        one: cases['=1'] ?? cases['one'],
        two: cases['=2'] ?? cases['two'],
        few: cases['few'],
        many: cases['many'],
        other: cases['other']!,
      );
    } else {
      chosen = Intl.selectLogic(arg, cases);
    }
    return range(chosen.start, chosen.end);
  }

  Object _arg(int start, int end) => args[names.indexOf(message.substring(start, end).trim())];

  /// `=0{…} other{…}` → durum adı ve gövdesinin yeri.
  Map<String, _Range> _cases(int start, int end) {
    final out = <String, _Range>{};
    var i = start;
    while (true) {
      final open = message.indexOf('{', i);
      if (open < 0 || open >= end) return out;
      final close = _closing(open);
      out[message.substring(i, open).trim()] = (start: open + 1, end: close);
      i = close + 1;
    }
  }

  /// [open] konumundaki `{` ayracının kapanışı.
  int _closing(int open) {
    var depth = 0;
    for (var i = open; i < message.length; i++) {
      final c = message.codeUnitAt(i);
      if (c == 0x7B) depth++;
      if (c == 0x7D && --depth == 0) return i;
    }
    throw FormatException('Kapanmayan ayraç', message, open);
  }
}
