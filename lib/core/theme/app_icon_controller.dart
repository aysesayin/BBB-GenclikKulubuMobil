import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../storage/cache_store.dart';

/// Ana ekrandaki uygulama ikonu. [code] panelle (`GET tema` › `uygulamaIkonu`, panel › Site içeriği › Tema) ve yerel
/// tarafla (MainActivity.kt `AppIcons`, AppDelegate.swift `AppIconPlugin`) aynıdır. Dönem ikonları
/// tool/branding/render_app_icons_test.dart ile üretilir; yeni ikon yeni sürüm ister.
enum AppIconChoice {
  standard('VARSAYILAN'),
  winter('KIS'),
  national('MILLI'),
  religious('DINI'),
  celebration('KUTLAMA');

  const AppIconChoice(this.code);

  final String code;

  /// Ayarlar'daki küçük görsel.
  String get asset => 'assets/images/app_icons/${code.toLowerCase()}.png';

  static AppIconChoice? byCode(Object? code) => values.where((c) => c.code == code).firstOrNull;
}

/// Telefonun ikonunu değiştiren yerel kanal. Android'de ikon uygulamadan çıkınca değişir (görünen ekranın simgesini
/// değiştirmek Android'de uygulamayı kapatır); iOS uygulama öndeyken değiştirir ve kısa bir uyarı gösterir.
class AppIconPlatform {
  const AppIconPlatform();

  /// Yerel taraftaki ad ile aynı olmalı (MainActivity.kt, AppDelegate.swift).
  static const channel = MethodChannel('genclik/app_icon');

  /// Android ve iOS ikon değiştirebilir; web ve masaüstünde seçim gösterilmez.
  bool get supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  /// Telefondaki ikonla aynıysa yerel taraf bir şey yapmaz.
  Future<void> apply(AppIconChoice icon) async {
    if (!supported) return;
    try {
      await channel.invokeMethod<void>('set', icon.code);
    } on MissingPluginException {
      // Kanalı olmayan ortam (test).
    } on PlatformException catch (e) {
      if (kDebugMode) debugPrint('[app-icon] $e');
    }
  }
}

/// Uygulama ikonu. İki kaynak, tema rengindeki gibi ([ThemeColorController]):
/// - Panel: Site içeriği › Tema › Uygulama ikonu; herkes için. Canlıda `GET tema`'dan [refreshSite] ile okunur.
/// - Kişinin seçimi: Ayarlar › Görünüm'de bu cihazda seçilen ikon.
///
/// Kişinin seçimi önceliklidir; seçim yoksa ("Otomatik") panelinki geçerlidir. İkisi de cihazda saklanır.
class AppIconController extends ChangeNotifier {
  /// [fetchSite]: panelin seçimini okur; okunamazsa null (son bilinen kalır). Mock / testte verilmez.
  AppIconController(this._cache, {Future<AppIconChoice?> Function()? fetchSite, AppIconPlatform platform = const AppIconPlatform()})
      : _fetchSite = fetchSite,
        _platform = platform,
        _choice = AppIconChoice.byCode(_cache.readString(_choiceKey)),
        _site = AppIconChoice.byCode(_cache.readString(_siteKey)) ?? AppIconChoice.standard;

  static const _choiceKey = 'pref.appIcon';
  static const _siteKey = 'pref.siteAppIcon';

  final CacheStore _cache;
  final Future<AppIconChoice?> Function()? _fetchSite;
  final AppIconPlatform _platform;
  AppIconChoice? _choice;
  AppIconChoice _site;

  /// Bu telefonda ikon değiştirilebilir mi (değilse Ayarlar'da seçim gösterilmez).
  bool get supported => _platform.supported;

  /// Kişinin seçtiği ikon; null → Otomatik (paneldeki).
  AppIconChoice? get choice => _choice;

  /// Panelin son bilinen seçimi.
  AppIconChoice get site => _site;

  /// Uygulanan ikon.
  AppIconChoice get icon => _choice ?? _site;

  Future<void> setChoice(AppIconChoice? choice) async {
    if (choice == _choice) return;
    _choice = choice;
    notifyListeners();
    if (choice == null) {
      await _cache.remove(_choiceKey);
    } else {
      await _cache.writeString(_choiceKey, choice.code);
    }
    await _platform.apply(icon);
  }

  /// Panelin seçimini yeniden okur (okunamazsa son bilinen kalır) ve geçerli ikonu telefona bildirir. Açılışta
  /// çağrılır: önceki açılışta uygulanamayan değişiklik de böylece yeniden denenir.
  Future<void> refreshSite() async {
    final fetch = _fetchSite;
    final fresh = fetch == null ? null : await fetch();
    if (fresh != null && fresh != _site) {
      _site = fresh;
      notifyListeners();
      await _cache.writeString(_siteKey, fresh.code);
    }
    await _platform.apply(icon);
  }
}
