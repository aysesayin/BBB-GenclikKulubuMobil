import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../theme/app_palette.dart';
import 'deal_art.dart';

const _tau = math.pi * 2;

/// Kesirli kısım (0–1): döngüdeki konum.
double _fr(double x) => x - x.floorToDouble();

/// Sahne ölçüleri: sağ alttaki çıkartmanın merkezi [c] ve yarıçapı [r]; [s] sahne geneli parçacık ölçeği
/// (yol, konfeti, EKG, etiket, uçak), [k] çıkartmaya bağlı efektlerin ölçeği (halka, buhar, yörünge, sayfa).
class DealGeo {
  DealGeo(this.size, DealArtLayout l)
    : r = size.height * l.heroRadius,
      c = Offset(size.width - l.inset.dx - size.height * l.heroRadius, size.height - l.inset.dy - size.height * l.heroRadius),
      s = size.height * l.scale / 32;

  final Size size;
  final Offset c;
  final double r, s;

  /// Çıkartmayla birlikte küçülür.
  double get k => r / 32;

  /// Çizgi kalınlığı ve parçacık boyu için alt sınırlı [k]: küçük çıkartmada efekt kaybolmasın.
  double get kMin => math.max(k, .6);
  double get w => size.width;
  double get h => size.height;
}

/// Tona göre sahne renkleri. Açık pastel zeminde (nane, buz mavisi, krem) çizgiler koyu mürekkeple çizilir.
@immutable
class DealArtScheme {
  const DealArtScheme._(this.base, this.a1, this.a2, this.paper, this.ink, this.light, this.confetti);

  factory DealArtScheme.of(AppPalette p, int tone) {
    final base = p.tiles[(tone - 1).clamp(0, 5)];
    final (a1, a2) = switch (tone) {
      1 => (p.cta, p.buanFill),
      2 => (p.secondary, p.primary),
      3 => (p.primary, p.cta),
      4 => (p.buanFill, p.primary),
      5 => (p.secondary, p.cta),
      _ => (p.cta, p.hotFill),
    };
    return DealArtScheme._(base, a1, a2, p.paper, p.onTile, base.computeLuminance() > .55, [
      p.cta,
      p.hotFill,
      p.primary,
      p.secondary,
      p.buanFill,
      p.paper,
    ]);
  }

  final Color base, a1, a2, paper, ink;
  final bool light;
  final List<Color> confetti;

  /// Yol çizgisi, halka, buhar, EKG: koyu zeminde beyaz, açık zeminde yarı saydam mürekkep.
  Color get fx => light ? ink.withValues(alpha: .5) : paper.withValues(alpha: .85);

  /// Basılı indirim: ana mürekkep ve hafif kaymış vurgu baskısı.
  Color get printInk => light ? ink.withValues(alpha: .82) : paper;
  Color get printShadow => light ? a2.withValues(alpha: .55) : a1.withValues(alpha: .9);

  /// Para kâğıdı çizgileri ve kesik kupon çerçevesi.
  Color get guilloche => light ? ink.withValues(alpha: .1) : paper.withValues(alpha: .24);
  Color get frame => light ? ink.withValues(alpha: .32) : paper.withValues(alpha: .7);

  /// Açık zeminde beyaz konfeti/yıldız görünmez: yerine vurgu rengi.
  List<Color> get sprinkles => light ? [for (final c in confetti) c == paper ? a1 : c] : confetti;
}

/// Kahraman çıkartmanın o andaki hareketi (kayma, ölçek, dönüş).
({double dx, double dy, double sx, double sy, double rot}) heroMotion(DealFx fx, double v, DealGeo g) {
  double wave(int k) => math.sin(_tau * v * k);
  switch (fx) {
    case DealFx.road:
      // Motor titreşimi.
      return (dx: 0, dy: wave(12) * 1.1 * g.k, sx: 1, sy: 1, rot: wave(6) * .02);
    case DealFx.bounce:
      final b = math.sin(math.pi * 4 * v).abs();
      final squash = math.pow(1 - b, 8).toDouble() * .12;
      return (dx: 0, dy: -b * g.r * .5 + g.r * squash, sx: 1 + squash, sy: 1 - squash, rot: _tau * v * 2);
    case DealFx.ripple:
      final k = 1 + .05 * wave(4);
      return (dx: 0, dy: 0, sx: k, sy: k, rot: 0);
    case DealFx.pulse:
      // Kalp atışı: saniyede bir "tık-tık".
      final x = _fr(v * 6);
      double bump(double at, double w) => math.exp(-math.pow((x - at) / w, 2));
      final k = 1 + .10 * bump(.08, .045) + .06 * bump(.24, .05);
      return (dx: 0, dy: 0, sx: k, sy: k, rot: 0);
    case DealFx.confetti:
      return (dx: 0, dy: wave(4) * 1.5 * g.k, sx: 1, sy: 1, rot: wave(2) * .12);
    case DealFx.steam || DealFx.orbit:
      return (dx: 0, dy: wave(2) * 2.2 * g.k, sx: 1, sy: 1, rot: 0);
    case DealFx.pages || DealFx.sparkle || DealFx.rise || DealFx.flight:
      return (dx: 0, dy: wave(2) * 2.5 * g.k, sx: 1, sy: 1, rot: wave(1) * .08);
  }
}

/// Sahneyi iki katmanda çizer: [front] false → kupon zemini (para kâğıdı çizgileri, kesik çerçeve),
/// basılı indirim, çıkartmanın arkasındaki efekt; true → çıkartmanın önündeki efekt (konfeti, yıldız,
/// yörünge yarısı, uçak) ve parlama. Bilet çentiklerini [DealTicketClipper] keser.
class DealArtPainter extends CustomPainter {
  DealArtPainter({
    required this.t,
    required this.scheme,
    required this.fx,
    required this.layout,
    required this.seed,
    this.printed,
    this.front = false,
  }) : super(repaint: t);

  final Animation<double> t;
  final DealArtScheme scheme;
  final DealFx fx;
  final DealArtLayout layout;
  final int seed;
  final ({TextPainter ink, TextPainter shadow})? printed;
  final bool front;

  /// Parçacık başına sabit rastgele değerler (konum, evre, hız).
  late final List<List<double>> _rnd = () {
    final r = math.Random(seed ^ fx.index * 7919);
    return [
      for (var i = 0; i < 24; i++) [for (var j = 0; j < 4; j++) r.nextDouble()],
    ];
  }();

  Paint _stroke(Color c, double w) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = c;

  @override
  void paint(Canvas canvas, Size size) {
    final g = DealGeo(size, layout);
    final v = t.value;
    canvas.clipRect(Offset.zero & size);
    if (front) {
      _front(canvas, g, v);
      _shine(canvas, g, v);
    } else {
      _coupon(canvas, g, v);
      _printText(canvas, g);
      _back(canvas, g, v);
      if (const {
        DealFx.confetti,
        DealFx.steam,
        DealFx.pages,
        DealFx.sparkle,
        DealFx.rise,
        DealFx.flight,
        DealFx.pulse,
        DealFx.road,
      }.contains(fx)) {
        _sealRing(canvas, g, v);
      }
    }
  }

  // ---- Zemin ----

  /// Kupon: açıktan tona dikey zemin, iki aile örgü dalga (para kâğıdı deseni) ters yönlere kayar,
  /// içeride kesik çizgili çerçeve döner.
  void _coupon(Canvas canvas, DealGeo g, double v) {
    final s = scheme;
    final rect = Offset.zero & g.size;
    if (_bgSize != g.size) {
      _bgSize = g.size;
      _bg = Paint()..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [Color.lerp(s.base, s.paper, .32)!, s.base]);
    }
    canvas.drawRect(rect, _bg);
    final lines = _stroke(s.guilloche, math.max(.8, g.s));
    for (var fam = 0; fam < 2; fam++) {
      for (var i = 0; i < 6; i++) {
        final ph = _tau * v * (fam == 0 ? 1 : -1) + i * .9 + fam * math.pi;
        final path = Path();
        for (var x = -6.0; x <= g.w + 6; x += 4) {
          final u = x / g.w * _tau;
          final y = g.h * (.1 + i * .16) + math.sin(u * 1.5 + ph) * g.h * .08 + math.sin(u * 4 - ph) * g.h * .015;
          if (x == -6) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        canvas.drawPath(path, lines);
      }
    }
    canvas.drawPath(_dashes(g, v), _stroke(s.frame, 1.6 * g.s));
  }

  /// Zemin gradyanı boyut değişene dek aynı (her karede yeni shader kurulmaz).
  Size? _bgSize;
  late Paint _bg;

  /// Kesik çerçevenin evreye göre hazır çizgileri. Çerçeveyi ölçüp ~100 parçaya bölmek (computeMetrics /
  /// extractPath) her karede ve her kartta pahalıydı; aynı boydaki tüm kartlar (liste) bu yolları paylaşır.
  /// Evre [_dashSteps] adıma yuvarlanır (adım ≈ 0,3 px, saniyede ~30: göz ayırt etmez).
  static final _dashCache = <(Size, DealArtLayout), List<Path?>>{};
  static const _dashSteps = 32;

  Path _dashes(DealGeo g, double v) {
    final key = (g.size, layout);
    var steps = _dashCache[key];
    if (steps == null) {
      if (_dashCache.length >= 6) _dashCache.remove(_dashCache.keys.first);
      steps = _dashCache[key] = List<Path?>.filled(_dashSteps, null);
    }
    final i = (_fr(v * 6) * _dashSteps).floor() % _dashSteps;
    return steps[i] ??= _buildDashes(g, i / _dashSteps);
  }

  Path _buildDashes(DealGeo g, double phase) {
    final inset = 7 * g.s;
    final box = Rect.fromLTRB(inset, inset, g.w - inset, g.h - layout.cover - inset);
    final frame = Path()..addRRect(RRect.fromRectAndRadius(box, Radius.circular(12 * g.s)));
    final dash = 5 * g.s;
    final period = 9 * g.s;
    final dashes = Path();
    for (final m in frame.computeMetrics()) {
      for (var d = phase * period; d < m.length; d += period) {
        dashes.addPath(m.extractPath(d, math.min(d + dash, m.length)), Offset.zero);
      }
    }
    return dashes;
  }

  /// Basılı indirim: önce vurgu renginde hafif kaymış baskı, üstüne ana mürekkep.
  void _printText(Canvas canvas, DealGeo g) {
    final pr = printed;
    if (pr == null) return;
    final fs = pr.ink.height;
    canvas
      ..save()
      ..translate(g.w * layout.printAt.dx, g.h * layout.printAt.dy)
      ..rotate(-.06);
    final at = Offset(-pr.ink.width / 2, -fs / 2);
    pr.shadow.paint(canvas, at + Offset(fs * .035, fs * .04));
    pr.ink.paint(canvas, at);
    canvas.restore();
  }

  /// Çıkartmanın çevresinde dönen kesik "mühür" halkası.
  void _sealRing(Canvas canvas, DealGeo g, double v) {
    final rect = Rect.fromCircle(center: g.c, radius: g.r + 7 * g.k);
    final paint = _stroke(scheme.fx.withValues(alpha: scheme.light ? .3 : .7), 2 * g.k);
    const n = 28;
    for (var i = 0; i < n; i += 2) {
      canvas.drawArc(rect, _tau * v + i * _tau / n, _tau / n * .9, false, paint);
    }
  }

  void _shine(Canvas canvas, DealGeo g, double v) {
    final q = _fr(v);
    if (q > .2) return;
    final x = ui.lerpDouble(-.35 * g.w, 1.35 * g.w, q / .2)!;
    final d = const Offset(1, .55) / const Offset(1, .55).distance;
    final c = Offset(x, g.h / 2);
    final band = g.w * .1;
    canvas.drawRect(
      Offset.zero & g.size,
      Paint()
        ..shader = ui.Gradient.linear(
          c - d * band,
          c + d * band,
          [scheme.paper.withValues(alpha: 0), scheme.paper.withValues(alpha: .32), scheme.paper.withValues(alpha: 0)],
          const [0, .5, 1],
        ),
    );
  }

  // ---- Efektler ----

  void _back(Canvas canvas, DealGeo g, double v) {
    switch (fx) {
      case DealFx.road:
        _road(canvas, g, v);
      case DealFx.steam:
        _steam(canvas, g, v);
      case DealFx.pages:
        _pages(canvas, g, v);
      case DealFx.orbit:
        _orbit(canvas, g, v, front: false);
      case DealFx.bounce:
        _bounceGround(canvas, g, v);
      case DealFx.ripple:
        _ripple(canvas, g, v);
      case DealFx.pulse:
        _ecg(canvas, g, v);
      case DealFx.rise:
        _tags(canvas, g, v);
      case DealFx.flight:
        _route(canvas, g, v);
      case DealFx.confetti || DealFx.sparkle:
        break;
    }
  }

  void _front(Canvas canvas, DealGeo g, double v) {
    switch (fx) {
      case DealFx.confetti:
        _confetti(canvas, g, v);
      case DealFx.sparkle:
        _sparkles(canvas, g, v);
      case DealFx.orbit:
        _orbit(canvas, g, v, front: true);
      case DealFx.flight:
        _plane(canvas, g, v);
      default:
        break;
    }
  }

  /// Çıkartmanın altında kayan yol çizgileri (solda söner; kart ayırıcısına benzemesin) + hız çizgileri.
  void _road(Canvas canvas, DealGeo g, double v) {
    final s = g.s;
    final y = math.min(g.c.dy + g.r + 8 * s, g.h - 5 * s);
    final dash = 12 * s, period = 22 * s;
    final from = math.max(0.0, g.c.dx - g.r * 4.5);
    final c = scheme.fx;
    final paint = _stroke(c, 3 * s)
      ..shader = ui.Gradient.linear(Offset(from, y), Offset(g.c.dx - g.r * .5, y), [c.withValues(alpha: 0), c]);
    for (var x = from - _fr(v * 8) * period; x < g.w; x += period) {
      canvas.drawLine(Offset(x, y), Offset(x + dash, y), paint);
    }
    for (var i = 0; i < 3; i++) {
      final q = _fr(v * 6 + i / 3);
      final yy = g.c.dy + (i - 1) * g.r * .45;
      final x1 = g.c.dx - g.r - 8 * s - q * 40 * s;
      canvas.drawLine(Offset(x1, yy), Offset(x1 - 22 * s * (1 - q), yy), _stroke(scheme.fx.withValues(alpha: (1 - q) * .9), 2.6 * s));
    }
  }

  /// Çıkartmanın üstünden kıvrılarak yükselen üç buhar.
  void _steam(Canvas canvas, DealGeo g, double v) {
    final s = g.k;
    for (var i = 0; i < 3; i++) {
      final q = _fr(v * 2 + i / 3);
      final x0 = g.c.dx + (i - 1) * g.r * .42;
      final y0 = g.c.dy - g.r * .8 - q * g.r * 1.1;
      final len = g.r * .8;
      final path = Path();
      for (var j = 0; j <= 10; j++) {
        final k = j / 10;
        final pt = Offset(x0 + math.sin(k * _tau + _tau * v * 3 + i) * 4 * s, y0 - k * len);
        j == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
      }
      final a = (q < .2 ? q / .2 : (1 - q) / .8) * (scheme.light ? .9 : 1);
      canvas.drawPath(path, _stroke(scheme.fx.withValues(alpha: scheme.fx.a * a), 3.2 * g.kMin));
    }
  }

  /// Kitabın kenarından çıkıp yukarı savrulan sayfalar.
  void _pages(Canvas canvas, DealGeo g, double v) {
    final s = g.kMin;
    for (var i = 0; i < 3; i++) {
      final q = _fr(v * 2 + i / 3);
      final dir = i.isEven ? -1.0 : 1.0;
      final o = Offset(g.c.dx + dir * (g.r * .7 + q * g.r * 1.3), g.c.dy - g.r * .45 - q * g.r * 1.5 + math.sin(_tau * q) * 5 * s);
      final a = q < .12 ? q / .12 : (q > .7 ? (1 - q) / .3 : 1.0);
      canvas
        ..save()
        ..translate(o.dx, o.dy)
        ..rotate(dir * (q * 1.6 + .25));
      final page = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 17 * s, height: 21 * s), Radius.circular(2.5 * s));
      canvas
        ..drawRRect(page.shift(Offset(1.5 * s, 2 * s)), Paint()..color = scheme.ink.withValues(alpha: .14 * a))
        ..drawRRect(page, Paint()..color = scheme.paper.withValues(alpha: a))
        ..drawRRect(page, _stroke(scheme.ink.withValues(alpha: .55 * a), 1.5 * s));
      for (var l = 0; l < 3; l++) {
        final ly = (-4.5 + l * 4.5) * s;
        canvas.drawLine(Offset(-4.5 * s, ly), Offset((l == 2 ? 1.5 : 4.5) * s, ly), _stroke(scheme.a1.withValues(alpha: a), 1.6 * s));
      }
      canvas.restore();
    }
  }

  /// Atom yörüngeleri: halkanın arka yarısı çıkartmanın arkasında, ön yarısı önünde; elektronlar derinliğe göre.
  void _orbit(Canvas canvas, DealGeo g, double v, {required bool front}) {
    final s = g.kMin;
    for (var i = 0; i < 2; i++) {
      final rx = g.r * 1.7, ry = g.r * .6;
      canvas
        ..save()
        ..translate(g.c.dx, g.c.dy)
        ..rotate(i == 0 ? -.45 : .5);
      final rect = Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2);
      canvas.drawArc(rect, front ? 0 : math.pi, math.pi, false, _stroke(scheme.fx.withValues(alpha: scheme.fx.a * .8), 2 * s));
      final th = _tau * (v * (i + 1) + i * .37);
      if ((math.sin(th) > 0) == front) {
        final e = Offset(math.cos(th) * rx, math.sin(th) * ry);
        final color = i == 0 ? scheme.a1 : scheme.confetti.first;
        canvas
          ..drawCircle(e, 7 * s, Paint()..color = color.withValues(alpha: .3))
          ..drawCircle(e, 4.2 * s, Paint()..color = color);
      }
      canvas.restore();
    }
  }

  /// Zıplayan topun gölgesi ve yere değince kalkan toz.
  void _bounceGround(Canvas canvas, DealGeo g, double v) {
    final s = g.kMin;
    final b = math.sin(math.pi * 4 * v).abs();
    final ground = g.c.dy + g.r + 4 * s;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(g.c.dx, ground), width: g.r * 2 * (1 - b * .45), height: 7 * s),
      Paint()..color = scheme.ink.withValues(alpha: .22 * (1 - b * .5)),
    );
    final local = _fr(v * 4);
    if (local < .22) {
      final q = local / .22;
      for (final side in const [-1.0, 1.0]) {
        canvas.drawCircle(
          Offset(g.c.dx + side * (g.r * .6 + q * g.r * .6), ground - q * 5 * s),
          (2.5 + q * 3) * s,
          Paint()..color = scheme.fx.withValues(alpha: scheme.fx.a * (1 - q) * .8),
        );
      }
    }
  }

  /// Telefondan yayılan sinyal halkaları.
  void _ripple(Canvas canvas, DealGeo g, double v) {
    for (var i = 0; i < 3; i++) {
      final q = _fr(v * 2 + i / 3);
      final a = math.pow(1 - q, 1.4).toDouble();
      canvas.drawCircle(g.c, g.r * (1.05 + q * 1.5), _stroke(scheme.fx.withValues(alpha: scheme.fx.a * a), (2.8 - q * 1.4) * g.kMin));
    }
  }

  /// Sahne boyunca kayan EKG çizgisi (kenarlarda söner).
  void _ecg(Canvas canvas, DealGeo g, double v) {
    final s = g.s, y = g.c.dy, per = 110 * s;
    final path = Path()..moveTo(-per * 2, y);
    for (var x0 = -_fr(v * 3) * per - per; x0 < g.w + per; x0 += per) {
      for (final (px, py) in const [(.35, 0.0), (.42, -4.0), (.48, 0.0), (.53, 7.0), (.58, -26.0), (.64, 12.0), (.70, 0.0), (1.0, 0.0)]) {
        path.lineTo(x0 + per * px, y + py * s);
      }
    }
    final c = scheme.fx;
    canvas.drawPath(
      path,
      _stroke(c, 2.6 * s)
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(g.w, 0),
          [c.withValues(alpha: 0), c, c, c.withValues(alpha: 0)],
          const [0, .18, .82, 1],
        ),
    );
  }

  /// Aşağıdan süzülerek yükselen fiyat etiketleri.
  void _tags(Canvas canvas, DealGeo g, double v) {
    final s = g.s;
    final colors = scheme.sprinkles;
    final n = (g.w / 55).round().clamp(5, 9);
    for (var i = 0; i < n; i++) {
      final r = _rnd[i];
      final k = r[1] < .5 ? 1 : 2;
      final q = _fr(r[2] + v * k);
      final o = Offset(r[0] * g.w + math.sin(_tau * (q + r[2])) * 8 * s, g.h + 14 * s - q * (g.h + 28 * s));
      final a = q < .12 ? q / .12 : (q > .85 ? (1 - q) / .15 : 1.0);
      final tag = Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(-5, -5.5)
        ..lineTo(9, -5.5)
        ..lineTo(9, 5.5)
        ..lineTo(-5, 5.5)
        ..lineTo(-10, 0)
        ..close()
        ..addOval(Rect.fromCircle(center: const Offset(-4.5, 0), radius: 1.8));
      canvas
        ..save()
        ..translate(o.dx, o.dy)
        ..rotate(math.sin(_tau * (q * 2 + r[3])) * .35)
        ..scale(s * (.8 + r[3] * .5));
      canvas.drawPath(tag, Paint()..color = colors[i % colors.length].withValues(alpha: .9 * a));
      canvas.restore();
    }
  }

  /// Uçuş rotası: kesik çizgi, uçağın geçtiği yere kadar çizilir; varışta söner.
  void _route(Canvas canvas, DealGeo g, double v) {
    final (progress, fade) = _trip(v);
    final paint = _stroke(scheme.fx.withValues(alpha: scheme.fx.a * fade), 2.2 * g.s);
    const n = 44;
    for (var i = 0; i < n; i += 2) {
      final u0 = i / n, u1 = (i + 1) / n;
      if (u0 > progress) break;
      canvas.drawLine(_bez(g, u0), _bez(g, math.min(u1, progress)), paint);
    }
  }

  void _plane(Canvas canvas, DealGeo g, double v) {
    final (progress, fade) = _trip(v);
    if (fade <= 0) return;
    final s = g.s;
    final pos = _bez(g, progress);
    final dir = _bez(g, math.min(1, progress + .01)) - _bez(g, math.max(0, progress - .01));
    final plane = Path()
      ..moveTo(9 * s, 0)
      ..lineTo(-6 * s, -6 * s)
      ..lineTo(-3 * s, 0)
      ..lineTo(-6 * s, 6 * s)
      ..close();
    canvas
      ..save()
      ..translate(pos.dx, pos.dy)
      ..rotate(math.atan2(dir.dy, dir.dx));
    canvas
      ..drawPath(plane, Paint()..color = scheme.paper.withValues(alpha: fade))
      ..drawPath(plane, _stroke(scheme.ink.withValues(alpha: .55 * fade), 1.2 * s))
      ..restore();
  }

  /// Uçuş evresi: döngünün %80'inde uçar, kalanında rota söner.
  (double, double) _trip(double v) {
    final q = _fr(v);
    if (q < .8) return (Curves.easeInOut.transform(q / .8), 1);
    return (1, 1 - (q - .8) / .2);
  }

  Offset _bez(DealGeo g, double u) {
    final p0 = Offset(g.w * .04, g.h * .9);
    final p2 = Offset(g.c.dx - g.r * .15, g.c.dy - g.r * 1.05);
    final p1 = Offset((p0.dx + p2.dx) / 2, -g.h * .15);
    final m = 1 - u;
    return p0 * (m * m) + p1 * (2 * m * u) + p2 * (u * u);
  }

  /// Dönerek, sallanarak düşen konfeti.
  void _confetti(Canvas canvas, DealGeo g, double v) {
    final s = g.s;
    final colors = scheme.sprinkles;
    final n = (g.w / 22).round().clamp(10, 22);
    for (var i = 0; i < n; i++) {
      final r = _rnd[i];
      final k = 1 + i % 2;
      final q = _fr(r[1] + v * k);
      final o = Offset(r[0] * g.w + math.sin(_tau * (q * 2 + r[1])) * 10 * s, -10 * s + q * (g.h + 20 * s));
      final paint = Paint()..color = colors[i % colors.length];
      canvas
        ..save()
        ..translate(o.dx, o.dy)
        ..rotate(_tau * (v * k * 2 + r[2]));
      if (i % 3 == 0) {
        canvas.drawCircle(Offset.zero, 2.6 * s, paint);
      } else {
        final flip = math.cos(_tau * (v * k * 3 + r[3])).abs();
        canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: 8 * s, height: 4.5 * s * (.25 + .75 * flip)), paint);
      }
      canvas.restore();
    }
  }

  /// Sahneye serpilmiş, sırayla parlayan dört köşeli yıldızlar + çıkartmanın çevresinde dönen üç yıldız.
  void _sparkles(Canvas canvas, DealGeo g, double v) {
    final s = g.s;
    final colors = scheme.sprinkles;
    final n = (g.w / 50).round().clamp(5, 9);
    for (var i = 0; i < n; i++) {
      final r = _rnd[i];
      final m = math.pow(math.max(0, math.sin(_tau * (v * (1 + i % 2) + r[2]))), 2).toDouble();
      if (m < .02) continue;
      final o = Offset(r[0] * g.w, (.1 + r[1] * .8) * g.h);
      // Çıkartmanın üstüne düşeni atla.
      if ((o - g.c).distance < g.r * 1.2) continue;
      _star(canvas, o, (5 + r[3] * 6) * s * m, m * .6, colors[(i + 1) % colors.length]);
    }
    for (var i = 0; i < 3; i++) {
      final a = _tau * (v + i / 3);
      final o = g.c + Offset(math.cos(a), math.sin(a)) * g.r * 1.38;
      final m = .55 + .45 * math.sin(_tau * (v * 3 + i / 3));
      _star(canvas, o, 4.5 * g.kMin * m, a, i == 0 ? scheme.a1 : colors[i % colors.length]);
    }
  }

  void _star(Canvas canvas, Offset o, double size, double rot, Color color) {
    final star = Path()
      ..moveTo(0, -size)
      ..quadraticBezierTo(0, 0, size, 0)
      ..quadraticBezierTo(0, 0, 0, size)
      ..quadraticBezierTo(0, 0, -size, 0)
      ..quadraticBezierTo(0, 0, 0, -size)
      ..close();
    canvas
      ..save()
      ..translate(o.dx, o.dy)
      ..rotate(rot)
      ..drawPath(star, Paint()..color = color)
      ..restore();
  }

  @override
  bool shouldRepaint(DealArtPainter old) =>
      old.scheme != scheme || old.fx != fx || old.layout != layout || old.seed != seed || old.printed != printed || old.front != front;
}
