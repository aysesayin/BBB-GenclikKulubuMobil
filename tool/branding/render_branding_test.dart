// Marka görsellerini assets/branding/logo_mark.svg'den üretir: uygulama simgesi kaynakları, açılış ekranı rozeti,
// Google Play mağaza simgesi (512) ve öne çıkan görsel (1024×500).
//
//   flutter test tool/branding/render_branding_test.dart
//   dart run flutter_launcher_icons
//   dart run flutter_native_splash:create
//
// Kurum logosu gelirse: logo_mark.svg'yi değiştirip üç komutu sırayla çalıştırın. Bu dosya `test/` dışında
// olduğu için `flutter test` (CI) bunu çalıştırmaz; yalnız elle çağrılır.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

// AppPalette (açık tema) renkleri.
const _brand = Color(0xFF2BB3C0); // primary — simge zemini (flutter_launcher_icons.yaml ile aynı)
const _green = Color(0xFF8CC63F); // logoA
const _cream = Color(0xFFFAF8F3); // bg
const _mut = Color(0xFF64626D); // mut
const _dir = 'assets/branding';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('marka görsellerini üret', () async {
    await _loadFonts();
    final mark = await vg.loadPicture(SvgStringLoader(File('$_dir/logo_mark.svg').readAsStringSync()), null);
    // viewBox = görünen kare + her yanda 1/6 taşma payı (bkz. logo_mark.svg).
    final side = mark.size.width;
    final visible = side * 2 / 3;
    void art(Canvas c, Rect r) {
      final s = r.width / visible;
      _draw(c, mark.picture, scale: s, dx: r.left - side / 6 * s, dy: r.top - side / 6 * s);
    }

    void square(Canvas c, double size) {
      final r = Rect.fromLTWH(0, 0, size, size);
      c.drawRect(r, Paint()..color = _brand);
      art(c, r);
    }

    void badge(Canvas c, Rect r) {
      final shape = RRect.fromRectAndRadius(r, Radius.circular(r.width * .2237));
      c
        ..save()
        ..clipRRect(shape)
        ..drawRRect(shape, Paint()..color = _brand);
      art(c, r);
      c.restore();
    }

    // iOS + eski Android: tam kare, zeminli (App Store simgesi saydamlık kabul etmez).
    await _png('app_icon.png', 1024, 1024, (c) => square(c, 1024));

    // Android 8+ uyarlanabilir simge ön katmanı: 108 dp tuvalin ortadaki 72 dp'si (2/3) görünür → viewBox'ın tamamı.
    await _png('app_icon_foreground.png', 1024, 1024, (c) => _draw(c, mark.picture, scale: 1024 / side));

    // Açılış ekranı: yuvarlatılmış kare rozet (4x yoğunluk → 150 dp).
    await _png('splash_logo.png', 600, 600, (c) => badge(c, const Rect.fromLTWH(0, 0, 600, 600)));

    // Google Play mağaza girişi: yüksek çözünürlüklü simge (512×512; köşeleri Play yuvarlar).
    await _png('play_icon_512.png', 512, 512, (c) => square(c, 512));

    // Google Play öne çıkan görsel (1024×500, saydamlıksız): rozet + uygulama içi logodaki yazı (brandCity / brandClub).
    await _png('play_feature_graphic.png', 1024, 500, opaque: true, (c) {
      c.drawRect(const Rect.fromLTWH(0, 0, 1024, 500), Paint()..color = _cream);
      badge(c, const Rect.fromLTWH(84, 100, 300, 300));
      const left = 432.0, maxWidth = 1024 - left - 64;
      final city = _text('Bursa Büyükşehir', 66, 'Caveat', FontWeight.w700, _green, maxWidth);
      final club = _text('GENÇLİK KULÜBÜ', 80, 'Baloo2', FontWeight.w800, _brand, maxWidth, spacing: 1);
      final tag = _text('Havuz · Spor okulu · Etkinlik', 30, 'Nunito', FontWeight.w700, _mut, maxWidth);
      var y = 250 - (city.height + club.height + tag.height + 24) / 2;
      city.paint(c, Offset(left, y));
      y += city.height + 4;
      club.paint(c, Offset(left, y));
      y += club.height + 20;
      tag.paint(c, Offset(left, y));
    });

    mark.picture.dispose();
  });
}

Future<void> _loadFonts() async {
  Future<ByteData> file(String name) async => ByteData.sublistView(File('assets/fonts/$name').readAsBytesSync());
  await (FontLoader('Caveat')..addFont(file('Caveat-700.ttf'))).load();
  await (FontLoader('Baloo2')..addFont(file('Baloo2-800.ttf'))).load();
  await (FontLoader('Nunito')..addFont(file('Nunito-700.ttf'))).load();
}

/// Tek satır yazı; [maxWidth]'e sığmazsa punto küçültülür.
TextPainter _text(String text, double size, String family, FontWeight weight, Color color, double maxWidth, {double spacing = 0}) {
  TextPainter layout(double fontSize) => TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(fontFamily: family, fontSize: fontSize, fontWeight: weight, color: color, height: 1, letterSpacing: spacing),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
  final first = layout(size);
  return first.width <= maxWidth ? first : layout(size * maxWidth / first.width);
}

void _draw(Canvas c, ui.Picture picture, {required double scale, double dx = 0, double dy = 0}) {
  c
    ..save()
    ..translate(dx, dy)
    ..scale(scale)
    ..drawPicture(picture)
    ..restore();
}

Future<void> _png(String name, int width, int height, void Function(Canvas c) paint, {bool opaque = false}) async {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder));
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  var bytes = data!.buffer.asUint8List();
  // Play öne çıkan görseli saydamlık kanalı kabul etmez: 24 bit PNG'ye çevrilir.
  if (opaque) bytes = img.encodePng(img.decodePng(bytes)!.convert(numChannels: 3));
  File('$_dir/$name').writeAsBytesSync(bytes);
}
