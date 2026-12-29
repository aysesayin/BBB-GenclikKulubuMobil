import 'package:flutter/foundation.dart';

import '../../core/di/locator.dart';
import '../../core/network/api_result.dart';
import '../../core/storage/cache_store.dart';
import '../../data/models/home/home_layout.dart';

/// Keşfet düzenini (`GET mobil/kesfet`) tutar. Son okunan yanıt cihazda saklanır: uygulama açılırken sayfa bir önceki
/// düzenle çizilir, sunucudan yenisi gelince güncellenir. Uç yanıt vermezse eldeki düzen kalır; sayfa bu uç yüzünden
/// beklemez ve hata göstermez. Kullanıcı verisi değildir (`user.` öneki yok, çıkışta silinmez).
class HomeLayoutController extends ChangeNotifier {
  HomeLayoutController(this._cache, this._fetch) : _layout = HomeLayout.parse(_cache.readJson(cacheKey));

  final CacheStore _cache;
  final Future<ApiResult<Map<String, dynamic>>> Function() _fetch;

  static const cacheKey = 'content.homeLayout';

  HomeLayout? _layout;
  Future<void>? _loading;
  bool _disposed = false;

  /// Panelde kaydedilmiş düzen; yoksa (ya da henüz hiç okunamadıysa) null → uygulamanın kendi sırası.
  HomeLayout? get layout => _layout;

  /// Sunucudan yeniden okur; süren okuma varsa ona katılır.
  Future<void> load() => _loading ??= _load().whenComplete(() => _loading = null);

  Future<void> _load() async {
    final r = await _fetch();
    if (_disposed || r is! Success<Map<String, dynamic>> || r.fromCache) return;
    await _cache.writeJson(cacheKey, r.data);
    if (_disposed) return;
    _layout = HomeLayout.parse(r.data);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Düzen isteğe bağlıdır: denetçi kayıtlı değilse (mock sunucu, tek ekranı kuran testler) sayfa kendi sırasıyla çizilir.
HomeLayoutController? optionalHomeLayoutController() =>
    sl.isRegistered<HomeLayoutController>() ? sl<HomeLayoutController>() : null;
