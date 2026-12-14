import 'package:flutter/widgets.dart';

import '../storage/cache_store.dart';
import '../storage/secure_storage.dart';

enum SessionStatus { unknown, guest, authenticated }

/// Oturumdaki kullanıcının özet bilgisi (başlık, avatar baş harfleri).
/// Ayrıntılı profil `/users/me` ile ProfileRepository'den gelir.
@immutable
class SessionUser {
  const SessionUser({required this.id, required this.firstName, required this.lastName, this.avatarUrl});

  factory SessionUser.fromJson(Map<String, dynamic> j) => SessionUser(
        id: j['id'] as String,
        firstName: j['firstName'] as String? ?? '',
        lastName: j['lastName'] as String? ?? '',
        avatarUrl: j['avatarUrl'] as String?,
      );

  final String id, firstName, lastName;
  final String? avatarUrl;

  String get initials {
    String first(String s) => s.isEmpty ? '' : s.characters.first;
    return (first(firstName) + first(lastName)).toUpperCase();
  }

  /// KVKK: liderlik vb. herkese açık alanlarda "Ad S." biçimi.
  String get shortName => lastName.isEmpty ? firstName : '$firstName ${lastName.characters.first}.';

  Map<String, dynamic> toJson() => {'id': id, 'firstName': firstName, 'lastName': lastName, 'avatarUrl': avatarUrl};
}

/// Misafir / üye durumunu ve onboarding bayrağını tutar; router ve
/// [AuthGate] buna bakar.
class SessionController extends ChangeNotifier {
  SessionController({required SecureStorage secure, required CacheStore cache})
      : _secure = secure,
        _cache = cache;

  final SecureStorage _secure;
  final CacheStore _cache;

  static const _kOnboarding = 'pref.onboardingSeen';
  static const _kPermissions = 'pref.permissionsShown';
  static const _kInstalled = 'pref.installed'; // bu kurulumda güvenli depo bir kez gözden geçirildi (çıkışta silinmez)
  static const _kUser = 'user.session';

  SessionStatus _status = SessionStatus.unknown;
  SessionUser? _user;

  SessionStatus get status => _status;
  SessionUser? get user => _user;
  bool get isAuthenticated => _status == SessionStatus.authenticated;
  bool get isGuest => _status != SessionStatus.authenticated;
  bool get onboardingSeen => _cache.readBool(_kOnboarding) ?? false;

  Future<void>? _restoring;

  /// Uygulama açılışında çağrılır (main başlatır, splash bekler). Hata fırlatmaz: oturum okunamazsa kişi misafir açılır.
  /// Süren geri yükleme varken gelen çağrı aynı işi bekler (güvenli depo iki kez okunmaz); bittikten sonraki çağrı
  /// kayıtları yeniden okur.
  Future<void> restore() => _restoring ??= _restore().whenComplete(() => _restoring = null);

  Future<void> _restore() async {
    try {
      await _forgetPreviousInstall();
      final token = await _secure.accessToken;
      final json = _cache.readJson(_kUser);
      if (token != null && json != null) {
        _user = SessionUser.fromJson(json);
        _status = SessionStatus.authenticated;
      } else {
        _status = SessionStatus.guest;
      }
    } on Object catch (e) {
      // Bozuk oturum kaydı (ör. eski biçim): misafir açılır, kayıt silinir.
      debugPrint('[session] restore: $e');
      _user = null;
      _status = SessionStatus.guest;
      await _cache.remove(_kUser);
    }
    notifyListeners();
  }

  /// iOS'ta anahtar zinciri uygulama silinince silinmez: yeniden kurulumda önceki kurulumun jetonları (ve son kart
  /// kodu) kalır ve misafir isteklerine eski jeton eklenirdi. Bu kurulumun ilk açılışında (yerel ayarlar boş) güvenli
  /// depo temizlenir. Bu işaretten önce kurulmuş uygulamada (onboarding ya da oturum kaydı var) dokunulmaz.
  Future<void> _forgetPreviousInstall() async {
    if (_cache.readBool(_kInstalled) ?? false) return;
    final earlierInstall = _cache.readBool(_kOnboarding) != null || _cache.readJson(_kUser) != null;
    if (!earlierInstall) await _secure.wipe();
    await _cache.writeBool(_kInstalled, value: true);
  }

  Future<void> markOnboardingSeen() async {
    await _cache.writeBool(_kOnboarding, value: true);
    notifyListeners();
  }

  /// İzin kartları (A8) bu cihazda gösterildi mi; canlıda girişten sonra bir kez gösterilir (çıkışta silinmez).
  bool get permissionsShown => _cache.readBool(_kPermissions) ?? false;

  Future<void> markPermissionsShown() => _cache.writeBool(_kPermissions, value: true);

  Future<void> signIn({required String accessToken, required String refreshToken, required SessionUser user}) async {
    await _secure.saveTokens(access: accessToken, refresh: refreshToken);
    await _cache.writeJson(_kUser, user.toJson());
    _user = user;
    _status = SessionStatus.authenticated;
    notifyListeners();
  }

  void continueAsGuest() {
    _status = SessionStatus.guest;
    notifyListeners();
  }

  Future<void> updateUser(SessionUser user) async {
    _user = user;
    await _cache.writeJson(_kUser, user.toJson());
    notifyListeners();
  }

  final List<Future<void> Function()> _beforeSignOut = [];
  bool _signingOut = false;

  /// Çıkışta, token'lar silinmeden ÖNCE çalışır (ör. push token'ının sunucu kaydını silmek). Hata ve gecikme çıkışı
  /// engellemez: her biri en çok 3 sn beklenir.
  void addBeforeSignOut(Future<void> Function() hook) => _beforeSignOut.add(hook);

  /// Çıkış ya da refresh başarısız olduğunda.
  Future<void> signOut() async {
    // Kanca isteği 401 alıp yenileme reddedilirse signOut yeniden çağrılır; iç içe çalışmasın.
    if (_signingOut) return;
    _signingOut = true;
    try {
      for (final hook in _beforeSignOut) {
        try {
          await hook().timeout(const Duration(seconds: 3));
        } on Object catch (e) {
          debugPrint('[session] beforeSignOut: $e');
        }
      }
    } finally {
      _signingOut = false;
    }
    await _secure.clearTokens();
    await _cache.clearApiCache();
    _user = null;
    _status = SessionStatus.guest;
    notifyListeners();
  }
}
