import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/di/locator.dart';
import '../../core/network/api_result.dart';
import '../../core/storage/cache_store.dart';
import '../../data/models/theme/theme_strip.dart';
import 'effect/particle_field.dart';

/// Ana sayfadaki kutlama şeridi (panel › Tema › Temalar). Son okunan tema cihazda saklanır: açılışta ilk karede çizilir,
/// süresi geçtiyse kullanılmaz. Okunamazsa hata gösterilmez, eldeki tema bitişine dek kalır.
///
/// Ana sayfa ekrandayken ilk kez gelen tema araya girip içeriği aşağı itmez: sayfa görünmez olunca ya da kişi aşağı
/// çekip yenileyince çizilir ([enter], [leave], `refresh(reveal: true)`).
class ThemeStripController extends ChangeNotifier with WidgetsBindingObserver {
  ThemeStripController(this._cache, {Future<ApiResult<ThemeStrip?>> Function()? fetch, DateTime Function()? now})
    : _fetch = fetch,
      _now = now ?? DateTime.now {
    final saved = ThemeStrip.parse(_cache.readJson(cacheKey));
    final end = saved?.endsAt;
    if (end != null && end.isAfter(_now())) _strip = saved;
  }

  static const cacheKey = 'pref.siteThemeStrip';

  /// Efektin kapatıldığı zamanlama (`zamanlamaId`): yeni zamanlamada efekt yeniden çalışır.
  static const effectOffKey = 'pref.themeEffectOff';

  /// Uzun temada zamanlayıcı en çok bu kadar kurulur, dolunca yeniden bakılır.
  static const _maxWait = Duration(hours: 12);

  final CacheStore _cache;
  final Future<ApiResult<ThemeStrip?>> Function()? _fetch;
  final DateTime Function() _now;

  ThemeStrip? _strip, _held;

  /// Zamanlama kimliği gelmeyen temada kapatma yalnız bu açılış için geçerlidir.
  ThemeStrip? _offStrip;
  Object? _viewer;
  Timer? _ending;
  Future<void>? _loading;
  bool _started = false, _disposed = false;

  /// Çizilecek tema; yoksa null (yer de ayrılmaz).
  ThemeStrip? get strip => _strip;

  /// Çalışacak süs efekti; temada yoksa ya da kişi kapattıysa null.
  ThemeEffect? get effect {
    final s = _strip;
    if (s == null || s == _offStrip) return null;
    final id = s.scheduleId;
    if (id.isNotEmpty && _cache.readString(effectOffKey) == id) return null;
    return ThemeEffect.byCode(s.effect);
  }

  /// "Süs efektini kapat": tercih cihazda kalır, sunucuya gitmez.
  Future<void> turnOffEffect() async {
    final s = _strip;
    if (s == null) return;
    _offStrip = s;
    notifyListeners();
    if (s.scheduleId.isNotEmpty) await _cache.writeString(effectOffKey, s.scheduleId);
  }

  /// Uygulama açılınca bir kez: okur, öne gelişte ve tema bitince yeniden okur.
  void start() {
    if (_started || _fetch == null) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _watchEnd();
    unawaited(refresh());
  }

  /// Ana sayfa ekranda ([viewer]: çizen öğe).
  void enter(Object viewer) => _viewer = viewer;

  /// Ana sayfa görünmüyor: bekletilen tema şimdi yerleşir.
  void leave(Object viewer) {
    if (_viewer != viewer) return;
    _viewer = null;
    _reveal();
  }

  /// Temayı yeniden okur; süren okuma varsa ona katılır. [reveal]: kişi yeniledi, yeni tema hemen çizilebilir.
  Future<void> refresh({bool reveal = false}) async {
    final fetch = _fetch;
    if (fetch == null) return;
    await (_loading ??= _load(fetch).whenComplete(() => _loading = null));
    if (reveal && !_disposed) _reveal();
  }

  Future<void> _load(Future<ApiResult<ThemeStrip?>> Function() fetch) async {
    final r = await fetch();
    if (_disposed || r is! Success<ThemeStrip?>) return;
    final fresh = r.data;
    if (fresh != null && _strip == null && _viewer != null) {
      _held = fresh;
    } else {
      _held = null;
      _show(fresh);
    }
    _watchEnd();
    // Bitişi okunamayan tema saklanmaz: ne zaman biteceği bilinmeden sonraki açılışta çizilmesin.
    if (fresh?.endsAt == null) {
      await _cache.remove(cacheKey);
    } else {
      await _cache.writeJson(cacheKey, fresh!.toJson());
    }
  }

  void _reveal() {
    final held = _held;
    if (held == null) return;
    _held = null;
    _show(held);
  }

  void _show(ThemeStrip? next) {
    if (next == _strip) return;
    _strip = next;
    notifyListeners();
  }

  void _watchEnd() {
    _ending?.cancel();
    _ending = null;
    final end = (_strip ?? _held)?.endsAt;
    if (end == null || !_started) return;
    final left = end.difference(_now());
    // Bitişi geçmiş görünen ama sunucunun yeni verdiği tema: cihaz saati ileride; sunucuya uyulur.
    if (left <= Duration.zero) return;
    _ending = Timer(left < _maxWait ? left : _maxWait, _onEnding);
  }

  void _onEnding() {
    if (!_clearIfEnded()) return _watchEnd();
    unawaited(refresh());
  }

  bool _clearIfEnded() {
    final end = (_strip ?? _held)?.endsAt;
    if (end != null && end.isAfter(_now())) return false;
    _ending?.cancel();
    _ending = null;
    _held = null;
    _show(null);
    return true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden) _reveal();
    if (state != AppLifecycleState.resumed) return;
    // Arka planda zamanlayıcı durmuş olabilir.
    if (_ending != null) _clearIfEnded();
    unawaited(refresh());
  }

  @override
  void dispose() {
    _disposed = true;
    _ending?.cancel();
    if (_started) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

/// Denetçi kayıtlı değilse (tek ekranı kuran testler) şerit çizilmez.
ThemeStripController? optionalThemeStripController() =>
    sl.isRegistered<ThemeStripController>() ? sl<ThemeStripController>() : null;
