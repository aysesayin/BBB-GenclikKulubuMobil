import 'package:flutter/widgets.dart';

import '../network/child_profile_codes.dart';
import '../storage/cache_store.dart';
import '../storage/secure_storage.dart';

enum SessionStatus { unknown, guest, authenticated }

/// [SessionController.signOutEverywhere] sonucu.
enum SignOutOutcome {
  /// Yerel oturum silindi (sunucu çıkışı başarılı ya da hatası çıkışı engellemedi).
  signedOut,

  /// Sunucu düz çıkışı 403 `cocuk.cikis_onayi_gerekli` ile reddetti: veli bağlamış çocuk oturumu. Yerel oturum
  /// **silinmedi**; çıkış PIN/veli onayı ekranından yapılır.
  approvalRequired,
}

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

  String? _signOutReason;

  /// Sunucunun kapattığı oturumun nedeni (yalnız [ChildProfileCodes.signOutReasons]: veli cihazı kaldırdı, 18 yaş).
  /// Giriş ekranı kısa bir açıklama gösterir ve [clearSignOutReason] ile siler; yeni girişte de silinir.
  String? get signOutReason => _signOutReason;

  /// Yenileme reddedildi, oturum kapanmak üzere (TokenRefresher çağırır): ret yanıtının kodu [code] önce, yoksa
  /// yenilemeyi tetikleyen 401'in kodu [cause]. Çocuk profili dışındaki nedenler (süresi dolmuş oturum) not edilmez.
  void noteRejection({String? code, String? cause}) {
    if (_closingConfirmed) return; // çocuk çıkışı onaylandı: kancaların 401'i neden değildir
    final reason = [code, cause].firstWhere(ChildProfileCodes.signOutReasons.contains, orElse: () => null);
    if (reason != null) _signOutReason = reason;
  }

  void clearSignOutReason() => _signOutReason = null;

  Future<void> signIn({required String accessToken, required String refreshToken, required SessionUser user}) async {
    _signOutReason = null;
    await _secure.saveTokens(access: accessToken, refresh: refreshToken);
    await _cache.writeJson(_kUser, user.toJson());
    _user = user;
    _status = SessionStatus.authenticated;
    notifyListeners();
  }

  /// Oturum girişsiz el değiştirdi (çocuk profili "Bu cihazı çocuğa ata"): velinin oturumu sunucuda zaten kapandı,
  /// yerine çocuk oturumu açıldı. Çıkış kancaları **çalışmaz** (push silme yeni oturumu vururdu); [signOutConfirmed]
  /// gibi yerel temizlik yapılır: kişiye bağlı önbellek (`user.*`, API yanıtları) silinir, jetonlar ve kullanıcı
  /// yazılır. Kullanıcı değiştiği için ekran belleği de dinleyicide silinir. Jetonların bitişi ve oturum kimliği
  /// çağıran tarafından önceden yazılmış olabilir (saveTokens yalnız verilen alanları değiştirir).
  Future<void> replaceSession({required String accessToken, required String refreshToken, required SessionUser user}) async {
    _signOutReason = null;
    await _cache.clearApiCache();
    await signIn(accessToken: accessToken, refreshToken: refreshToken, user: user);
  }

  /// Profil görseli değişti (Profil › "Fotoğrafını değiştir"): oturum kullanıcısının görsel adresi hemen yenilenir,
  /// yeniden giriş ya da token yenileme gerekmez. [url] yalnız https ise yazılır; değilse baş harfler.
  Future<void> updateAvatar(String? url) async {
    final u = _user;
    if (u == null) return;
    final safe = url != null && url.startsWith('https://') ? url : null;
    if (safe == u.avatarUrl) return;
    final next = SessionUser(id: u.id, firstName: u.firstName, lastName: u.lastName, avatarUrl: safe);
    _user = next;
    await _cache.writeJson(_kUser, next.toJson());
    notifyListeners();
  }

  void continueAsGuest() {
    _status = SessionStatus.guest;
    notifyListeners();
  }

  final List<Future<void> Function()> _beforeSignOut = [];
  bool _signingOut = false;

  /// Çıkışta, token'lar silinmeden ÖNCE çalışır (ör. push token'ının sunucu kaydını silmek). Hata ve gecikme çıkışı
  /// engellemez: her biri en çok 3 sn beklenir.
  void addBeforeSignOut(Future<void> Function() hook) => _beforeSignOut.add(hook);

  Future<void> Function()? _remoteSignOut;

  /// Kişinin istediği çıkışta [signOutEverywhere]'in yerel temizlikten ÖNCE çağırdığı sunucu çıkışı (DI bağlar:
  /// sunucu oturumu + Bursa Hesabı pencere çerezleri). Çekirdek veri katmanını tanımasın diye işlev olarak verilir.
  /// Sunucu çıkışı 403 `cocuk.cikis_onayi_gerekli` ile reddederse [ChildLogoutApprovalRequired] fırlatır.
  void setRemoteSignOut(Future<void> Function() remote) => _remoteSignOut = remote;

  /// Kişinin istediği çıkış (Profil › Çıkış, silme talebi sonrası, "yeniden giriş"): önce sunucu ve merkez oturumu
  /// kapatılır (hata çıkışı engellemez), sonra yerel oturum ([signOut]). Yenileme reddi gibi sunucunun zaten
  /// kapattığı oturumlar yalnız [signOut] çağırır.
  ///
  /// İstisna: sunucu "çıkış onayı gerekli" derse ([ChildLogoutApprovalRequired]) token'lar silinmez, oturum açık
  /// kalır ve [SignOutOutcome.approvalRequired] döner (çocuk oturumu yalnız PIN/veli onayıyla kapanır; yerelde silmek
  /// sunucu oturumunu ve cihaz kaydını açık bırakırdı).
  Future<SignOutOutcome> signOutEverywhere() async {
    _signOutReason = null; // kişinin kendi çıkışı: giriş ekranı neden söylemez
    final remote = _remoteSignOut;
    if (remote != null) {
      try {
        await remote();
      } on ChildLogoutApprovalRequired {
        return SignOutOutcome.approvalRequired;
      } on Object catch (e) {
        debugPrint('[session] remoteSignOut: $e');
      }
    }
    await signOut();
    return SignOutOutcome.signedOut;
  }

  /// Çocuğun çıkışı sunucuda kapandı (PIN, veli onayı ya da kod; ya da oturum zaten yok): yalnız yerel oturum silinir.
  /// Çıkış kancaları (push kaydı silme) artık kapalı oturumla 401 alıp yenileme reddine düşebilir; o ret "velin
  /// cihazı kaldırdı" nedeni bırakmaz (kişinin kendi çıkışı, giriş ekranı neden söylemez).
  ///
  /// [reason]: giriş ekranının söyleyeceği yerel neden (ör. [ChildProfileCodes.leftProfile]); verilmezse neden yok.
  Future<void> signOutConfirmed({String? reason}) async {
    // Önce yazılır: yerel çıkışın dinleyicileri (yönlendirici) giriş ekranını açtığında neden hazırdır.
    _signOutReason = reason;
    _closingConfirmed = true;
    try {
      await signOut();
    } finally {
      _closingConfirmed = false;
    }
  }

  bool _closingConfirmed = false;

  /// Yalnız yerel çıkış: refresh reddedildiğinde (sunucu oturumu zaten kapalı) ya da [signOutEverywhere]'in son adımı.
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
