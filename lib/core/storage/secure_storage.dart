import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Token'lar ve cihazda tutulması gereken hassas veriler (KVKK).
/// TCKN açık metin olarak ASLA saklanmaz.
///
/// Depo hatası uygulamayı düşürmez: okuma hatası "kayıt yok" sayılır (kişi misafir açılır, yeniden giriş yapar),
/// yazma hatasında depo bir kez temizlenip yeniden denenir. Android'de eklenti çözülemeyen anahtarı kendisi sıfırlar
/// (`resetOnError`, varsayılan açık).
class SecureStorage {
  SecureStorage([FlutterSecureStorage? storage]) : _s = storage ?? const FlutterSecureStorage(iOptions: iosOptions);

  /// iOS: kayıt ilk kilit açılışından sonra okunabilir (cihaz kilitliyken açılan uygulama da okur) ve yalnız bu
  /// cihazda kalır (şifreli yedekten başka cihaza taşınmaz; oturum cihaza bağlı). Eklenti, eski erişim düzeyiyle
  /// yazılmış kaydı da bulur.
  static const iosOptions = IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device);

  final FlutterSecureStorage _s;

  /// Depo hatası bildirimi (çökme raporu). Atanmazsa yalnız geliştirme konsoluna yazılır.
  void Function(Object error, StackTrace stack)? onError;

  static const _access = 'auth.accessToken';
  static const _refresh = 'auth.refreshToken';
  static const _cardPin = 'card.lastPin'; // çevrimdışı kart için son geçerli 4 haneli kod
  static const _deviceId = 'device.id';
  static const _accessExpiry = 'auth.accessExpiry'; // canlı API: accessTokenBitis (ISO 8601)
  static const _sessionId = 'auth.sessionId'; // canlı API: oturumId

  // Her API isteğinde okunanlar (erişim jetonu, bitiş zamanı, cihaz kimliği) bellekte tutulur: anahtar zinciri /
  // Keystore okuması platform kanalından geçer ve şifre çözer; açılışta aynı anda giden onlarca istek bunu tekrarlardı.
  // Depoya yalnız bu sınıf yazar; her yazma ve silme önbelleği de günceller. [_generation] her silmede artar: silmeden
  // önce başlayıp sonra biten okuma (çıkış anında süren istek) eski jetonu önbelleğe geri yazmaz.
  // Kayıt (tek öğeli) "yok" bilgisini de tutar: misafirde her istek depoya gitmez.
  (String?,)? _accessCache;
  (DateTime?,)? _expiryCache;
  (String?,)? _deviceIdCache;
  int _generation = 0;

  Future<String?> get accessToken async {
    if (_accessCache case (final cached,)) return cached;
    final generation = _generation;
    final token = await _read(_access);
    if (generation != _generation) return _accessCache?.$1;
    return (_accessCache ??= (token,)).$1;
  }

  Future<String?> get refreshToken => _read(_refresh);

  /// Yazma hatasında (ör. çözülemeyen anahtar) depo temizlenip bir kez daha denenir; ikinci hata çağırana gider.
  Future<void> saveTokens({required String access, required String refresh, DateTime? accessExpiry, String? sessionId}) async {
    Future<void> write() async {
      _accessCache = (access,);
      await _s.write(key: _access, value: access);
      await _s.write(key: _refresh, value: refresh);
      if (accessExpiry != null) {
        final utc = accessExpiry.toUtc();
        _expiryCache = (utc,);
        await _s.write(key: _accessExpiry, value: utc.toIso8601String());
      }
      if (sessionId != null) await _s.write(key: _sessionId, value: sessionId);
    }

    try {
      await write();
    } on Object catch (e, s) {
      _report(e, s);
      await wipe();
      try {
        await write();
      } on Object {
        _forgetCached();
        rethrow;
      }
    }
  }

  Future<DateTime?> get accessExpiry async {
    if (_expiryCache case (final cached,)) return cached;
    final generation = _generation;
    final v = await _read(_accessExpiry);
    if (generation != _generation) return _expiryCache?.$1;
    return (_expiryCache ??= (v == null ? null : DateTime.tryParse(v),)).$1;
  }

  Future<String?> get sessionId => _read(_sessionId);

  /// Çıkış: oturum kayıtları silinir. Silinemezse depo tümüyle temizlenir (eski jeton isteklere eklenmesin).
  Future<void> clearTokens() async {
    _generation++;
    _accessCache = null;
    _expiryCache = null;
    try {
      for (final key in const [_access, _refresh, _cardPin, _accessExpiry, _sessionId]) {
        await _s.delete(key: key);
      }
    } on Object catch (e, s) {
      _report(e, s);
      await wipe();
    }
  }

  /// Tüm kayıtları siler (yeniden kurulumda önceki kurulumdan kalanlar, bozuk depo). Hata fırlatmaz.
  Future<void> wipe() async {
    _forgetCached();
    try {
      await _s.deleteAll();
    } on Object catch (e, s) {
      _report(e, s);
    }
  }

  void _forgetCached() {
    _generation++;
    _accessCache = null;
    _expiryCache = null;
    _deviceIdCache = null;
  }

  Future<String?> get lastCardPin => _read(_cardPin);
  Future<void> saveCardPin(String pin) => _write(_cardPin, pin);

  Future<String?> get deviceId async {
    if (_deviceIdCache case (final cached,)) return cached;
    final generation = _generation;
    final id = await _read(_deviceId);
    if (generation != _generation) return _deviceIdCache?.$1;
    return (_deviceIdCache ??= (id,)).$1;
  }

  Future<void> saveDeviceId(String id) async {
    _deviceIdCache = (id,);
    await _write(_deviceId, id);
  }

  Future<String?> _read(String key) async {
    try {
      return await _s.read(key: key);
    } on Object catch (e, s) {
      _report(e, s);
      return null;
    }
  }

  /// Önbellek niteliğindeki kayıt (kart kodu, cihaz kimliği): yazılamazsa sessizce geçilir.
  Future<void> _write(String key, String value) async {
    try {
      await _s.write(key: key, value: value);
    } on Object catch (e, s) {
      _report(e, s);
    }
  }

  void _report(Object error, StackTrace stack) {
    if (kDebugMode) debugPrint('[secure-storage] $error');
    onError?.call(error, stack);
  }
}
