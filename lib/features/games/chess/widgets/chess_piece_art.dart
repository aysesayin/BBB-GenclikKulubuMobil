import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../data/chess_board.dart';

/// Satranç taşı çizimi (45×45 alanda, uygulamaya özgü sade siluetler; görsel dosyası yok). Beyaz taş açık dolgu koyu
/// kontur, siyah taş koyu dolgu açık kontur: iki kare renginde de seçilir. [code]: tahtadaki kod (artı beyaz).
class ChessPieceArt extends StatelessWidget {
  const ChessPieceArt({super.key, required this.code, required this.size});

  final int code;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return CustomPaint(
      size: Size.square(size),
      painter: ChessPiecePainter(codes: [code], light: p.paper, dark: p.onTile),
    );
  }
}

/// Tahtanın koyu karesi renginde zemin üstünde taş(lar): beyaz ile siyah, açık ve koyu temada karışmaz. Birden çok taş
/// üst üste binerek dizilir.
class ChessPieceChip extends StatelessWidget {
  const ChessPieceChip({super.key, required this.codes, required this.size, this.padding = 2});

  final List<int> codes;
  final double size, padding;

  static const _step = .6;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(color: p.tile3, borderRadius: BorderRadius.circular((size + padding * 2) * .26)),
      child: Padding(
        padding: EdgeInsets.all(padding),
        child: CustomPaint(
          size: Size(size * (1 + (codes.length - 1) * _step), size),
          painter: ChessPiecePainter(codes: codes, light: p.paper, dark: p.onTile, step: _step),
        ),
      ),
    );
  }
}

/// Taşları yan yana çizer; [step] iki taşın arası (boya oranla): alınan taşlar üst üste biner.
class ChessPiecePainter extends CustomPainter {
  const ChessPiecePainter({required this.codes, required this.light, required this.dark, this.step = 1});

  final List<int> codes;
  final Color light, dark;
  final double step;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.height / 45;
    for (final (i, code) in codes.indexed) {
      final piece = ChessPiece.of(code);
      if (piece == null) continue;
      final fill = Paint()..color = code > 0 ? light : dark;
      final line = Paint()
        ..color = code > 0 ? dark : light
        ..style = PaintingStyle.stroke
        ..strokeWidth = code > 0 ? 1.9 : 1.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final art = _art[piece]!;
      canvas
        ..save()
        ..translate(i * size.height * step, 0)
        ..scale(scale);
      for (final shape in art.shapes) {
        canvas
          ..drawPath(shape, fill)
          ..drawPath(shape, line);
      }
      final details = art.details;
      if (details != null) canvas.drawPath(details, line);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(ChessPiecePainter old) =>
      old.light != light ||
      old.dark != dark ||
      old.step != step ||
      old.codes.length != codes.length ||
      !_same(old.codes, codes);

  static bool _same(List<int> a, List<int> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static const _base = 'M12.5 35.5H32.5C33.9 35.5 35 36.6 35 38V40H10V38C10 36.6 11.1 35.5 12.5 35.5Z';

  static final Map<ChessPiece, ({List<Path> shapes, Path? details})> _art = {
    ChessPiece.pawn: _piece([
      'M22.5 17C17.5 18.5 16.5 21.5 18.5 24C18.5 29 16 32 14.5 35.5H30.5C29 32 26.5 29 26.5 24C28.5 21.5 27.5 18.5 22.5 17Z',
      _circle(22.5, 13.5, 5.6),
      _base,
    ]),
    ChessPiece.rook: _piece([
      'M16 19.5H29L30.5 35.5H14.5Z',
      'M12 8.5H16.6V12H20.2V8.5H24.8V12H28.4V8.5H33V17L30 20.5H15L12 17Z',
      _base,
    ], 'M16 30.5H29'),
    ChessPiece.knight: _piece([
      'M14.5 35.5C14.5 29.5 20 27.5 21 22.5C18.5 24 16.5 26 13.6 25.2C10.4 24.3 10.4 21 12.2 18.8C14.2 16.2 14.6 13.6 17 11.4'
          'L16.6 6.5L21 9.6C29.5 9.8 33.6 17 33.6 26C33.6 30 32.8 33 32 35.5Z',
      _base,
    ], 'M18.2 15.4V16.2M25.4 13.4C28.6 16.6 29.8 21.4 29.4 27.6'),
    ChessPiece.bishop: _piece([
      'M17.5 28.5H27.5L30 35.5H15Z',
      'M22.5 10C28.6 14.4 31 19 29.4 24C28.7 26.2 27.6 28.5 27.6 28.5H17.4C17.4 28.5 16.3 26.2 15.6 24C14 19 16.4 14.4 22.5 10Z',
      _circle(22.5, 7.8, 2.6),
      _base,
    ], 'M22.5 16.5V24.5M18.8 20.2H26.2'),
    ChessPiece.queen: _piece([
      'M9.5 13L15.4 21.5L16.6 10L22.5 20.5L28.4 10L29.6 21.5L35.5 13L31.5 30.5L30.8 35.5H14.2L13.5 30.5Z',
      _circle(9.5, 11.2, 2.3),
      _circle(16.6, 8, 2.3),
      _circle(28.4, 8, 2.3),
      _circle(35.5, 11.2, 2.3),
      _base,
    ], 'M13.8 30.5H31.2'),
    ChessPiece.king: _piece([
      'M20.9 4H24.1V6.7H26.8V9.9H24.1V14H20.9V9.9H18.2V6.7H20.9Z',
      'M22.5 13C26.4 13 27.8 16 26.2 19C30.4 15.8 36.4 17.2 36.2 22.6C36 26.8 32.2 28 31.4 31L30.8 35.5H14.2L13.6 31'
          'C12.8 28 9 26.8 8.8 22.6C8.6 17.2 14.6 15.8 18.8 19C17.2 16 18.6 13 22.5 13Z',
      _base,
    ], 'M13.8 30.5H31.2'),
  };

  static ({List<Path> shapes, Path? details}) _piece(List<String> shapes, [String? details]) =>
      (shapes: [for (final s in shapes) _parse(s)], details: details == null ? null : _parse(details));

  /// Daireyi dört eğriyle yazar.
  static String _circle(double x, double y, double r) {
    final k = r * .5523;
    return 'M${x - r} $y C${x - r} ${y - k} ${x - k} ${y - r} $x ${y - r} C${x + k} ${y - r} ${x + r} ${y - k} ${x + r} $y '
        'C${x + r} ${y + k} ${x + k} ${y + r} $x ${y + r} C${x - k} ${y + r} ${x - r} ${y + k} ${x - r} $y Z';
  }

  /// Yalnız mutlak M, L, H, V, C, Z komutlarını okur (çizimlerin hepsi bunlarla yazılı).
  static Path _parse(String d) {
    final path = Path();
    var x = 0.0, y = 0.0;
    for (final part in RegExp(r'([MLHVCZ])([^MLHVCZ]*)').allMatches(d)) {
      final n = [for (final v in RegExp(r'-?\d+(?:\.\d+)?').allMatches(part[2]!)) double.parse(v[0]!)];
      switch (part[1]) {
        case 'M':
          path.moveTo(x = n[0], y = n[1]);
        case 'L':
          path.lineTo(x = n[0], y = n[1]);
        case 'H':
          path.lineTo(x = n[0], y);
        case 'V':
          path.lineTo(x, y = n[0]);
        case 'C':
          path.cubicTo(n[0], n[1], n[2], n[3], x = n[4], y = n[5]);
        case 'Z':
          path.close();
      }
    }
    return path;
  }
}
