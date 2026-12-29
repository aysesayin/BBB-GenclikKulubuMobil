// Marka görsellerini kurum logosundan üretir: uygulama simgesi kaynakları, açılış ekranı rozeti, Google Play mağaza
// simgesi (512) ve öne çıkan görsel (1024×500). Kaynak: assets/branding/kaynak/ (isaret.png: logo_isaret_1024.jpg'den
// tool/branding/logo_ayikla.py ayıklar; zemin düz nane, brand_sources.dart). Play simgesi yazılı logodur (yazili.png:
// logo_yazili_1024.jpg'den tool/branding/yazili_ayikla.py ayıklar).
//
//   flutter test tool/branding/render_branding_test.dart
//   flutter test tool/branding/render_app_icons_test.dart
//   dart run flutter_launcher_icons
//   dart run flutter_native_splash:create
//
// Bu dosya `test/` dışında olduğu için `flutter test` (CI) bunu çalıştırmaz; yalnız elle çağrılır.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'brand_sources.dart';

// Öne çıkan görseldeki yazı renkleri (AppPalette logoA / logoB).
const _green = Color(0xFF8CC63F);
const _teal = Color(0xFF005860); // koyu turkuaz
const _cream = Color(0xFFFAF8F3); // bg
const _mut = Color(0xFF64626D); // mut
const _dir = 'assets/branding';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('marka görsellerini üret', () async {
    await _loadFonts();
    final src = await BrandSources.load();

    // iOS + eski Android: düz zeminde işaret (App Store simgesi saydamlık kabul etmez).
    await _png('app_icon.png', 1024, 1024, opaque: true, (c) => src.drawIcon(c, 1024));

    // Android 8+ uyarlanabilir simge: 108 dp tuval, ortadaki 72 dp (2/3) görünür. Zemin taşma payıyla, işaret güvenli
    // dairede (66 dp) kalacak kadar küçültülmüş.
    await _png('app_icon_background.png', 1024, 1024, opaque: true, (c) => src.drawWideBackground(c, 1024));
    await _png('app_icon_foreground.png', 1024, 1024, (c) => src.drawAdaptiveMark(c, 1024));

    // Açılış ekranı: yuvarlatılmış kare rozet (4x yoğunluk → 150 dp).
    await _png('splash_logo.png', 600, 600, (c) => _badge(c, src, const Rect.fromLTWH(0, 0, 600, 600)));

    // Google Play mağaza girişi: yüksek çözünürlüklü simge (512×512; köşeleri Play yuvarlar). Mağazada yazılı logo
    // görünür (kaynak/yazili.png, simgeyle aynı düz zeminde); telefondaki uygulama simgesi yazısız işarettir.
    final wordmark = await _decode('$_dir/kaynak/yazili.png');
    await _png('play_icon_512.png', 512, 512, (c) {
      final src = Rect.fromLTWH(0, 0, wordmark.width.toDouble(), wordmark.height.toDouble());
      c.drawRect(const Rect.fromLTWH(0, 0, 512, 512), Paint()..color = brandBackground);
      c.drawImageRect(wordmark, src, const Rect.fromLTWH(0, 0, 512, 512), Paint()..filterQuality = FilterQuality.high);
    });
    wordmark.dispose();

    // Google Play öne çıkan görsel (1024×500, saydamlıksız): rozet + uygulama içi logodaki yazı (brandCity / brandClub).
    await _png('play_feature_graphic.png', 1024, 500, opaque: true, (c) {
      c.drawRect(const Rect.fromLTWH(0, 0, 1024, 500), Paint()..color = _cream);
      _badge(c, src, const Rect.fromLTWH(84, 100, 300, 300));
      const left = 432.0, maxWidth = 1024 - left - 64;
      final city = _text('Bursa Büyükşehir', 66, 'Caveat', FontWeight.w700, _green, maxWidth);
      final club = _text('GENÇLİK KULÜBÜ', 80, 'Baloo2', FontWeight.w800, _teal, maxWidth, spacing: 1);
      final tag = _text('Havuz · Spor okulu · Etkinlik', 30, 'Nunito', FontWeight.w700, _mut, maxWidth);
      var y = 250 - (city.height + club.height + tag.height + 24) / 2;
      city.paint(c, Offset(left, y));
      y += city.height + 4;
      club.paint(c, Offset(left, y));
      y += club.height + 20;
      tag.paint(c, Offset(left, y));
    });

    src.dispose();
  });
}

void _badge(Canvas c, BrandSources src, Rect r) {
  c
    ..save()
    ..clipRRect(RRect.fromRectAndRadius(r, Radius.circular(r.width * .2237)))
    ..translate(r.left, r.top);
  src.drawIcon(c, r.width);
  c.restore();
}

Future<void> _loadFonts() async {
  Future<ByteData> file(String name) async => ByteData.sublistView(File('assets/fonts/$name').readAsBytesSync());
  await (FontLoader('Caveat')..addFont(file('Caveat-700.ttf'))).load();
  await (FontLoader('Baloo2')..addFont(file('Baloo2-800.ttf'))).load();
  await (FontLoader('Nunito')..addFont(file('Nunito-700.ttf'))).load();
}

Future<ui.Image> _decode(String path) async {
  final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync());
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

/// Tek satır yazı; [maxWidth]'e sığmazsa punto küçültülür.
TextPainter _text(
  String text,
  double size,
  String family,
  FontWeight weight,
  Color color,
  double maxWidth, {
  double spacing = 0,
}) {
  TextPainter layout(double fontSize) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: family,
        fontSize: fontSize,
        fontWeight: weight,
        color: color,
        height: 1,
        letterSpacing: spacing,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final first = layout(size);
  return first.width <= maxWidth ? first : layout(size * maxWidth / first.width);
}

Future<void> _png(String name, int width, int height, void Function(Canvas c) paint, {bool opaque = false}) async {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder));
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  var bytes = data!.buffer.asUint8List();
  // Mağaza simgeleri ve Play öne çıkan görseli saydamlık kanalı kabul etmez: 24 bit PNG'ye çevrilir.
  if (opaque) bytes = img.encodePng(img.decodePng(bytes)!.convert(numChannels: 3));
  File('$_dir/$name').writeAsBytesSync(bytes);
}
