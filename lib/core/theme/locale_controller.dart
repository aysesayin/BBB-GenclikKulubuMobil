import 'package:flutter/widgets.dart';

import '../storage/cache_store.dart';
import '../utils/formatters.dart';

/// Arayüz dili (Ayarlar → Görünüm); cihazda saklanır, çıkışta silinmez. Varsayılan Türkçe: sunucu içeriği
/// Türkçe, seçim yapılmadıkça uygulama cihaz dilinden bağımsız olarak Türkçe açılır.
class LocaleController extends ChangeNotifier {
  LocaleController(this._cache) : _code = normalize(_cache.readString(_key)) {
    _applySignMark();
  }

  static const _key = 'pref.locale';

  /// Arayüz dilleri; sıra ve küme siteyle aynı (`DESTEKLENEN_DILLER`). Yalnız Arapça sağdan sola yazılır (yönü
  /// `GlobalWidgetsLocalizations` verir; ekranlar yön duyarlı boşluk kullanır, bkz. ARCHITECTURE.md).
  static const supported = ['tr', 'en', 'ar', 'de', 'ru', 'zh'];

  /// Dilin kendi adı; çevrilmez.
  static const names = {'tr': 'Türkçe', 'en': 'English', 'ar': 'العربية', 'de': 'Deutsch', 'ru': 'Русский', 'zh': '中文'};

  /// Yalnız Türkçe ve İngilizcesi olan hazır içerik (oyun kelimeleri, bilgi yarışması): Türkçe dışındaki her dilde
  /// İngilizce.
  static String trOrEn(String code) => code == 'tr' ? 'tr' : 'en';

  final CacheStore _cache;
  String _code;

  /// [supported] kodlarından biri (sunucunun `tercihEdilenDil` / `Accept-Language` değeri de budur).
  String get code => _code;
  Locale get locale => Locale(_code);

  Future<void> setCode(String code) async {
    final next = normalize(code);
    if (next == _code) return;
    _code = next;
    _applySignMark();
    notifyListeners();
    await _cache.writeString(_key, next);
  }

  /// Arapçada "+750" sayının solunda işaretle çizilir (yoksa "750+" görünür).
  void _applySignMark() => Fmt.signMark = _code == 'ar' ? '\u200E' : '';

  /// Desteklenmeyen ya da boş kod → `tr`.
  static String normalize(String? code) => supported.contains(code) ? code! : 'tr';
}
