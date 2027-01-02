import 'package:flutter/widgets.dart';

/// Çeviride yeri dile göre değişen kalın parça: [emphasize] ile işaretlenen bölüm [emphasisSpans]'te kalın çizilir.
String emphasize(String part) => '$_mark$part$_mark';

const _mark = '\u0001';

List<InlineSpan> emphasisSpans(String text) {
  final parts = text.split(_mark);
  return [
    for (var i = 0; i < parts.length; i++)
      if (parts[i].isNotEmpty) TextSpan(text: parts[i], style: i.isOdd ? const TextStyle(fontWeight: FontWeight.w900) : null),
  ];
}

/// İşaretsiz metin (ekran okuyucu).
String emphasisPlain(String text) => text.replaceAll(_mark, '');
