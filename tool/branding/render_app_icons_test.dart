// Dönem ikonlarını (uygulama ikonu seçenekleri) kurum logosunun işaretinden üretir: Kış, Milli günler, Dini günler,
// Kutlama. Panel › Site içeriği › Tema › Uygulama ikonu ya da Ayarlar › Görünüm'de seçilir (AppIconController).
// Varsayılan ikon render_branding_test.dart + flutter_launcher_icons ile üretilir; burada yalnız küçük görseli.
//
//   flutter test tool/branding/render_app_icons_test.dart
//   python tool/branding/android_webp.py   (Android PNG'leri → kayıpsız WebP)
//
// Yazılanlar (her dönem için):
// - Android: drawable-*/ic_launcher_<kod>_foreground.png (uyarlanabilir simgenin ön katmanı),
//   mipmap-anydpi-v26/ic_launcher_<kod>.xml, values/app_icon_colors.xml (zemin).
// - iOS: Assets.xcassets/AppIcon-<Kod>.appiconset (tek 1024 görsel; Xcode boyutları kendisi üretir).
// - Uygulama içi seçici: assets/images/app_icons/<kod>.png (varsayılan dahil, 144 px). Panel aynı görselleri
//   gösterir (GK: panel/super-admin/src/bolumler/icerik/tema/uygulama-ikonlari/) — değişince oraya da kopyalanır.
// - Push durum çubuğu simgesi: drawable-*/ic_stat_notification.png (tek renk beyaz işaret, 24 dp).
// - build/app_icons_preview.png: hepsi yan yana, iOS köşeli kare ve Android daire maskesiyle (göz kontrolü için).
//
// İşaret ve süsler uyarlanabilir simgenin güvenli dairesinde kalır (görünen 72 dp'nin ortadaki 66 dp'si): maskesi
// daire olan telefonlarda kesilmez. Bu dosya `test/` dışında olduğu için CI çalıştırmaz.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'brand_sources.dart';

const _res = 'android/app/src/main/res';
const _ios = 'ios/Runner/Assets.xcassets';
const _thumbs = 'assets/images/app_icons';

const _center = Offset(512, 512);

class _Variant {
  const _Variant(this.code, this.bg, {this.front});

  /// Kaynak adlarındaki kod (ic_launcher_<code>, AppIcon-<Code>); varsayılanda boş.
  final String code;
  final Color bg;

  /// İşaretin önüne (bere, ay-yıldız, hilal, balon, kar tanesi).
  final void Function(Canvas c)? front;

  String get iosName => 'AppIcon-${code[0].toUpperCase()}${code.substring(1)}';
}

final _variants = [
  const _Variant('', Color(0xFF005860)), // varsayılan: logonun kendisi (zemin yalnız önizleme için)
  const _Variant('kis', Color(0xFF3577D4), front: _winterFront),
  const _Variant('milli', Color(0xFFE30A17), front: _nationalFront),
  const _Variant('dini', Color(0xFF243B87), front: _religiousFront),
  const _Variant('kutlama', Color(0xFF7B4FD6), front: _celebrationFront),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('dönem ikonlarını üret', () async {
    final src = await BrandSources.load();
    Directory(_thumbs).createSync(recursive: true);
    final previews = <ui.Image>[], androidPreviews = <ui.Image>[];
    for (final v in _variants) {
      // Logo koordinatlarında (0..1024) işaret + süs, zeminsiz.
      void art(Canvas c) {
        src.drawMarkInLogo(c);
        v.front?.call(c);
      }

      // Ön katman: 108 dp tuval (1536 birim), görünen kare ortada.
      void foreground(Canvas c, double size) {
        c
          ..save()
          ..scale(size / 1536)
          ..translate(256, 256);
        art(c);
        c.restore();
      }

      // Tam simge: görünen kare, zeminli.
      void full(Canvas c, double size) {
        if (v.code.isEmpty) return src.drawIcon(c, size);
        c
          ..drawRect(Rect.fromLTWH(0, 0, size, size), Paint()..color = v.bg)
          ..save()
          ..scale(size / logoSide);
        art(c);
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
      // Android'de varsayılan da uyarlanabilir: taşma paylı zemin + küçültülmüş işaret.
      androidPreviews.add(
        v.code.isNotEmpty
            ? previews.last
            : await _image(512, (c) {
                c
                  ..save()
                  ..scale(1.5)
                  ..translate(-512 / 6, -512 / 6);
                src
                  ..drawWideBackground(c, 512)
                  ..drawAdaptiveMark(c, 512);
                c.restore();
              }),
      );
    }
    File('$_res/values/app_icon_colors.xml').writeAsStringSync(_colorsXml());

    // Push durum çubuğu simgesi (24 dp, tek renk): işaret, 24 dp'nin ortadaki 22 dp'sine sığar.
    const statusDensities = {'mdpi': 24, 'hdpi': 36, 'xhdpi': 48, 'xxhdpi': 72, 'xxxhdpi': 96};
    for (final MapEntry(key: d, value: px) in statusDensities.entries) {
      await _png('$_res/drawable-$d/ic_stat_notification.png', px, (c) {
        // İşaret logonun ortasında, kutusu ≈ 706×806: 806 px'lik yüksekliği 24 dp'nin 22 dp'sine sığar.
        final side = px * 22 / 24 / (806 / 1024);
        c
          ..save()
          ..translate((px - side) / 2, (px - side) / 2)
          ..scale(side / logoSide);
        src.drawMarkInLogo(c, scale: 1, color: const Color(0xFFFFFFFF));
        c.restore();
      });
    }

    // Önizleme: üst sıra iOS (köşeli kare), alt sıra Android (daire maske).
    const cell = 300.0, pad = 40.0;
    await _png(
      'build/app_icons_preview.png',
      0,
      width: (pad + cell) * previews.length + pad,
      height: cell * 2 + pad * 3,
      (c) {
        c.drawRect(const Rect.fromLTWH(0, 0, 4000, 4000), Paint()..color = const Color(0xFFF2F2F2));
        for (final (i, im) in previews.indexed) {
          final x = pad + i * (cell + pad);
          final srcRect = Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble());
          final top = Rect.fromLTWH(x, pad, cell, cell);
          c
            ..save()
            ..clipRRect(RRect.fromRectAndRadius(top, const Radius.circular(cell * .2237)))
            ..drawImageRect(im, srcRect, top, Paint()..filterQuality = FilterQuality.high)
            ..restore();
          final bottom = Rect.fromLTWH(x, pad * 2 + cell, cell, cell);
          c
            ..save()
            ..clipPath(Path()..addOval(bottom))
            ..drawImageRect(androidPreviews[i], srcRect, bottom, Paint()..filterQuality = FilterQuality.high)
            ..restore();
        }
      },
    );
    src.dispose();
  });

  test('işaret ve süsler güvenli dairede', () {
    expect(markReach * adaptiveMarkScale, lessThanOrEqualTo(safeRadius), reason: 'işaret');
    for (final (name, pts) in _decorationBounds) {
      for (final p in pts) {
        expect((p - _center).distance, lessThanOrEqualTo(safeRadius), reason: '$name $p');
      }
    }
  });
}

// ---------------------------------------------------------------------------------------------------------------
// Süsler (görünen kare koordinatları, işaret ×0,84 küçültülmüş hâliyle). İşaret: baş (394,486) r62; tik sol kolu
// (220,600)'den alt uca (420,800), oradan sağ üstteki uca (806,173). Boş alanlar: sol üst (y < 400) ve sağ alt
// (x > 640, y > 460).

const _white = Color(0xFFFFFFFF);
const _head = Offset(394, 486);

/// Uç noktaları güvenli daire testinde denetlenir.
final _decorationBounds = <(String, List<Offset>)>[
  (
    'kar taneleri',
    [
      for (final (o, r) in _flakes) ...[o.translate(-r, 0), o.translate(r, 0), o.translate(0, -r), o.translate(0, r)],
    ],
  ),
  (
    'ay-yıldız',
    [
      const Offset(240 - 85, 260),
      const Offset(240, 260 - 85),
      const Offset(240, 260 + 85),
      const Offset(240 + _starDx + 43, 260),
    ],
  ),
  ('hilal', [const Offset(230 - 86, 250), const Offset(230, 250 - 86), const Offset(230, 250 + 86)]),
  (
    'dini yıldızlar',
    [
      for (final (o, r) in _nightStars) ...[o.translate(-r, 0), o.translate(r, 0), o.translate(0, -r)],
    ],
  ),
  ('balonlar', [const Offset(200 - 52, 250), const Offset(200, 250 - 64), const Offset(310, 190 - 58)]),
  ('konfeti', [for (final (o, _, _) in _confetti) o]),
];

// Kış: başta kırmızı bere, kar taneleri.

const _flakes = [
  (Offset(210, 250), 48.0),
  (Offset(520, 170), 28.0),
  (Offset(800, 560), 36.0),
  (Offset(700, 800), 26.0),
  (Offset(880, 700), 20.0),
  (Offset(180, 430), 20.0),
];

void _winterFront(Canvas c) {
  // Bere: başın üst yarısı, hafif yana yatık; beyaz kenar ve ponpon.
  c
    ..save()
    ..translate(_head.dx, _head.dy)
    ..rotate(-12 * math.pi / 180);
  final dome = Path()..addArc(const Rect.fromLTRB(-68, -80, 68, 80), math.pi, math.pi);
  c
    ..drawPath(dome..close(), Paint()..color = const Color(0xFFE63946))
    ..drawRRect(RRect.fromLTRBR(-74, -15, 74, 13, const Radius.circular(14)), Paint()..color = _white)
    ..drawCircle(const Offset(0, -84), 20, Paint()..color = _white)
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

// Milli günler: kırmızı zemin, bayraktaki oranlarla beyaz ay-yıldız (G = 340).

const _g = 340.0;
const _starDx = .5625 * _g + .2 * _g + _g / 3 + .125 * _g - .5 * _g; // ayın merkezinden yıldızın merkezine

void _nationalFront(Canvas c) {
  const o = Offset(240, 260);
  final paint = Paint()..color = _white;
  c
    ..drawPath(_crescent(o, .25 * _g, o.translate(.0625 * _g, 0), .2 * _g), paint)
    // Bayrakta yıldızın bir ucu aya bakar.
    ..drawPath(_star(o.translate(_starDx, 0), .125 * _g, rotation: math.pi), paint);
}

// Dini günler: gece mavisi zemin, altın hilal ve yıldızlar.

const _gold = Color(0xFFF7C948);
const _nightStars = [
  (Offset(470, 160), 20.0),
  (Offset(800, 540), 28.0),
  (Offset(870, 700), 16.0),
  (Offset(700, 820), 18.0),
  (Offset(570, 110), 12.0),
];

void _religiousFront(Canvas c) {
  const o = Offset(230, 250);
  final paint = Paint()..color = _gold;
  c.drawPath(_crescent(o, 86, o.translate(32, -19), 71), paint);
  for (final (p, r) in _nightStars) {
    c.drawPath(_star(p, r, rotation: -math.pi / 2), paint);
  }
}

// Kutlama: mor zemin, iki balon ve konfeti.

const _confetti = [
  (Offset(480, 120), Color(0xFFFFD23F), 20.0),
  (Offset(580, 230), Color(0xFF8CE0E8), -30.0),
  (Offset(820, 500), Color(0xFFFF5C8A), 50.0),
  (Offset(900, 610), Color(0xFFFFD23F), -15.0),
  (Offset(730, 650), Color(0xFF9BE15D), 70.0),
  (Offset(860, 760), Color(0xFF8CE0E8), 25.0),
  (Offset(690, 860), Color(0xFFFF5C8A), -35.0),
  (Offset(480, 330), Color(0xFF9BE15D), -40.0),
  (Offset(150, 500), Color(0xFFFFD23F), 35.0),
];

void _celebrationFront(Canvas c) {
  final string = Paint()
    ..color = _white
    ..strokeWidth = 6
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  // İpler önce: balonların altında kalır.
  c
    ..drawPath(
      Path()
        ..moveTo(200, 326)
        ..quadraticBezierTo(180, 380, 225, 430),
      string,
    )
    ..drawPath(
      Path()
        ..moveTo(310, 260)
        ..quadraticBezierTo(336, 320, 290, 390),
      string,
    );
  _balloon(c, const Offset(200, 250), 52, 64, const Color(0xFFFF5C8A));
  _balloon(c, const Offset(310, 190), 46, 58, const Color(0xFFFFD23F));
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
    ..drawPath(
      _poly([o.translate(0, ry - 4), o.translate(-10, ry + 12), o.translate(10, ry + 12)]),
      Paint()..color = color,
    )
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

String _adaptiveXml(String code) =>
    '''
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

Future<ui.Image> _image(int size, void Function(Canvas c) paint) {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder));
  return recorder.endRecording().toImage(size, size);
}

Future<void> _png(
  String path,
  int size,
  void Function(Canvas c) paint, {
  bool opaque = false,
  double? width,
  double? height,
}) async {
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
