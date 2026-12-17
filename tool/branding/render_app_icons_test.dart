// Dönem ikonlarını (uygulama ikonu seçenekleri) assets/branding/logo_mark.svg'den üretir: Kış, Milli günler,
// Dini günler, Kutlama. Panel › Site içeriği › Tema › Uygulama ikonu ya da Ayarlar › Görünüm'de seçilir
// (AppIconController). Varsayılan ikon render_branding_test.dart + flutter_launcher_icons ile üretilir.
//
//   flutter test tool/branding/render_app_icons_test.dart
//
// Yazılanlar (her dönem için):
// - Android: drawable-*/ic_launcher_<kod>_foreground.png (uyarlanabilir simgenin ön katmanı),
//   mipmap-anydpi-v26/ic_launcher_<kod>.xml, values/app_icon_colors.xml (zemin).
// - iOS: Assets.xcassets/AppIcon-<Kod>.appiconset (tek 1024 görsel; Xcode boyutları kendisi üretir).
// - Uygulama içi seçici: assets/images/app_icons/<kod>.png (varsayılan dahil, 144 px).
// - build/app_icons_preview.png: hepsi yan yana, iOS köşeli kare ve Android daire maskesiyle (göz kontrolü için).
//
// Süsler uyarlanabilir simgenin güvenli dairesinde kalır (görünen 72 dp'nin ortadaki 66 dp'si): maskesi daire olan
// telefonlarda kesilmez. Bu dosya `test/` dışında olduğu için CI çalıştırmaz.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

const _brand = Color(0xFF2BB3C0);
const _brandMountain = Color(0xFF22A2AE);
const _res = 'android/app/src/main/res';
const _ios = 'ios/Runner/Assets.xcassets';
const _thumbs = 'assets/images/app_icons';

/// Görünen kare 0..1024 (logo_mark.svg koordinatları); taşma payı her yanda 256.
const _center = Offset(512, 512);

/// Güvenli daire yarıçapı: 66 dp / 72 dp × 512.
const _safe = 66 / 72 * 512;

class _Variant {
  const _Variant(this.code, this.bg, this.mountain, {this.front});

  /// Kaynak adlarındaki kod (ic_launcher_<code>, AppIcon-<Code>); varsayılanda boş.
  final String code;
  final Color bg;
  final Color mountain;

  /// Figürün önüne (bere, ay-yıldız, hilal, balon, kar tanesi).
  final void Function(Canvas c)? front;

  String get iosName => 'AppIcon-${code[0].toUpperCase()}${code.substring(1)}';
}

final _variants = [
  const _Variant('', _brand, _brandMountain),
  const _Variant('kis', Color(0xFF3577D4), Color(0xFF2A66BD), front: _winterFront),
  const _Variant('milli', Color(0xFFE30A17), Color(0xFFC40812), front: _nationalFront),
  const _Variant('dini', Color(0xFF243B87), Color(0xFF1C3070), front: _religiousFront),
  const _Variant('kutlama', Color(0xFF7B4FD6), Color(0xFF6A40C2), front: _celebrationFront),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('dönem ikonlarını üret', () async {
    final svg = File('assets/branding/logo_mark.svg').readAsStringSync();
    // Dağ ve figür ayrı çizilir: dağ dönemin renginde.
    final lines = svg.split('\n');
    final mountainLine = lines.firstWhere((l) => l.contains('fill="#22A2AE"'));
    final head = lines.firstWhere((l) => l.trimLeft().startsWith('<svg'));
    final figure = lines.where((l) => l.contains('<circle') || l.contains('stroke="#FFFFFF"')).join('\n');
    final figurePic = await _load('$head\n$figure\n</svg>');

    Directory(_thumbs).createSync(recursive: true);
    final previews = <ui.Image>[];
    for (final v in _variants) {
      final hex = '#${(v.mountain.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
      final mountainPic = await _load('$head\n${mountainLine.replaceFirst('#22A2AE', hex)}\n</svg>');
      final side = figurePic.size.width; // 1536: viewBox, görünen 1024

      // Ön katman: taşma payı dahil tüm viewBox, zeminsiz.
      void foreground(Canvas c, double size) {
        final s = size / side;
        c
          ..save()
          ..scale(s)
          ..translate(256, 256);
        _drawPic(c, mountainPic.picture, side);
        _drawPic(c, figurePic.picture, side);
        v.front?.call(c);
        c.restore();
      }

      // Tam simge: görünen kare (0..1024), zeminli.
      void full(Canvas c, double size) {
        c.drawRect(Rect.fromLTWH(0, 0, size, size), Paint()..color = v.bg);
        final s = size / 1024;
        c
          ..save()
          ..scale(s)
          ..translate(-256, -256);
        foreground(c, side);
        c.restore();
      }

      if (v.code.isNotEmpty) {
        // Ön katman 108 dp; en düşük Android 8 (minSdk 26) olduğundan kare (eski tip) simge gerekmez.
        const densities = {'mdpi': 108, 'hdpi': 162, 'xhdpi': 216, 'xxhdpi': 324, 'xxxhdpi': 432};
        for (final MapEntry(key: d, value: px) in densities.entries) {
          await _png('$_res/drawable-$d/ic_launcher_${v.code}_foreground.png', px, (c) => foreground(c, px.toDouble()));
        }
        File('$_res/mipmap-anydpi-v26/ic_launcher_${v.code}.xml').writeAsStringSync(_adaptiveXml(v.code));
        final dir = Directory('$_ios/${v.iosName}.appiconset')..createSync(recursive: true);
        await _png('${dir.path}/Icon-1024.png', 1024, (c) => full(c, 1024), opaque: true);
        File('${dir.path}/Contents.json').writeAsStringSync(_iosContents);
      }
      await _png('$_thumbs/${v.code.isEmpty ? 'varsayilan' : v.code}.png', 144, (c) => full(c, 144));
      previews.add(await _image(512, (c) => full(c, 512)));
      mountainPic.picture.dispose();
    }
    File('$_res/values/app_icon_colors.xml').writeAsStringSync(_colorsXml());
    figurePic.picture.dispose();

    // Önizleme: üst sıra iOS (köşeli kare), alt sıra Android (daire maske + güvenli daire çizgisi yok).
    const cell = 300.0, pad = 40.0;
    await _png('build/app_icons_preview.png', 0, width: (pad + cell) * previews.length + pad, height: cell * 2 + pad * 3,
        (c) {
      c.drawRect(const Rect.fromLTWH(0, 0, 4000, 4000), Paint()..color = const Color(0xFFF2F2F2));
      for (final (i, im) in previews.indexed) {
        final x = pad + i * (cell + pad);
        final src = Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble());
        final top = Rect.fromLTWH(x, pad, cell, cell);
        c
          ..save()
          ..clipRRect(RRect.fromRectAndRadius(top, const Radius.circular(cell * .2237)))
          ..drawImageRect(im, src, top, Paint()..filterQuality = FilterQuality.high)
          ..restore();
        final bottom = Rect.fromLTWH(x, pad * 2 + cell, cell, cell);
        c
          ..save()
          ..clipPath(Path()..addOval(bottom))
          ..drawImageRect(im, src, bottom, Paint()..filterQuality = FilterQuality.high)
          ..restore();
      }
    });
  });

  test('süsler güvenli dairede', () {
    for (final (name, pts) in _decorationBounds) {
      for (final p in pts) {
        expect((p - _center).distance, lessThanOrEqualTo(_safe), reason: '$name $p');
      }
    }
  });
}

// ---------------------------------------------------------------------------------------------------------------
// Süsler (görünen kare koordinatları). Figür: baş (554,274) r98; kollar (330,526)-(498,414)-(638,526)-(750,470);
// bacaklar (498,414)-(442,666)-(582,806), (442,666)-(274,778); çizgi kalınlığı 84.

const _white = Color(0xFFFFFFFF);

/// Uç noktaları güvenli daire testinde denetlenir.
final _decorationBounds = <(String, List<Offset>)>[
  ('kar taneleri', [for (final (o, r) in _flakes) ...[o.translate(-r, 0), o.translate(r, 0), o.translate(0, -r), o.translate(0, r)]]),
  ('ay-yıldız', [const Offset(195 - 70, 285), const Offset(195, 285 - 70), const Offset(195, 285 + 70), const Offset(195 + _starDx + 35, 285)]),
  ('hilal', [const Offset(210 - 92, 270), const Offset(210, 270 - 92), const Offset(210, 270 + 92)]),
  ('dini yıldızlar', [for (final (o, r) in _nightStars) ...[o.translate(-r, 0), o.translate(r, 0), o.translate(0, -r)]]),
  ('balonlar', [const Offset(180 - 56, 262), const Offset(180, 262 - 68), const Offset(292, 196 - 62)]),
  ('konfeti', [for (final (o, _, _) in _confetti) o]),
];

// Kış: başta kırmızı bere, kar taneleri. (Tepelere kar örtüsü denendi: figürün altında kalıp parça parça görünüyor.)

const _flakes = [(Offset(205, 250), 52.0), (Offset(822, 232), 38.0), (Offset(378, 140), 26.0), (Offset(862, 402), 24.0), (Offset(156, 478), 22.0)];

void _winterFront(Canvas c) {
  // Bere: başın üst yarısı, hafif yana yatık; beyaz kenar ve ponpon.
  c
    ..save()
    ..translate(554, 274)
    ..rotate(-12 * math.pi / 180);
  final dome = Path()..addArc(const Rect.fromLTRB(-108, -128, 108, 128), math.pi, math.pi);
  c
    ..drawPath(dome..close(), Paint()..color = const Color(0xFFE63946))
    ..drawRRect(RRect.fromLTRBR(-118, -24, 118, 20, const Radius.circular(22)), Paint()..color = _white)
    ..drawCircle(const Offset(0, -134), 32, Paint()..color = _white)
    ..restore();
  for (final (o, r) in _flakes) {
    _snowflake(c, o, r);
  }
}

void _snowflake(Canvas c, Offset o, double r) {
  final p = Paint()
    ..color = _white
    ..strokeWidth = math.max(5, r * .17)
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;
  for (var i = 0; i < 6; i++) {
    final a = i * math.pi / 3 - math.pi / 2;
    final dir = Offset(math.cos(a), math.sin(a));
    c.drawLine(o, o + dir * r, p);
    final b = o + dir * (r * .58);
    for (final s in const [-1, 1]) {
      final a2 = a + s * math.pi / 4;
      c.drawLine(b, b + Offset(math.cos(a2), math.sin(a2)) * (r * .34), p);
    }
  }
}

// Milli günler: kırmızı zemin, bayraktaki oranlarla beyaz ay-yıldız (G = 280).

const _g = 280.0;
const _starDx = .5625 * _g + .2 * _g + _g / 3 + .125 * _g - .5 * _g; // ayın merkezinden yıldızın merkezine

void _nationalFront(Canvas c) {
  const o = Offset(195, 285);
  final paint = Paint()..color = _white;
  c
    ..drawPath(_crescent(o, .25 * _g, o.translate(.0625 * _g, 0), .2 * _g), paint)
    // Bayrakta yıldızın bir ucu aya bakar.
    ..drawPath(_star(o.translate(_starDx, 0), .125 * _g, rotation: math.pi), paint);
}

// Dini günler: gece mavisi zemin, altın hilal ve yıldızlar.

const _gold = Color(0xFFF7C948);
const _nightStars = [(Offset(392, 150), 20.0), (Offset(836, 214), 28.0), (Offset(882, 372), 16.0), (Offset(704, 136), 14.0)];

void _religiousFront(Canvas c) {
  const o = Offset(210, 270);
  final paint = Paint()..color = _gold;
  c.drawPath(_crescent(o, 92, o.translate(34, -20), 76), paint);
  for (final (p, r) in _nightStars) {
    c.drawPath(_star(p, r, rotation: -math.pi / 2), paint);
  }
}

// Kutlama: mor zemin, iki balon ve konfeti.

const _confetti = [
  (Offset(436, 118), Color(0xFFFFD23F), 20.0),
  (Offset(700, 150), Color(0xFF8CE0E8), -30.0),
  (Offset(800, 240), Color(0xFFFF5C8A), 50.0),
  (Offset(872, 340), Color(0xFFFFD23F), -15.0),
  (Offset(764, 352), Color(0xFF9BE15D), 70.0),
  (Offset(900, 470), Color(0xFF8CE0E8), 25.0),
  (Offset(388, 300), Color(0xFF9BE15D), -40.0),
  (Offset(130, 440), Color(0xFFFFD23F), 35.0),
];

void _celebrationFront(Canvas c) {
  final string = Paint()
    ..color = _white
    ..strokeWidth = 6
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  // İpler önce: balonların altında kalır.
  c
    ..drawPath(Path()..moveTo(180, 334)..quadraticBezierTo(160, 390, 205, 440), string)
    ..drawPath(Path()..moveTo(292, 262)..quadraticBezierTo(318, 330, 262, 400), string);
  _balloon(c, const Offset(180, 262), 56, 68, const Color(0xFFFF5C8A));
  _balloon(c, const Offset(292, 196), 50, 62, const Color(0xFFFFD23F));
  for (final (o, color, deg) in _confetti) {
    c
      ..save()
      ..translate(o.dx, o.dy)
      ..rotate(deg * math.pi / 180)
      ..drawRRect(RRect.fromLTRBR(-16, -7, 16, 7, const Radius.circular(4)), Paint()..color = color)
      ..restore();
  }
}

void _balloon(Canvas c, Offset o, double rx, double ry, Color color) {
  c
    ..drawOval(Rect.fromCenter(center: o, width: rx * 2, height: ry * 2), Paint()..color = color)
    ..drawPath(_poly([o.translate(0, ry - 4), o.translate(-10, ry + 12), o.translate(10, ry + 12)]), Paint()..color = color)
    // Parlama.
    ..drawOval(
      Rect.fromCenter(center: o.translate(-rx * .38, -ry * .4), width: rx * .32, height: ry * .44),
      Paint()..color = const Color(0x66FFFFFF),
    );
}

// ---------------------------------------------------------------------------------------------------------------

Path _poly(List<Offset> pts) => Path()..addPolygon(pts, true);

/// Dış daireden iç dairenin çıkarılmasıyla hilal.
Path _crescent(Offset outer, double r1, Offset inner, double r2) => Path.combine(
      ui.PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: outer, radius: r1)),
      Path()..addOval(Rect.fromCircle(center: inner, radius: r2)),
    );

/// Beş köşeli yıldız; [rotation] ilk ucun açısı.
Path _star(Offset o, double r, {double rotation = -math.pi / 2}) {
  final inner = r * .382;
  return _poly([
    for (var i = 0; i < 10; i++)
      o + Offset(math.cos(rotation + i * math.pi / 5), math.sin(rotation + i * math.pi / 5)) * (i.isEven ? r : inner),
  ]);
}

String _adaptiveXml(String code) => '''
<?xml version="1.0" encoding="utf-8"?>
<!-- tool/branding/render_app_icons_test.dart üretir. -->
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
  <background android:drawable="@color/ic_launcher_${code}_background"/>
  <foreground android:drawable="@drawable/ic_launcher_${code}_foreground"/>
</adaptive-icon>
''';

String _colorsXml() {
  String hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  return '''
<?xml version="1.0" encoding="utf-8"?>
<!-- Dönem ikonlarının uyarlanabilir simge zeminleri. tool/branding/render_app_icons_test.dart üretir. -->
<resources>
${[for (final v in _variants.skip(1)) '    <color name="ic_launcher_${v.code}_background">${hex(v.bg)}</color>'].join('\n')}
</resources>
''';
}

const _iosContents = '''
{
  "images" : [
    {
      "filename" : "Icon-1024.png",
      "idiom" : "universal",
      "platform" : "ios",
      "size" : "1024x1024"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
''';

Future<PictureInfo> _load(String svg) => vg.loadPicture(SvgStringLoader(svg), null);

void _drawPic(Canvas c, ui.Picture picture, double side) {
  // viewBox (-256..1280) → çizim (0..1536): görünen kare koordinatlarına kaydırılmış tuvalde -256'dan başlar.
  c
    ..save()
    ..translate(-256, -256)
    ..drawPicture(picture)
    ..restore();
}

Future<ui.Image> _image(int size, void Function(Canvas c) paint) {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder));
  return recorder.endRecording().toImage(size, size);
}

Future<void> _png(String path, int size, void Function(Canvas c) paint, {bool opaque = false, double? width, double? height}) async {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder));
  final image = await recorder.endRecording().toImage((width ?? size).round(), (height ?? size).round());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  var bytes = data!.buffer.asUint8List();
  // App Store simgesi saydamlık kanalı kabul etmez: 24 bit PNG.
  if (opaque) bytes = img.encodePng(img.decodePng(bytes)!.convert(numChannels: 3));
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes);
}
