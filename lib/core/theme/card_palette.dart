import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// Üye kartının seçilebilir renkleri; sıra seçicideki sıradır. Kodlar site ve API ile aynı (`profil.kartRengi`).
enum CardColor {
  bursa('BURSA', CardPalette.bursa),
  white('BEYAZ', CardPalette.white),
  purple('MOR', CardPalette.purple),
  turquoise('TURKUAZ', CardPalette.turquoise),
  navy('LACIVERT', CardPalette.navy),
  coral('MERCAN', CardPalette.coral),
  night('GECE', CardPalette.night);

  const CardColor(this.code, this.palette);

  final String code;
  final CardPalette palette;

  /// Alan yoksa (eski sunucu) ya da kod bilinmiyorsa (yeni renk, eski uygulama) varsayılan [bursa].
  static CardColor fromCode(Object? code) => values.firstWhere((c) => c.code == code, orElse: () => bursa);

  static String toCode(CardColor c) => c.code;
}

/// Üye kartının renkleri. Açık ve koyu temada aynı çizilir, bu yüzden `AppPalette`'te değil. Değerler siteyle ortak ve
/// kontrastı ölçülmüş: tek başına değiştirilmez.
class CardPalette {
  const CardPalette({
    required this.start,
    required this.end,
    required this.on,
    required this.script,
    required this.topBlob,
    required this.topBlobOpacity,
    required this.bottomBlob,
    required this.bottomBlobOpacity,
    required this.triangle,
    required this.sheen,
    required this.back,
    required this.shadow,
    this.edge,
  });

  /// Zemin gradyanı ([gradient]).
  final Color start, end;

  /// Yazı ve QR simgesi.
  final Color on;

  /// "Bursa" el yazısı.
  final Color script;
  final Color topBlob, bottomBlob, triangle;
  final double topBlobOpacity, bottomBlobOpacity;

  /// Beyaz parlamanın opaklık çarpanı; 0 → parlama yok.
  final double sheen;

  /// Arka yüzün zemini; üstündeki yazı beyaz.
  final Color back;
  final Color shadow;

  /// İç çerçeve (yalnız beyaz kart: açık zeminde kenarı belli olsun).
  final Color? edge;

  /// Kart yüzünün eni / boyu.
  static const aspectRatio = 1 / .595;

  /// CSS `linear-gradient(160deg, …)` karşılığı; bitiş noktaları kutunun en-boy oranına ([aspect]) bağlıdır.
  LinearGradient gradient([double aspect = aspectRatio]) {
    const angle = 160 * math.pi / 180;
    final dx = math.sin(angle), dy = -math.cos(angle);
    final length = aspect * dx + dy;
    final to = Alignment(dx * length / aspect, dy * length);
    return LinearGradient(begin: -to, end: to, colors: [start, end]);
  }

  List<BoxShadow> get shadows => [BoxShadow(color: shadow.withValues(alpha: .35), blurRadius: 36, offset: const Offset(0, 18))];

  static const bursa = CardPalette(
    start: Color(0xFF0B6E38),
    end: Color(0xFF075227),
    on: Color(0xFFFFFFFF),
    script: Color(0xFFE3F6C4),
    topBlob: Color(0xFFFFFFFF),
    topBlobOpacity: .07,
    bottomBlob: Color(0xFF8CC63F),
    bottomBlobOpacity: .12,
    triangle: Color(0xFF064A25),
    sheen: .2,
    back: Color(0xFF073D20),
    shadow: Color.fromRGBO(5, 60, 30, 1),
  );

  static const white = CardPalette(
    start: Color(0xFFFFFFFF),
    end: Color(0xFFEDF6EE),
    on: Color(0xFF0A5A2E),
    script: Color(0xFF0A5A2E),
    topBlob: Color(0xFF0D7D40),
    topBlobOpacity: .10,
    bottomBlob: Color(0xFF8CC63F),
    bottomBlobOpacity: .14,
    triangle: Color(0xFFE1F0E3),
    sheen: 0,
    back: Color(0xFF073D20),
    shadow: Color.fromRGBO(5, 60, 30, 1),
    edge: Color(0xFFC4DCC9),
  );

  static const purple = CardPalette(
    start: Color(0xFF6E0B75),
    end: Color(0xFF56095B),
    on: Color(0xFFFFFFFF),
    script: Color(0xFFA5DD5A),
    topBlob: Color(0xFFFFFFFF),
    topBlobOpacity: .07,
    bottomBlob: Color(0xFFAF79B3),
    bottomBlobOpacity: .2,
    triangle: Color(0xFF440749),
    sheen: .2,
    back: Color(0xFF2B0530),
    shadow: Color.fromRGBO(68, 7, 73, 1),
  );

  static const turquoise = CardPalette(
    start: Color(0xFF14626A),
    end: Color(0xFF0D474E),
    on: Color(0xFFFFFFFF),
    script: Color(0xFFD2F3F6),
    topBlob: Color(0xFFFFFFFF),
    topBlobOpacity: .07,
    bottomBlob: Color(0xFF2BB3C0),
    bottomBlobOpacity: .18,
    triangle: Color(0xFF0C3A40),
    sheen: .2,
    back: Color(0xFF0C3A40),
    shadow: Color.fromRGBO(10, 55, 60, 1),
  );

  static const navy = CardPalette(
    start: Color(0xFF1F3A8A),
    end: Color(0xFF162A66),
    on: Color(0xFFFFFFFF),
    script: Color(0xFFCFDCFF),
    topBlob: Color(0xFFFFFFFF),
    topBlobOpacity: .12,
    bottomBlob: Color(0xFF4F7CFF),
    bottomBlobOpacity: .2,
    triangle: Color(0xFF101D47),
    sheen: .2,
    back: Color(0xFF101D47),
    shadow: Color.fromRGBO(16, 29, 71, 1),
  );

  static const coral = CardPalette(
    start: Color(0xFFA8282D),
    end: Color(0xFF7F1D21),
    on: Color(0xFFFFFFFF),
    script: Color(0xFFFFE1D4),
    topBlob: Color(0xFFFFFFFF),
    topBlobOpacity: .07,
    bottomBlob: Color(0xFFF5A800),
    bottomBlobOpacity: .14,
    triangle: Color(0xFF5C1519),
    sheen: .2,
    back: Color(0xFF5C1519),
    shadow: Color.fromRGBO(92, 21, 25, 1),
  );

  static const night = CardPalette(
    start: Color(0xFF2C2843),
    end: Color(0xFF1E1B2E),
    on: Color(0xFFFFFFFF),
    script: Color(0xFFA5DD5A),
    topBlob: Color(0xFF2BB3C0),
    topBlobOpacity: .14,
    bottomBlob: Color(0xFF6E0B75),
    bottomBlobOpacity: .4,
    triangle: Color(0xFF332F50),
    sheen: .25,
    back: Color(0xFF14121F),
    shadow: Color.fromRGBO(20, 18, 31, 1),
  );
}
