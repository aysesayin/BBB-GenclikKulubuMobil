// Marka görsellerinin ortak kaynağı (render_branding_test.dart + render_app_icons_test.dart): kurum logosundan
// ayıklanan beyaz işaret (tool/branding/logo_ayikla.py) ve düz nane zemin ([brandBackground]).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

const _dir = 'assets/branding/kaynak';

/// Simgenin ve yazılı logonun zemini: tek renk nane (gradyan yerine). Android 12 açılış simgesi zemini ve web tema
/// rengi de bu (flutter_native_splash.yaml, flutter_launcher_icons.yaml).
const brandBackground = Color(0xFF1FA896);

/// Görünen kare 0..1024 (logo koordinatları). Android uyarlanabilir simgesinde bu kare 108 dp tuvalin ortadaki 72 dp'si.
const logoSide = 1024.0;

/// İşaretin logo merkezinden en uzak noktası (tikin ucu), px. logo_ayikla.py yazdırır.
const markReach = 534.0;

/// Güvenli daire yarıçapı (logo koordinatında): 66 dp / 72 dp × 512. Daire maskeli telefonlarda bunun dışı kesilir.
const safeRadius = 66 / 72 * 512;

/// Uyarlanabilir simgede (ve dönem ikonlarında) işaretin küçültülmesi: tik ucu güvenli dairede kalır.
const adaptiveMarkScale = .84;

class BrandSources {
  BrandSources._(this.mark);

  /// Beyaz işaret, saydam zeminli, 1024×1024 (logoyla aynı yerde).
  final ui.Image mark;

  static Future<BrandSources> load() async => BrandSources._(await _decode('$_dir/isaret.png'));

  static final _paint = Paint()..filterQuality = FilterQuality.high;

  /// Logonun kendisi (zemin + işaret), [size] karesine.
  void drawIcon(Canvas c, double size) {
    final dst = Rect.fromLTWH(0, 0, size, size);
    c.drawRect(dst, Paint()..color = brandBackground);
    c.drawImageRect(mark, const Rect.fromLTWH(0, 0, 1024, 1024), dst, _paint);
  }

  /// Uyarlanabilir simge zemini: tüm 108 dp tuval.
  void drawWideBackground(Canvas c, double size) =>
      c.drawRect(Rect.fromLTWH(0, 0, size, size), Paint()..color = brandBackground);

  /// Uyarlanabilir simge ön katmanı: işaret, görünen karenin ortasında [adaptiveMarkScale] oranında.
  void drawAdaptiveMark(Canvas c, double size) {
    c
      ..save()
      ..scale(size / 1536)
      ..translate(256, 256);
    drawMarkInLogo(c);
    c.restore();
  }

  /// Logo koordinatlarında (0..1024) küçültülmüş işaret; dönem süsleri aynı koordinatlarla çizilir.
  void drawMarkInLogo(Canvas c, {double scale = adaptiveMarkScale, Color? color}) {
    final half = logoSide / 2, side = logoSide * scale;
    final dst = Rect.fromLTWH(half - side / 2, half - side / 2, side, side);
    final paint = color == null
        ? _paint
        : (Paint()
            ..filterQuality = FilterQuality.high
            ..colorFilter = ColorFilter.mode(color, BlendMode.srcIn));
    c.drawImageRect(mark, const Rect.fromLTWH(0, 0, 1024, 1024), dst, paint);
  }

  void dispose() => mark.dispose();
}

Future<ui.Image> _decode(String path) async {
  final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync());
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}
