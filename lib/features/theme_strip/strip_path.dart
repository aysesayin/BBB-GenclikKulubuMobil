import 'package:flutter/painting.dart';

/// SVG path verisi → [Path]. Çizim verisinin kullandığı komutlar: `M L H V C Q A Z` ve `a h q t`; tanınmayan komut hatadır
/// (yeni veri testte yakalanır). [dots]: sıfır uzunlukta çizgiler (`M x y h0`); her platformda görünsün diye ayrı verilir,
/// daire olarak çizilir.
class StripPath {
  StripPath._(this.path, this.dots);

  factory StripPath.parse(String d) {
    final path = Path();
    final dots = <Offset>[];
    final tokens = _token.allMatches(d).map((m) => m[0]!).toList();
    var i = 0;
    var command = '';
    var at = Offset.zero, start = Offset.zero;
    Offset? control;
    double next() => double.parse(tokens[i++]);
    while (i < tokens.length) {
      if (_letter.hasMatch(tokens[i])) command = tokens[i++];
      Offset? used;
      switch (command) {
        case 'M':
          at = start = Offset(next(), next());
          path.moveTo(at.dx, at.dy);
          command = 'L';
        case 'L':
          at = Offset(next(), next());
          path.lineTo(at.dx, at.dy);
        case 'H':
          at = Offset(next(), at.dy);
          path.lineTo(at.dx, at.dy);
        case 'V':
          at = Offset(at.dx, next());
          path.lineTo(at.dx, at.dy);
        case 'h':
          final dx = next();
          if (dx == 0) {
            dots.add(at);
          } else {
            at = at.translate(dx, 0);
            path.lineTo(at.dx, at.dy);
          }
        case 'C':
          final a = Offset(next(), next()), b = Offset(next(), next());
          at = Offset(next(), next());
          path.cubicTo(a.dx, a.dy, b.dx, b.dy, at.dx, at.dy);
        case 'Q' || 'q' || 't':
          final from = command == 'Q' ? Offset.zero : at;
          used = command == 't' ? at * 2 - (control ?? at) : from + Offset(next(), next());
          at = from + Offset(next(), next());
          path.quadraticBezierTo(used.dx, used.dy, at.dx, at.dy);
        case 'A' || 'a':
          final radius = Radius.elliptical(next(), next());
          final rotation = next();
          final large = next() == 1, clockwise = next() == 1;
          at = (command == 'a' ? at : Offset.zero) + Offset(next(), next());
          path.arcToPoint(at, radius: radius, rotation: rotation, largeArc: large, clockwise: clockwise);
        case 'Z':
          path.close();
          at = start;
          command = '';
        default:
          throw FormatException('Tanınmayan path komutu "$command"', d);
      }
      control = used;
    }
    return StripPath._(path, dots);
  }

  static final _letter = RegExp('[A-Za-z]');
  static final _token = RegExp(r'[A-Za-z]|-?\d*\.?\d+');

  final Path path;
  final List<Offset> dots;
}
