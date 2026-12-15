import 'package:flutter/material.dart';

import '../storage/cache_store.dart';
import 'app_theme.dart';
import 'brand_colors.dart';

/// Ayarlar › Görünüm'de seçilebilen hazır ana renkler. Hepsinin dolgusu koyu metinle, yazı tonu açık zeminde
/// WCAG AA (4,5:1) verir (test: `brand_colors_test.dart`).
enum ThemeColorChoice {
  turquoise(Color(0xFF2BB3C0)),
  blue(Color(0xFF4A9FF5)),
  purple(Color(0xFFA57BEA)),
  pink(Color(0xFFF0679E)),
  orange(Color(0xFFF28C38)),
  green(Color(0xFF4CB860));

  const ThemeColorChoice(this.color);

  /// Açık temadaki dolgu; koyu temanın tonu buradan türetilir ([BrandColors.applyTo]).
  final Color color;

  static ThemeColorChoice? byName(String? name) => values.where((c) => c.name == name).firstOrNull;
}

/// Tema rengi. İki kaynak:
/// - Site (web) teması: Panel › Site içeriği › Tema'daki ana / ikincil / vurgu renkleri; herkes için. Canlıda
///   `GET tema`'dan [refreshSite] ile okunur.
/// - Kişinin seçimi: bu cihazda seçilen hazır ana renk ([ThemeColorChoice]).
///
/// Kişinin seçimi önceliklidir; seçim yoksa ("Otomatik") sitenin ana rengi geçerlidir. İkisi de cihazda saklanır:
/// uygulama açılışta son bilinen renklerle çizilir, site teması arkada yenilenir.
class ThemeColorController extends ChangeNotifier {
  /// [fetchSite]: site temasını okur; okunamazsa null (son bilinen kalır). Mock / testte verilmez.
  ThemeColorController(this._cache, {Future<BrandColors?> Function()? fetchSite})
      : _fetchSite = fetchSite,
        _choice = ThemeColorChoice.byName(_cache.readString(_choiceKey)),
        _site = BrandColors.fromJson(_cache.readJson(_siteKey));

  static const _choiceKey = 'pref.themeColor';
  static const _siteKey = 'pref.siteThemeColors';

  final CacheStore _cache;
  final Future<BrandColors?> Function()? _fetchSite;
  ThemeColorChoice? _choice;
  BrandColors _site;

  /// Kişinin seçtiği ana renk; null → Otomatik (sitedeki).
  ThemeColorChoice? get choice => _choice;

  /// Sitenin (panelin) son bilinen renkleri.
  BrandColors get site => _site;

  /// Uygulanan renkler: sitenin renkleri, ana renk kişinin seçimiyle ezilmiş.
  BrandColors get colors => switch (_choice) {
        null => _site,
        final c => _site.withPrimary(c.color),
      };

  ThemeData get light => AppTheme.lightFor(colors);
  ThemeData get dark => AppTheme.darkFor(colors);

  Future<void> setChoice(ThemeColorChoice? choice) async {
    if (choice == _choice) return;
    _choice = choice;
    notifyListeners();
    if (choice == null) {
      await _cache.remove(_choiceKey);
    } else {
      await _cache.writeString(_choiceKey, choice.name);
    }
  }

  /// Site temasını yeniden okur; değiştiyse uygular ve saklar. Okunamazsa son bilinen renkler kalır.
  Future<void> refreshSite() async {
    final fetch = _fetchSite;
    if (fetch == null) return;
    final fresh = await fetch();
    if (fresh == null || fresh == _site) return;
    _site = fresh;
    notifyListeners();
    await _cache.writeJson(_siteKey, fresh.toJson());
  }
}
