import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'app_palette.dart';
import 'app_palette_values.dart';

/// Temanın değiştirilebilir marka renkleri: sitenin panelindeki üç renk (Panel › Site içeriği › Tema) ve kişinin bu
/// cihazda seçtiği ana renk. Boş alan tasarımdaki rengi korur.
///
/// - [primary] ("ana", varsayılan turkuaz): `primary`, `tealB`, `teal` (yazı), `tealS` (yumuşak zemin), hero başı.
/// - [secondary] ("ikincil", varsayılan marka yeşili): `secondary`, hero sonu. Yeşil anlam taşıyan `grn*` (tamamlandı,
///   doğru cevap, yer var) değişmez.
/// - [accent] ("vurgu", varsayılan CTA sarısı): `cta`, `ctaShadow`, `accentText`. Sarı uyarı tonları (`yel*`) değişmez.
///
/// Tasarımdaki varsayılana eşit renk boş sayılır: o zaman elle ayarlanmış palet (açık / koyu) aynen kullanılır.
@immutable
class BrandColors {
  const BrandColors._(this.primary, this.secondary, this.accent);

  factory BrandColors({Color? primary, Color? secondary, Color? accent}) => BrandColors._(
        primary == kLightPalette.primary ? null : primary,
        secondary == kLightPalette.secondary ? null : secondary,
        accent == kLightPalette.cta ? null : accent,
      );

  /// `#rrggbb` metinlerinden; biçimi tutmayan değer boş kalır.
  factory BrandColors.fromHex({Object? primary, Object? secondary, Object? accent}) =>
      BrandColors(primary: parseHex(primary), secondary: parseHex(secondary), accent: parseHex(accent));

  factory BrandColors.fromJson(Map<String, dynamic>? json) => json == null
      ? none
      : BrandColors.fromHex(primary: json['primary'], secondary: json['secondary'], accent: json['accent']);

  static const none = BrandColors._(null, null, null);

  final Color? primary, secondary, accent;

  bool get isEmpty => primary == null && secondary == null && accent == null;

  /// Ana rengi değiştirir (null → tasarımdaki); ikincil ve vurgu aynen kalır.
  BrandColors withPrimary(Color? color) => BrandColors(primary: color, secondary: secondary, accent: accent);

  Map<String, String> toJson() => {
        if (primary case final c?) 'primary': c.hex,
        if (secondary case final c?) 'secondary': c.hex,
        if (accent case final c?) 'accent': c.hex,
      };

  static final _hex = RegExp(r'^#[0-9a-fA-F]{6}$');

  static Color? parseHex(Object? value) {
    if (value is! String || !_hex.hasMatch(value.trim())) return null;
    return Color(0xFF000000 | int.parse(value.trim().substring(1), radix: 16));
  }

  /// [base] palete (açık ya da koyu) bu renkleri uygular; boşsa [base] aynen döner.
  AppPalette applyTo(AppPalette base) {
    if (isEmpty) return base;
    final p = primary, s = secondary, a = accent;
    final primaryFill = p == null ? null : _Derive.fill(base, p);
    final ctaFill = a == null ? null : _Derive.fill(base, a);
    return base.copyWith(
      primary: primaryFill,
      tealB: primaryFill,
      teal: p == null ? null : _Derive.text(base, p),
      tealS: primaryFill == null ? null : _Derive.soft(base, primaryFill),
      heroStart: p == null ? null : _Derive.hero(base, p),
      secondary: s == null ? null : _Derive.fill(base, s),
      heroEnd: s == null ? null : _Derive.hero(base, s),
      cta: ctaFill,
      ctaShadow: ctaFill == null ? null : ColorMath.mix(ctaFill, const Color(0xFF000000), .28),
      accentText: a == null ? null : _Derive.text(base, a),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BrandColors && other.primary == primary && other.secondary == secondary && other.accent == accent;

  @override
  int get hashCode => Object.hash(primary, secondary, accent);

  @override
  String toString() => 'BrandColors(${toJson()})';
}

/// Renkten palet tonlarını türetir. Kural: dolgu üstündeki metin tasarımda koyudur (`onTile`, `onCta`), metin
/// tonları zeminlerde okunur olmalıdır; ikisi de WCAG AA 4,5:1. Açık temada site ile aynı formüller
/// (bbb-bbbgenclikkulubu `TemaPaleti.cs`): yumuşak zemin %86 beyaz, gölge %28 siyah, yazı tonu 1/50 adımla koyulaşır.
abstract final class _Derive {
  /// Koyu temada dolgu, gece zemininde (en açığı `sf2`) bu kadar parlak olur: tasarımdaki neon tonlara yakın.
  static const darkFillContrast = 7.0;

  /// Dolgu: üstündeki koyu metin okunana dek açılır. Koyu temada ayrıca gece zemininde parlayacak kadar açılır.
  static Color fill(AppPalette p, Color c) => ColorMath.lightenUntil(
        c,
        (x) =>
            ColorMath.contrast(x, p.onTile) >= ColorMath.minContrast &&
            (!p.isDark ||
                (ColorMath.contrast(x, p.sf2) >= darkFillContrast &&
                    ColorMath.contrast(x, soft(p, x)) >= ColorMath.minContrast)),
      );

  /// Yumuşak zemin (çip, rozet arka planı): açıkta beyaza, koyuda yüzeye karışır.
  static Color soft(AppPalette p, Color fill) => p.isDark ? ColorMath.mix(p.sf, fill, .22) : ColorMath.mix(fill, p.paper, .86);

  /// Yazı / ikon / bağlantı tonu. Açıkta renk koyulaşır (sayfa, kart ve yumuşak zeminde okunur); koyuda dolgunun
  /// kendisidir (tasarımdaki gibi).
  static Color text(AppPalette p, Color c) {
    final f = fill(p, c);
    if (p.isDark) return f;
    return ColorMath.darkenFor(c, [p.bg, p.sf, soft(p, f)]);
  }

  /// Hero gradyanı ucu: açıkta dolgu; koyuda gece zeminine karışmış koyu ton (üstünde açık metin).
  static Color hero(AppPalette p, Color c) => p.isDark ? ColorMath.mix(fill(p, c), p.bg, .6) : fill(p, c);
}

/// WCAG 2.2 renk hesapları.
abstract final class ColorMath {
  static const minContrast = 4.5;

  static double luminance(Color c) {
    double ch(double v) => v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  static double contrast(Color a, Color b) {
    final la = luminance(a), lb = luminance(b);
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }

  /// [a]'dan [b]'ye [t] oranında karışım (kanal başına, yarım yukarı yuvarlanır).
  static Color mix(Color a, Color b, double t) {
    int ch(double x, double y) => ((x + (y - x) * t) * 255).round().clamp(0, 255);
    return Color.fromARGB(255, ch(a.r, b.r), ch(a.g, b.g), ch(a.b, b.b));
  }

  /// [c]'ye en yakın, [backgrounds]'ın hepsinde 4,5:1 veren koyulaşma (1/50 adım; hiçbiri olmazsa siyah).
  static Color darkenFor(Color c, List<Color> backgrounds) {
    for (var step = 0; step <= 50; step++) {
      final candidate = mix(c, const Color(0xFF000000), step / 50);
      if (backgrounds.every((bg) => contrast(candidate, bg) >= minContrast)) return candidate;
    }
    return const Color(0xFF000000);
  }

  /// HSL açıklığını 0,02 adımla artırarak [ok] sağlanana dek açar (ton ve doygunluk kalır; en çok %97).
  static Color lightenUntil(Color c, bool Function(Color) ok) {
    if (ok(c)) return c;
    final hsl = HSLColor.fromColor(c);
    for (var l = hsl.lightness + .02; l <= .97; l += .02) {
      final candidate = hsl.withLightness(l).toColor();
      if (ok(candidate)) return _opaque(candidate);
    }
    return _opaque(hsl.withLightness(.97).toColor());
  }

  static Color _opaque(Color c) => Color.fromARGB(255, (c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round());
}
