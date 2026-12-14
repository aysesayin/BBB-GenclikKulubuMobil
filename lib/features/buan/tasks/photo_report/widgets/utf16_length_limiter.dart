import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Metin sınırını sunucu ve görünüm modeliyle aynı birimde, UTF-16 kod birimiyle (.NET `string.Length`, Dart
/// `String.length`) uygular. Flutter'ın `LengthLimitingTextInputFormatter`'ı grafem kümesi saydığından emojili metin
/// alana sığar ama sınırı aşar ve "Gönder" nedensiz kapalı kalırdı.
///
/// Sınırı aşan girdi:
/// - Metin sınırdayken imleç tek noktadaysa yeni girdi kabul edilmez (eski değer kalır; Flutter'ın sınırlayıcısı gibi).
///   Sondan kısaltmak imlecin ardındaki metni sessizce silerdi.
/// - Girdi imleçteki ya da seçili metnin yerine yazılmışsa (yazma, ortaya yapıştırma) yalnız girilen metin sığdığı
///   kadar, grafem kümesi bölünmeden alınır; imlecin ardındaki metin korunur. Hiçbiri sığmazsa eski değer kalır.
/// - Bu biçime uymayan değişiklik (IME önerisi, programla değişen metin) sondan, grafem kümesi bölünmeden kısaltılır.
/// Seçim ve IME composing aralığı yeni metnin içine kırpılır.
class Utf16LengthLimiter extends TextInputFormatter {
  const Utf16LengthLimiter(this.maxLength);

  final int maxLength;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.length <= maxLength) return newValue;
    if (oldValue.text.length == maxLength && oldValue.selection.isCollapsed) return oldValue;
    return _fitInsertion(oldValue, newValue) ?? _truncateTail(newValue);
  }

  /// Eski seçimin (ya da imlecin) yerine girilen metni sığdığı kadar alır. Değişiklik bu biçimde değilse null.
  TextEditingValue? _fitInsertion(TextEditingValue oldValue, TextEditingValue newValue) {
    final sel = oldValue.selection, old = oldValue.text, text = newValue.text;
    if (!sel.isValid || sel.end > old.length) return null;
    final before = old.substring(0, sel.start), after = old.substring(sel.end);
    if (text.length < before.length + after.length || !text.startsWith(before) || !text.endsWith(after)) return null;
    final room = maxLength - before.length - after.length;
    if (room < 0) return null;
    final typed = text.substring(before.length, text.length - after.length);
    final kept = truncate(typed, room);
    if (kept.isEmpty) return oldValue;
    final cut = typed.length - kept.length, keptEnd = before.length + kept.length, afterStart = text.length - after.length;
    // Yeni metindeki konum → kısaltılmış metindeki konum: atılan parçanın içi, alınan parçanın sonuna düşer.
    int map(int o) => o < 0 ? o : (o >= afterStart ? o - cut : math.min(o, keptEnd));
    final s = newValue.selection;
    return TextEditingValue(
      text: before + kept + after,
      selection: s.isValid
          ? s.copyWith(baseOffset: map(s.baseOffset), extentOffset: map(s.extentOffset))
          : TextSelection.collapsed(offset: keptEnd),
      composing: _range(newValue.composing, map),
    );
  }

  TextEditingValue _truncateTail(TextEditingValue newValue) {
    final text = truncate(newValue.text, maxLength);
    int clamp(int offset) => offset.clamp(-1, text.length);
    final s = newValue.selection;
    return TextEditingValue(
      text: text,
      selection: s.copyWith(baseOffset: clamp(s.baseOffset), extentOffset: clamp(s.extentOffset)),
      composing: _range(newValue.composing, clamp),
    );
  }

  /// Composing aralığı yeni konumlara taşınır; boşa düşerse kalkar.
  static TextRange _range(TextRange r, int Function(int) map) {
    if (!r.isValid || r.isCollapsed) return TextRange.empty;
    final start = map(r.start), end = map(r.end);
    return start < end ? TextRange(start: start, end: end) : TextRange.empty;
  }

  /// [text]'in en çok [max] UTF-16 birimlik başı; son grafem kümesi (emoji, birleşik harf) yarım kalmaz.
  static String truncate(String text, int max) {
    if (text.length <= max) return text;
    final out = StringBuffer();
    var length = 0;
    for (final c in text.characters) {
      if (length + c.length > max) break;
      out.write(c);
      length += c.length;
    }
    return out.toString();
  }
}
