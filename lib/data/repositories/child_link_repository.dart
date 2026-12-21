import 'package:flutter/foundation.dart';

import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../../core/network/child_profile_codes.dart';
import '../../core/session/session_controller.dart';
import '../../core/storage/secure_storage.dart';
import '../models/auth/auth_session.dart';
import '../models/profile/child_link.dart';
import '../services/child_link_service.dart';

/// Cihaz bağlama (sözleşme `mobil-cocuk-profili.md` §3): velinin kodu/QR'ı, çocuğun cihazının kodla bağlanması ve
/// "Bu cihazı çocuğa ata". Başarılı bağlama ve atama cihazdaki oturumu çocuk oturumuyla değiştirir.
abstract interface class ChildLinkRepository {
  /// Aydınlatma metni; 404 / 422 `cocuk.aydinlatma_yok` → özellik kapalı ([isFeatureOff]).
  Future<ApiResult<ChildConsentText>> consentText();

  /// Veli: kod + QR yükü (eskisi geçersizleşir).
  Future<ApiResult<ChildLinkCode>> createLinkCode({required String childId, required String consentTextId});

  /// Çocuğun cihazı (oturum kapalıyken): kodla (yalnız [code]) ya da QR'la ([linkId] + [code]) bağlanır. Başarıda
  /// jetonlar yazılır, kullanıcı okunur, oturum açılır (push kaydı girişteki gibi oturum dinleyicisinden) ve erişim
  /// yenilenir. Oturum açıkken istek atılmaz: 409 `cocuk.oturum_acik`.
  Future<ApiResult<void>> linkThisDevice({required String code, String? linkId});

  /// Veli: bu cihazı çocuğa verir. Başarıda velinin jetonları ve kişiye bağlı önbellekleri silinir (sunucu çıkışı
  /// çağrılmaz; velinin oturumu sunucuda zaten kapandı), push kaydı çocuk oturumuyla hemen yeniden açılır, çocuğun
  /// kullanıcısı ve erişimi okunur.
  Future<ApiResult<void>> assignThisDevice({required String childId, required String consentTextId});
}

/// Bağlama özelliği kapalı mı (kurum aydınlatma metnini yayımlamadı): düğmeler gizlenir.
bool isChildLinkFeatureOff(AppException e) => e is NotFoundException || e.code == ChildProfileCodes.disclosureMissing;

class ChildLinkRepositoryImpl implements ChildLinkRepository {
  ChildLinkRepositoryImpl(
    this._service, {
    required SecureStorage secure,
    required SessionController session,
    required Future<void> Function() refreshAccess,
    required Future<void> Function({String? refreshToken}) reRegisterPush,
    Future<void> Function()? clearBrowserSession,
    Future<String> Function()? modelName,
    String? deviceName,
    String? deviceType,
  }) : _secure = secure,
       _session = session,
       _refreshAccess = refreshAccess,
       _reRegisterPush = reRegisterPush,
       _clearBrowserSession = clearBrowserSession,
       _modelName = modelName,
       _deviceName = deviceName,
       _deviceType = deviceType;

  final ChildLinkService _service;
  final SecureStorage _secure;
  final SessionController _session;
  final Future<void> Function() _refreshAccess;
  final Future<void> Function({String? refreshToken}) _reRegisterPush;
  final Future<void> Function()? _clearBrowserSession;
  final Future<String> Function()? _modelName;
  final String? _deviceName, _deviceType;

  static const sessionInvalidCode = 'oturum.gecersiz';

  /// `cihazTipi`: mobilde `IOS` ya da `ANDROID` (token `kanal=MOBIL`).
  String get deviceType => _deviceType ?? (defaultTargetPlatform == TargetPlatform.iOS ? 'IOS' : 'ANDROID');

  /// `cihazAdi`: cihaz modeli (DI `device_info_plus`'tan verir, ör. "Pixel 7"); kişi adı hiçbir zaman (velinin cihaz
  /// listesinde görünür). Model okunamazsa platform adıyla genel ad. En çok 100 karakter.
  String get deviceName {
    final given = _deviceName?.trim() ?? '';
    final name = (given.isNotEmpty ? given : (defaultTargetPlatform == TargetPlatform.iOS ? 'iOS cihaz' : 'Android cihaz')).trim();
    return name.length > 100 ? name.substring(0, 100) : name;
  }

  @override
  Future<ApiResult<ChildConsentText>> consentText() => _service.consentText();

  @override
  Future<ApiResult<ChildLinkCode>> createLinkCode({required String childId, required String consentTextId}) =>
      _service.createLinkCode(childId: childId, consentTextId: consentTextId);

  @override
  Future<ApiResult<void>> linkThisDevice({required String code, String? linkId}) async {
    if (_session.isAuthenticated) return const Failure(ConflictException(code: ChildProfileCodes.sessionOpen));
    final name = await _resolveName();
    final r = await _service.link(code: code, linkId: linkId, deviceType: deviceType, deviceName: name);
    if (r case Failure(:final error)) return Failure(error);
    final tokens = r.dataOrNull!;
    if (await _save(tokens) case final AppException error) return Failure(error);
    final user = await _userOf(tokens);
    await _session.signIn(accessToken: tokens.accessToken, refreshToken: tokens.refreshToken, user: user.toSessionUser());
    await _session.markOnboardingSeen();
    await _refreshAccess();
    return const Success(null);
  }

  @override
  Future<ApiResult<void>> assignThisDevice({required String childId, required String consentTextId}) async {
    final refresh = await _secure.refreshToken;
    if (refresh == null || refresh.isEmpty) return const Failure(UnauthorizedException(code: sessionInvalidCode));
    final r = await _service.assign(childId: childId, refreshToken: refresh, consentTextId: consentTextId);
    if (r case Failure(:final error)) return Failure(error);
    final tokens = r.dataOrNull!;
    // Velinin jetonları yerine çocuğunki; velinin refresh token'ı artık çalışmaz.
    if (await _save(tokens) case final AppException error) return Failure(error);
    final user = await _userOf(tokens);
    // Velinin kişiye bağlı önbellekleri (API yanıtları, `user.*`: erişim, oturum kaydı) çıkıştaki gibi silinir; çıkış
    // kancaları çalışmaz, sunucu çıkışı çağrılmaz.
    await _session.replaceSession(accessToken: tokens.accessToken, refreshToken: tokens.refreshToken, user: user.toSessionUser());
    // Velinin Bursa Hesabı pencere çerezleri: çocuk bu cihazda velinin hesabıyla şifresiz giremesin.
    try {
      await _clearBrowserSession?.call();
    } on Object catch (e) {
      debugPrint('[child-link] browser: $e');
    }
    // Sunucu velinin push kaydını sildi: çocuk oturumuyla hemen yeniden kaydet (`X-Mevcut-Refresh-Token`).
    try {
      await _reRegisterPush(refreshToken: tokens.refreshToken);
    } on Object catch (e) {
      debugPrint('[child-link] push: $e');
    }
    await _refreshAccess();
    return const Success(null);
  }

  /// Jetonları güvenli depoya yazar (yenilemedeki gibi bitiş ve oturum kimliğiyle); yazılamazsa [StorageException].
  Future<AppException?> _save(ChildSessionTokens t) async {
    try {
      await _secure.saveTokens(access: t.accessToken, refresh: t.refreshToken, accessExpiry: t.accessExpiry, sessionId: t.sessionId);
      return null;
    } on Object {
      return const StorageException();
    }
  }

  /// Yeni oturumun kullanıcısı (oturum başlığı; yeni jetonla okunur). Profil okunamazsa girişteki gibi boş adla devam
  /// edilir (sonraki açılışta profil ekranı tazeler).
  Future<AuthUser> _userOf(ChildSessionTokens t) async {
    if (t.user case final user?) return user;
    return (await _service.currentUser()).dataOrNull ?? const AuthUser(id: '');
  }

  /// DI verdiyse cihaz modeli (platform kanalı; hata → genel ad).
  Future<String> _resolveName() async {
    if (_deviceName != null || _modelName == null) return deviceName;
    try {
      final model = (await _modelName()).trim();
      if (model.isNotEmpty) return model.length > 100 ? model.substring(0, 100) : model;
    } on Object catch (e) {
      debugPrint('[child-link] model: $e');
    }
    return deviceName;
  }
}
