import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../game_cards.dart' show gameTileOf;
import '../game_icons.dart';

/// Oyun kartının kapağı: oyunun kendi rengi ([gameTileOf]) üstünde kendi motifi (dekoratif, ekran okuyucuda yok).
/// Çizim 160×100 alanda ortalanır; kutu daha genişse zemin rengi kenarlara uzar.
///
/// [compact] (küçük kare, yatay kart): çizim yerine oyunun ikonu, aynı renk zeminde: küçük boyda okunur kalır.
class GameCoverArt extends StatelessWidget {
  const GameCoverArt({super.key, required this.kind, this.compact = false});

  final GameKind kind;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final base = gameTileOf(p, kind);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [base, Color.lerp(base, p.paper, .3)!],
        ),
      ),
      child: compact
          ? Center(child: AppIcon(GameIcons.of(kind), size: 28, color: p.onTile, strokeWidth: 2.2))
          : SizedBox.expand(child: SvgArt(gameCoverSvg(p, kind))),
    );
  }
}

/// Kapağın SVG'si (renkler paletten; `onTile` çizgi, `paper` dolgu her iki temada da aynı).
String gameCoverSvg(AppPalette p, GameKind kind) {
  final k = p.onTile.hex, w = p.paper.hex;
  final decor =
      '<circle cx="148" cy="8" r="34" fill="$w" fill-opacity=".22"/><circle cx="8" cy="98" r="26" fill="$w" fill-opacity=".18"/>'
      '<circle cx="18" cy="18" r="3" fill="$w" fill-opacity=".7"/><circle cx="146" cy="86" r="2.5" fill="$w" fill-opacity=".7"/>';
  final body = switch (kind) {
    GameKind.dailyWord => _word(p, k, w),
    GameKind.groups => _groups(p, k, w),
    GameKind.wordSearch => _wordSearch(p, k, w),
    GameKind.target => _target(p, k, w),
    GameKind.sudoku => _sudoku(p, k, w),
    GameKind.speedTap => _speedTap(k, w),
    GameKind.mathSprint => _mathSprint(k, w),
    GameKind.merge2048 => _merge(p, k, w),
    GameKind.chess => _chess(p, k, w),
    GameKind.whereIsIt => _where(p, k, w),
    GameKind.older => _older(p, k, w),
    GameKind.puzzle => _puzzle(p, k, w),
    GameKind.memory => _memory(k, w),
    GameKind.quiz || GameKind.other => _fallback(GameIcons.of(kind), k, w),
  };
  return '<svg viewBox="0 0 160 100" xmlns="http://www.w3.org/2000/svg">$decor$body</svg>';
}

String _rect(
  num x,
  num y,
  num width,
  num height,
  String fill, {
  String? stroke,
  num sw = 2.5,
  num r = 4,
  String extra = '',
}) =>
    '<rect x="$x" y="$y" width="$width" height="$height" rx="$r" fill="$fill"'
    '${stroke == null ? '' : ' stroke="$stroke" stroke-width="$sw"'}$extra/>';

String _line(String d, String color, {num sw = 4}) =>
    '<path d="$d" fill="none" stroke="$color" stroke-width="$sw" stroke-linecap="round" stroke-linejoin="round"/>';

/// Günün Kelimesi: 3 satır harf karosu, son satır çözülmüş.
String _word(AppPalette p, String k, String w) {
  final g = p.success.hex, y = p.cta.hex;
  final rows = [
    [w, y, w, w, g],
    [g, w, y, g, w],
    [g, g, g, g, g],
  ];
  final b = StringBuffer();
  for (var r = 0; r < rows.length; r++) {
    for (var c = 0; c < 5; c++) {
      b.write(_rect(32 + c * 20, 18 + r * 22, 16, 16, rows[r][c], stroke: k, sw: 2.2));
    }
  }
  return '$b';
}

/// Dörtlü Bul: 4×4 kelime karosu; üst satır bulunmuş grup bandı, iki karo seçili.
String _groups(AppPalette p, String k, String w) {
  final b = StringBuffer(_rect(30, 18, 100, 13, p.tile1.hex, stroke: k, sw: 2.2, r: 6));
  for (var r = 1; r < 4; r++) {
    for (var c = 0; c < 4; c++) {
      final selected = (r == 1 && c == 1) || (r == 2 && c == 3);
      b.write(_rect(30 + c * 26, 18 + r * 17, 22, 13, selected ? p.cta.hex : w, stroke: k, sw: 2.2, r: 4));
    }
  }
  return '$b';
}

/// Kelime Avı: harf noktaları, çapraz bulunmuş kelime şeridi ve büyüteç.
String _wordSearch(AppPalette p, String k, String w) {
  final b = StringBuffer()
    ..write(_line('M34 42H82', w, sw: 13))
    ..write('<path d="M50 26L98 74" stroke="${p.tile1.hex}" stroke-width="13" stroke-linecap="round"/>');
  for (var r = 0; r < 4; r++) {
    for (var c = 0; c < 5; c++) {
      b.write('<circle cx="${34 + c * 16}" cy="${26 + r * 16}" r="2.8" fill="$k"/>');
    }
  }
  b
    ..write('<circle cx="116" cy="40" r="17" fill="$w" fill-opacity=".6" stroke="$k" stroke-width="5"/>')
    ..write(_line('M128 52L142 66', k, sw: 7));
  return '$b';
}

/// Hedef Sayı: hedef tahtası, ok ve sayı karoları.
String _target(AppPalette p, String k, String w) =>
    '<circle cx="64" cy="52" r="36" fill="$w" stroke="$k" stroke-width="3"/>'
    '<circle cx="64" cy="52" r="25" fill="${p.tile1.hex}"/><circle cx="64" cy="52" r="15" fill="$w"/>'
    '<circle cx="64" cy="52" r="6" fill="$k"/>'
    '${_line('M66 50L120 18', k, sw: 4)}'
    '<path d="M116 12L132 12L124 26Z" fill="${p.cta.hex}" stroke="$k" stroke-width="2.5" stroke-linejoin="round"/>'
    '${_rect(108, 64, 20, 20, w, stroke: k)}${_line('M118 69V79', k, sw: 3)}'
    '${_rect(132, 64, 20, 20, w, stroke: k)}${_line('M137 74H147M142 69V79', k, sw: 3)}';

/// Mini Sudoku: 3×3 kutulu tahta, birkaç dolu hücre.
String _sudoku(AppPalette p, String k, String w) =>
    '${_rect(18, 58, 14, 14, w, r: 3, extra: ' fill-opacity=".7"')}'
    '${_rect(44, 14, 72, 72, w, stroke: k, sw: 3, r: 8)}'
    '${_rect(68, 14, 24, 24, p.cta.hex, r: 0)}${_rect(92, 38, 24, 24, p.tile1.hex, r: 0)}'
    '${_line('M68 14V86M92 14V86M44 38H116M44 62H116', k, sw: 1.8)}'
    '${_rect(44, 14, 72, 72, 'none', stroke: k, sw: 3, r: 8)}'
    '${_line('M56 20V32M80 44V56M104 20V32', k, sw: 3)}'
    '<circle cx="56" cy="74" r="5" fill="none" stroke="$k" stroke-width="3"/>'
    '<circle cx="80" cy="74" r="5" fill="none" stroke="$k" stroke-width="3"/>';

/// Hızlı Parmak: şimşek, hız çizgileri ve sayı noktaları.
String _speedTap(String k, String w) =>
    '${_line('M16 36H40M10 50H38M18 64H38', k, sw: 4)}'
    '<path d="${GameIcons.speedTap}" transform="translate(44 6) scale(3.6)" fill="$w" stroke="$k" stroke-width=".85" '
    'stroke-linejoin="round"/>'
    '<circle cx="128" cy="26" r="10" fill="$w" stroke="$k" stroke-width="2.5"/>${_line('M128 21V31', k, sw: 2.5)}'
    '<circle cx="134" cy="72" r="10" fill="$w" stroke="$k" stroke-width="2.5"/>${_line('M130 69H137L131 77', k, sw: 2.5)}';

/// Hızlı Hesap: dört işlem karosu ve kronometre.
String _mathSprint(String k, String w) =>
    '${_rect(23, 19, 26, 26, w, stroke: k, r: 7)}${_rect(53, 19, 26, 26, w, stroke: k, r: 7)}'
    '${_rect(23, 55, 26, 26, w, stroke: k, r: 7)}${_rect(53, 55, 26, 26, w, stroke: k, r: 7)}'
    '${_line('M30 32H42M36 26V38M60 26L72 38M72 26L60 38M30 68H42M60 68H72', k, sw: 3.5)}'
    '<circle cx="66" cy="62" r="2" fill="$k"/><circle cx="66" cy="74" r="2" fill="$k"/>'
    '<circle cx="114" cy="56" r="28" fill="$w" stroke="$k" stroke-width="4"/>'
    '${_rect(107, 18, 14, 8, k, r: 2)}${_line('M136 34L142 28', k, sw: 4)}'
    '${_line('M114 56V38M114 56L126 64', k, sw: 4)}<circle cx="114" cy="56" r="3.5" fill="$k"/>';

/// 2048: birleşen iki "2" karosu ve çıkan "4".
String _merge(AppPalette p, String k, String w) =>
    '${_line('M10 40H22M6 52H18M10 64H22', w, sw: 5)}'
    '${_rect(28, 34, 36, 36, w, stroke: k, sw: 3, r: 8)}${_rect(46, 34, 36, 36, w, stroke: k, sw: 3, r: 8)}'
    '${_line('M58 46a6 6 0 0 1 12 0c0 5-12 8-12 14H71', k, sw: 4)}'
    '<path d="M88 44L98 52L88 60Z" fill="$k"/>'
    '${_rect(102, 26, 46, 46, p.tile1.hex, stroke: k, sw: 3, r: 10)}'
    '${_line('M128 60V37L115 53H134', k, sw: 5)}';

/// Satranç: tahta köşesi üstünde beyaz kale ve siyah piyon.
String _chess(AppPalette p, String k, String w) {
  final b = StringBuffer(_rect(20, 58, 120, 30, w, r: 0));
  for (var r = 0; r < 2; r++) {
    for (var c = 0; c < 8; c++) {
      if ((r + c).isOdd) b.write(_rect(20 + c * 15, 58 + r * 15, 15, 15, p.teal.hex, r: 0, extra: ' fill-opacity=".45"'));
    }
  }
  b
    ..write(_rect(20, 58, 120, 30, 'none', stroke: k, sw: 3, r: 2))
    ..write(
      '<path d="M44 12H52V19H59V12H67V19H74V12H82V28L76 34L79 62H47L50 34L44 28Z" fill="$w" stroke="$k" stroke-width="3" stroke-linejoin="round"/>'
      '<path d="M42 62H84V72H42Z" fill="$w" stroke="$k" stroke-width="3" stroke-linejoin="round"/>',
    )
    ..write('<path d="M110 40C103 42 102 47 105 50C105 57 101 61 98 66H122C119 61 115 57 115 50C118 47 117 42 110 40Z" fill="$k"/>')
    ..write('<circle cx="110" cy="33" r="9" fill="$k"/>${_rect(95, 66, 30, 8, k, r: 2)}');
  return '$b';
}

/// Nerede Bu?: harita kartı (yol, nehir, park) ve konum iğnesi.
String _where(AppPalette p, String k, String w) =>
    '${_rect(22, 16, 96, 68, w, stroke: k, sw: 3, r: 10)}'
    '<path d="M24 62C44 52 58 72 80 62S108 50 116 56" fill="none" stroke="${p.tile3.hex}" stroke-width="8" stroke-linecap="round"/>'
    '<path d="M24 38H116M60 18V82" fill="none" stroke="$k" stroke-opacity=".25" stroke-width="3"/>'
    '<circle cx="42" cy="30" r="8" fill="${p.grn.hex}"/>'
    '<ellipse cx="98" cy="76" rx="9" ry="3" fill="$k" fill-opacity=".2"/>'
    '<path d="M98 72C98 72 80 54 80 42a18 18 0 1 1 36 0c0 12-18 30-18 30z" fill="${p.tile1.hex}" stroke="$k" '
    'stroke-width="3" stroke-linejoin="round"/>'
    '<circle cx="98" cy="42" r="6" fill="$w" stroke="$k" stroke-width="2.5"/>';

/// Hangisi Daha Eski?: kubbeli tarihi yapı, kum saati ve modern bina.
String _older(AppPalette p, String k, String w) {
  final b = StringBuffer()
    ..write(_rect(18, 54, 50, 30, w, stroke: k, sw: 3, r: 2))
    ..write('<path d="M24 54a19 19 0 0 1 38 0z" fill="$w" stroke="$k" stroke-width="3" stroke-linejoin="round"/>')
    ..write(_line('M43 35V28M37 84V74a6 6 0 0 1 12 0V84', k, sw: 2.8))
    ..write(_rect(72, 30, 8, 54, w, stroke: k, sw: 3, r: 1))
    ..write('<path d="M70 30L76 18L82 30Z" fill="$w" stroke="$k" stroke-width="3" stroke-linejoin="round"/>')
    ..write('<circle cx="99" cy="58" r="14" fill="$k"/>')
    ..write(
      '<path d="${GameIcons.older}" transform="translate(87 46)" fill="none" stroke="$w" stroke-width="2.2" '
      'stroke-linecap="round" stroke-linejoin="round"/>',
    )
    ..write(_rect(118, 22, 30, 62, w, stroke: k, sw: 3, r: 3));
  for (var r = 0; r < 4; r++) {
    for (var c = 0; c < 2; c++) {
      b.write(_rect(124 + c * 12, 30 + r * 12, 6, 6, p.tile3.hex, r: 1.5));
    }
  }
  b.write(_line('M10 84H152', k, sw: 3));
  return '$b';
}

/// Bursa Yapbozu: eksik parçalı tahta ve yerine oturacak parça.
String _puzzle(AppPalette p, String k, String w) =>
    '${_rect(30, 14, 72, 72, w, r: 8)}${_rect(66, 14, 36, 36, k, r: 0, extra: ' fill-opacity=".14"')}'
    '${_line('M30 50H42a5 5 0 1 1 10 0H66V62a5 5 0 1 0 0 10V86M66 50H102', k, sw: 2.5)}'
    '${_rect(30, 14, 72, 72, 'none', stroke: k, sw: 3, r: 8)}'
    '<path d="${GameIcons.puzzle}" transform="translate(98 6) scale(2.6)" fill="${p.cta.hex}" stroke="$k" '
    'stroke-width="1.1" stroke-linejoin="round"/>';

/// Hafıza Kartları: iki kapalı, bir açık (koza) kart.
String _memory(String k, String w) {
  String back(num x) =>
      '${_rect(x, 30, 34, 46, k, r: 6)}${_rect(x + 5, 35, 24, 36, 'none', stroke: w, sw: 2, r: 4)}'
      '<path d="M${x + 17} 45l6 8-6 8-6-8z" fill="$w"/>';
  return '${back(26)}${back(100)}'
      '${_rect(63, 22, 34, 46, w, stroke: k, sw: 3, r: 6)}'
      '<path d="${GameIcons.symbols.first}" transform="translate(63.2 28.2) scale(1.4)" fill="none" stroke="$k" '
      'stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>'
      '${_line('M106 12V20M102 16H110', w, sw: 2.5)}';
}

/// Bilinmeyen oyun: beyaz daire içinde oyunun ikonu.
String _fallback(String icon, String k, String w) =>
    '<circle cx="80" cy="50" r="32" fill="$w" stroke="$k" stroke-width="3"/>'
    '<path d="$icon" transform="translate(56 26) scale(2)" fill="none" stroke="$k" stroke-width="1.3" '
    'stroke-linecap="round" stroke-linejoin="round"/>';
