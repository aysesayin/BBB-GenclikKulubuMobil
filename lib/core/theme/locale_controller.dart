import 'package:flutter/widgets.dart';

import '../storage/cache_store.dart';

/// Arayüz dili (Ayarlar → Görünüm); cihazda saklanır, çıkışta silinmez. Varsayılan Türkçe: sunucu içeriği
/// Türkçe, seçim yapılmadıkça uygulama cihaz dilinden bağımsız olarak Türkçe açılır.
class LocaleController extends ChangeNotifier {
  LocaleController(this._cache) : _code = normalize(_cache.readString(_key));

  static const _key = 'pref.locale';
  static const supported = ['tr', 'en'];

  final CacheStore _cache;
  String _code;

  /// `tr` | `en` (sunucunun `tercihEdilenDil` / `Accept-Language` değeri de budur).
  String get code => _code;
  Locale get locale => Locale(_code);

  Future<void> setCode(String code) async {
    final next = normalize(code);
    if (next == _code) return;
    _code = next;
    notifyListeners();
    await _cache.writeString(_key, next);
  }

  /// Desteklenmeyen ya da boş kod → `tr`.
  static String normalize(String? code) => supported.contains(code) ? code! : 'tr';
}
