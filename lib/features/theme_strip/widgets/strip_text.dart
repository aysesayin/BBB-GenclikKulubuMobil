import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

/// Şerit metni her zaman Türkçedir; uygulama başka dildeyken de ekran okuyucu Türkçe okur.
const stripLocale = Locale('tr');

AttributedString stripLabel(String text) => AttributedString(
  text,
  attributes: [
    if (text.isNotEmpty) LocaleStringAttribute(range: TextRange(start: 0, end: text.length), locale: stripLocale),
  ],
);

/// Şeridin bir metni: kesilmez, sığmazsa satırlar dengeli bölünür. `∞` yazı tipinde rakamlardan küçük olduğu için
/// büyütülüp indirilir ("193∞" aynı boyda görünür); satır yüksekliği değişmez.
class StripText extends StatelessWidget {
  const StripText(this.text, {super.key, required this.style, required this.align});

  final String text;
  final TextStyle style;
  final TextAlign align;

  static const _infinity = '∞', _infinityScale = 1.65, _infinityDrop = .15;

  /// [measuring]: satır ölçümü için; genişlik aynı, yer tutucu yok.
  TextSpan _span({required bool measuring}) {
    final big = style.copyWith(fontSize: style.fontSize! * _infinityScale, height: style.height! / _infinityScale);
    final parts = text.split(_infinity);
    return TextSpan(
      style: style,
      children: [
        for (final (i, part) in parts.indexed) ...[
          if (i > 0)
            measuring
                ? TextSpan(text: _infinity, style: big)
                : WidgetSpan(
                    alignment: PlaceholderAlignment.baseline,
                    baseline: TextBaseline.alphabetic,
                    child: Transform.translate(
                      offset: Offset(0, big.fontSize! * _infinityDrop),
                      // Yer tutucu dıştaki metinle birlikte ölçeklenir; içinde ikinci kez uygulanmaz.
                      child: RichText(text: TextSpan(text: _infinity, style: big)),
                    ),
                  ),
          if (part.isNotEmpty) TextSpan(text: part),
        ],
      ],
    );
  }

  /// Satır sayısını artırmayan en dar genişlik: son satırda tek sözcük kalmaz.
  double _balancedWidth(TextScaler scaler, double max) {
    final painter = TextPainter(
      text: _span(measuring: true),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      locale: stripLocale,
    )..layout(maxWidth: max);
    final lines = painter.computeLineMetrics().length;
    var low = painter.minIntrinsicWidth, high = max;
    if (lines > 1 && low < high) {
      for (var i = 0; i < 10; i++) {
        final mid = (low + high) / 2;
        painter.layout(maxWidth: mid);
        painter.computeLineMetrics().length > lines ? low = mid : high = mid;
      }
    }
    painter.dispose();
    return lines > 1 ? (high + 1).clamp(0, max).toDouble() : max;
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return Semantics(
      container: true,
      attributedLabel: stripLabel(text),
      textDirection: TextDirection.ltr,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, c) => Align(
          alignment: align == TextAlign.center ? Alignment.topCenter : Alignment.topLeft,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: _balancedWidth(scaler, c.maxWidth)),
            // Text değil: temadan gelen harf aralığı ölçülen genişliği tutmaz, satır sayısı artardı.
            child: RichText(
              text: _span(measuring: false),
              textScaler: scaler,
              textAlign: align,
              textDirection: TextDirection.ltr,
              locale: stripLocale,
            ),
          ),
        ),
      ),
    );
  }
}
