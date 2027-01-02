import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../core/theme/brand_colors.dart';
import '../../data/models/theme/theme_strip.dart';
import 'data/strip_art.dart';

/// Şeridin dört rengi; siteyle aynı kurallarla temanın renklerinden hesaplanır. Açık ve koyu temada aynıdır, bu yüzden
/// değerler `AppPalette`'te değil burada durur (üye kartı renkleri gibi).
@immutable
class StripColors {
  const StripColors(this.ground, this.text, this.body, this.detail);

  factory StripColors.of(ThemeStrip s) {
    final art = StripArt.instance;
    final primary = s.primary ?? art.themeColor(s.code, 'ana') ?? _primary;
    final secondary = s.secondary ?? art.themeColor(s.code, 'ikincil') ?? _secondary;
    final accent = s.accent ?? art.themeColor(s.code, 'vurgu') ?? _accent;
    if (StripArt.isMahyaTheme(s.code)) {
      return StripColors(mix(primary, const Color(0xFF000000), .45), _white, const Color(0xFFFFD76A), const Color(0xFFF2B705));
    }
    if (s.plain) {
      return s.ornament == 'abide'
          ? const StripColors(Color(0xFF1F2A2E), _white, Color(0xFFE8E2D0), Color(0xFF6F8160))
          : const StripColors(Color(0xFF111417), _white, Color(0xFF8FA37C), Color(0xFF6F8160));
    }
    // Ay yıldız her zaman kırmızı zeminde beyazdır (ortak karar 0090).
    if (s.ornament == 'ay-yildiz') {
      return StripColors([primary, secondary].where(_isRed).firstOrNull ?? _flagRed, _white, _white, _white);
    }
    final text = ColorMath.contrast(primary, _ink) >= ColorMath.contrast(primary, _white) ? _ink : _white;
    return ColorMath.contrast(accent, primary) >= 3
        ? StripColors(primary, text, accent, text)
        : StripColors(primary, text, text, mix(text, primary, .35));
  }

  final Color ground, text, body, detail;

  static const _white = Color(0xFFFFFFFF), _ink = Color(0xFF1E1B2E), _flagRed = Color(0xFFE30A17);
  static const _primary = Color(0xFF2BB3C0), _secondary = Color(0xFF8CC63F), _accent = Color(0xFFF5A800);

  static int _channel(Color c, int shift) => c.toARGB32() >> shift & 0xFF;

  static bool _isRed(Color c) {
    final r = _channel(c, 16), g = _channel(c, 8), b = _channel(c, 0);
    return r >= 110 && r > 2.5 * math.max(g, b) && (g - b).abs() < 50;
  }

  /// [a]'ya [t] oranında [b] katar; tam sayı kanallarla, sitedeki gibi.
  static Color mix(Color a, Color b, double t) {
    int ch(int shift) => (_channel(a, shift) * (1 - t) + _channel(b, shift) * t).round();
    return Color.fromARGB(255, ch(16), ch(8), ch(0));
  }

  @override
  bool operator ==(Object other) =>
      other is StripColors && other.ground == ground && other.text == text && other.body == body && other.detail == detail;

  @override
  int get hashCode => Object.hash(ground, text, body, detail);
}
