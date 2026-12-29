import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/child_profile_codes.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/services/oidc_browser_flow.dart';
import '../../../core/storage/secure_storage.dart';
import '../../models/auth/auth_requests.dart';
import '../../models/auth/auth_session.dart';
import '../../models/auth/first_day_task.dart';
import '../../models/auth/otp_challenge.dart';
import '../../models/profile/child_profile.dart';
import '../auth_service.dart';
import 'mappers/profile_mappers.dart';

/// Canlı API kimlik: yalnız Bursa Hesabı (OIDC). Yerel TC/parola/OTP uçları
/// sunucuda kapalı (404) → burada [NotFoundException] ile kısa devre.
class LiveAuthService extends AuthService {
  LiveAuthService(super.live, {required OidcBrowserFlow browser, required SecureStorage secure})
    : _live = live,
      _browser = browser,
      _secure = secure;

  final DioClient _live;
  final OidcBrowserFlow _browser;
  final SecureStorage _secure;

  static const _onlyCentral = NotFoundException(code: 'kimlik.yalniz_merkezi_giris');

  @override
  Future<ApiResult<AuthSession>> bursaHesapLogin({bool register = false}) => _signIn(register: register);

  /// Sunucuda mobil dönüş adresi tanımlı değil (`MerkeziKimlik:MobilRedirectUri` boş).
  static const _mobileClosed = 'merkezi_kimlik.mobil_kapali';

  /// Önce mobil kanal (`mobil:true` → token `kanal=MOBIL`, dönüş `/uygulama/giris-donus`); sunucu kapalı derse
  /// sitenin kanalıyla (`/giris/donus`) giriş yapılır — oturum açılır ama BU'AN adım ve uygulama girişi çalışmaz.
  /// İki dönüş de uygulama içi pencerede yakalanır ([OidcBrowserFlow]); kişi siteye düşmez.
  ///
  /// Merkezdeki işlem (ör. uzun süren kayıt) sunucunun 10 dakikalık `state` ömrünü aştıysa callback 401
  /// `giris.durum_gecersiz` döner. Kişi merkezde oturum açmış olduğundan yeni tur pencerede form göstermeden hemen
  /// döner: bir kez kendiliğinden denenir (yeniden "Giriş yap"a basmak gerekmez).
  Future<ApiResult<AuthSession>> _signIn({bool register = false, bool retried = false}) async {
    Future<ApiResult<Map<String, dynamic>>> begin({required bool mobile}) =>
        _live.post(LiveEndpoints.oidcStart, body: {'kayit': register, 'mobil': mobile}, parse: Json.map);
    var start = await begin(mobile: true);
    if (start case Failure(error: ValidationException(code: _mobileClosed))) start = await begin(mobile: false);
    if (start case Failure(:final error)) return Failure(error);
    final url = authorizeUrlOf(start.dataOrNull);
    if (url case Failure(:final error)) return Failure(error);

    final authorized = await _authorize(url.dataOrNull!);
    if (authorized case Failure(:final error)) return Failure(error);
    final r = await _complete(authorized.dataOrNull!);
    if (r case Failure(error: UnauthorizedException(code: 'giris.durum_gecersiz')) when !retried) {
      return _signIn(retried: true);
    }
    return r;
  }

  /// `baslat {mobil:true}` yalnız sorulur, pencere açılmaz: 422 `mobil_kapali` → false (yeniden giriş yine sitenin
  /// kanalına düşer, puanı açmaz). Sunucu yalnız 10 dakikalık bir `state` saklar; giriş tamamlanmadığı için iz bırakmaz.
  @override
  Future<bool?> mobileLoginOpen() async {
    final r = await _live.post(LiveEndpoints.oidcStart, body: {'kayit': false, 'mobil': true}, parse: Json.map);
    return switch (r) {
      Success() => true,
      Failure(error: ValidationException(code: _mobileClosed)) => false,
      Failure() => null,
    };
  }

  /// Merkez istenen bir scope'u (ör. `ogrenim`) reddederse dönüş `error=invalid_scope` (ya da `invalid_request`) taşır:
  /// sunucu aynı `state` için reddedilebilir scope'ları çıkarıp yeni adres verir (`scope-reddi`) ve giriş aynı
  /// pencerede sürer. Sunucu bunu tek sefer yapar; ikinci ret 422 `merkezi_kimlik.scope_reddedildi` olarak döner.
  Future<ApiResult<OidcReturn>> _authorize(Uri url) async {
    var current = url;
    for (var attempt = 0; ; attempt++) {
      try {
        return Success(await _browser.authorize(current));
      } on OidcCancelled catch (e) {
        final state = current.queryParameters['state'] ?? '';
        if (attempt > 1 || !_scopeErrors.contains(e.reason) || state.isEmpty) return const Failure(CancelledException());
        final next = await _live.post(LiveEndpoints.oidcScopeRejected, body: {'durumToken': state}, parse: Json.map);
        if (next case Failure(:final error)) return Failure(error);
        final retry = authorizeUrlOf(next.dataOrNull);
        if (retry case Failure(:final error)) return Failure(error);
        current = retry.dataOrNull!;
      }
    }
  }

  static const _scopeErrors = {'invalid_scope', 'invalid_request'};

  /// Sunucunun verdiği yetkilendirme adresi Bursa Hesabı'na (`https` + [ApiConfig.isBursaHesap]) ait değil: pencere
  /// açılmaz (kişi şifresini başka bir sayfaya yazmasın). Giriş paneli bunu ayrı mesajla gösterir.
  static const unsafeRedirectCode = oidcUnsafeRedirectCode;

  /// `MerkeziGirisBaslangiciDto {redirectUrl}` → pencerede açılacak adres. Adres yoksa [ParseException]; https değilse
  /// ya da Bursa Hesabı alanında değilse [unsafeRedirectCode].
  @visibleForTesting
  static ApiResult<Uri> authorizeUrlOf(Map<String, dynamic>? body) {
    final raw = (body?['redirectUrl'] as String?)?.trim() ?? '';
    final url = Uri.tryParse(raw);
    if (raw.isEmpty || url == null) return const Failure(ParseException('redirectUrl yok'));
    if (url.scheme != 'https' || !ApiConfig.isBursaHesap(url)) return const Failure(ForbiddenException(code: unsafeRedirectCode));
    return Success(url);
  }

  /// `callback {kod, durumToken}` → jetonlar cihaza → profil (ad/soyad) → oturum.
  Future<ApiResult<AuthSession>> _complete(OidcReturn ret) async {
    final tokens = await _live.post(
      LiveEndpoints.oidcCallback,
      body: {'kod': ret.code, 'durumToken': ret.state, 'cihazTipi': _deviceType, 'cihazAdi': _deviceName},
      parse: Json.map,
    );
    if (tokens case Failure(:final error)) return Failure(error);
    final t = tokens.dataOrNull!;
    final access = t['accessToken'] as String?, refresh = t['refreshToken'] as String?;
    if (access == null || refresh == null) return const Failure(ParseException('TokenYaniti eksik'));
    try {
      await _secure.saveTokens(
        access: access,
        refresh: refresh,
        accessExpiry: DateTime.tryParse(t['accessTokenBitis'] as String? ?? ''),
        sessionId: t['oturumId'] as String?,
      );
    } on Object {
      // Depo temizlenip yeniden denendiği hâlde yazılamadı: oturum kurulmaz (giriş ekranı uyarıyı gösterir).
      return const Failure(StorageException());
    }

    // Profil: ad/soyad oturum başlığı için (VatandasDto: id, ad, soyad, avatarUrl).
    final me = await _live.get(LiveEndpoints.profile, parse: Json.map);
    final p = me.dataOrNull ?? const <String, dynamic>{};
    return Success(
      AuthSession(
        accessToken: access,
        refreshToken: refresh,
        user: AuthUser(
          id: (p['id'] ?? '') as String,
          firstName: (p['ad'] ?? '') as String,
          lastName: (p['soyad'] ?? '') as String,
          avatarUrl: ProfileMappers.avatarUrl(p['avatarUrl']),
        ),
      ),
    );
  }

  /// Oturumu sunucuda kapatır ve merkezin bu cihazdaki oturumunu (giriş penceresinin çerezleri) siler: sonraki
  /// giriş şifre sorar, başka biri bu cihazda önceki hesapla şifresiz giremez. Sunucunun döndürdüğü merkez çıkış
  /// adresi (`cikisAdresi`) açılmaz; merkezin oturumu yalnız pencerenin çerezinde.
  ///
  /// Çıkış ucu `[Authorize]`'dır ve `auth/*` yolları jeton yenilemez (gövdedeki yenileme jetonu istek sürerken dönerse
  /// çıkış geçersiz kalırdı). Erişim jetonu bitmişse ilk deneme 401 alır: sıradan bir okuma ([LiveEndpoints.profile])
  /// jetonu yeniler (istek öncesi ya da 401 sonrası), çıkış güncel yenileme jetonuyla bir kez daha denenir. Yenileme
  /// reddedilirse sunucu oturumu zaten kapalıdır.
  ///
  /// Veli bağlamış çocuk oturumunda (`KOD`/`ATA`) sunucu düz çıkışı 403 `cocuk.cikis_onayi_gerekli` ile reddeder:
  /// [ChildLogoutApprovalRequired] fırlatılır, çağıran yerel oturumu silmez (çıkış PIN/veli onayı ekranından).
  @override
  Future<void> signOutRemote() async {
    try {
      var result = await _logoutCall();
      if (result case Failure(error: UnauthorizedException())) {
        final warm = await _live.get(LiveEndpoints.profile, parse: Json.ignore);
        if (warm is Success) result = await _logoutCall();
      }
      if (result case Failure(:final error) when ChildProfileCodes.isLogoutApprovalRequired(error)) {
        throw const ChildLogoutApprovalRequired();
      }
    } finally {
      await _browser.signOut();
    }
  }

  /// `POST auth/bursa-hesap/cikis {refreshToken}`; jeton yoksa (oturum zaten kapalı) istek atılmaz → null.
  Future<ApiResult<Map<String, dynamic>>?> _logoutCall() async {
    final refresh = await _secure.refreshToken;
    if (refresh == null) return null;
    return _live.post(LiveEndpoints.oidcLogout, body: {'refreshToken': refresh}, parse: Json.map);
  }

  /// `POST auth/bursa-hesap/cocuklar/yenile {refreshToken}` → `CocukProfiliDto[]`: sunucu merkezden çocukları çekip
  /// eşitler. Gövdedeki jeton uygulamanın kendi yenileme jetonudur; `auth/*` yolu istek öncesi yenilenmediğinden
  /// çağıran önce normal bir istekle erişim jetonunu tazelemelidir. 422 `merkezi_kimlik.yeniden_giris`: merkezdeki
  /// oturum yenilenemedi, kişi yeniden giriş yapmalı. 200, merkez listesi alınamadıysa saklı listeyi döndürebilir.
  @override
  Future<ApiResult<List<ChildProfile>>> syncChildren() async {
    final refresh = await _secure.refreshToken;
    if (refresh == null) return const Failure(UnauthorizedException());
    return _live.post(LiveEndpoints.childrenSync, body: {'refreshToken': refresh}, parse: (d) => Json.list(d, ProfileMappers.child));
  }

  @override
  Future<ApiResult<AuthSession>> login(LoginRequest request) async => const Failure(_onlyCentral);
  @override
  Future<ApiResult<AuthSession>> biometricLogin({String? deviceId}) async => const Failure(_onlyCentral);
  @override
  Future<ApiResult<OtpChallenge>> sendOtp(String phone, {bool resend = false}) async => const Failure(_onlyCentral);
  @override
  Future<ApiResult<OtpVerification>> verifyOtp(String phone, String code) async => const Failure(_onlyCentral);
  @override
  Future<ApiResult<MernisResult>> verifyMernis({required String tckn, required String birthDate}) async => const Failure(_onlyCentral);
  @override
  Future<ApiResult<AuthSession>> register(RegisterRequest request, {String? idempotencyKey}) async => const Failure(_onlyCentral);
  @override
  Future<ApiResult<void>> forgotPassword(LoginMethod method, String identifier) async => const Failure(_onlyCentral);
  @override
  Future<ApiResult<void>> requestParentConsent({required String tckn, required String birthDate, required String parentPhone}) async =>
      const Failure(_onlyCentral);

  /// Canlıda "ilk gün" görevi yok (BUAN mock'ta) → boş liste.
  @override
  Future<ApiResult<List<FirstDayTask>>> firstDayTasks() async => const Success([]);

  static String get _deviceType {
    if (kIsWeb) return 'WEB';
    if (Platform.isAndroid) return 'ANDROID';
    if (Platform.isIOS) return 'IOS';
    return 'WEB';
  }

  static String get _deviceName => kIsWeb ? 'Web' : Platform.operatingSystem;
}
