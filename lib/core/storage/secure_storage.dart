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

  String? _accessCache;

  Future<String?> get accessToken async => _accessCache ??= await _read(_access);
  Future<String?> get refreshToken => _read(_refresh);

  /// Yazma hatasında (ör. çözülemeyen anahtar) depo temizlenip bir kez daha denenir; ikinci hata çağırana gider.
  Future<void> saveTokens({required String access, required String refresh, DateTime? accessExpiry, String? sessionId}) async {
    Future<void> write() async {
      _accessCache = access;
      await _s.write(key: _access, value: access);
      await _s.write(key: _refresh, value: refresh);
      if (accessExpiry != null) await _s.write(key: _accessExpiry, value: accessExpiry.toUtc().toIso8601String());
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
        _accessCache = null;
        rethrow;
      }
    }
  }

  Future<DateTime?> get accessExpiry async {
    final v = await _read(_accessExpiry);
    return v == null ? null : DateTime.tryParse(v);
  }

  Future<String?> get sessionId => _read(_sessionId);

  /// Çıkış: oturum kayıtları silinir. Silinemezse depo tümüyle temizlenir (eski jeton isteklere eklenmesin).
  Future<void> clearTokens() async {
    _accessCache = null;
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
    _accessCache = null;
    try {
      await _s.deleteAll();
    } on Object catch (e, s) {
      _report(e, s);
    }
  }

  Future<String?> get lastCardPin => _read(_cardPin);
  Future<void> saveCardPin(String pin) => _write(_cardPin, pin);

  Future<String?> get deviceId => _read(_deviceId);
  Future<void> saveDeviceId(String id) => _write(_deviceId, id);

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
