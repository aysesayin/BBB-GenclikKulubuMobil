import 'package:flutter/foundation.dart';

import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/dio_client.dart';
import '../models/auth/auth_session.dart';
import '../models/profile/child_link.dart';
import 'live/mappers/child_link_mapper.dart';

/// Cihaz bağlama uzak veri kaynağı (sözleşme `mobil-cocuk-profili.md` §3). Canlısı `LiveChildLinkService`.
///
/// Mock fixture'ları (`assets/mock/`):
/// - `consent-texts.child-profile.json`: aydınlatma metni (yalnız örnek; canlıda panelden gelir).
/// - `users.me.children._.link-code.post.json`: kod + QR yükü. Geri sayım denenebilsin diye `sonGecerlilik` mock'ta
///   istek anından 5 dakika sonraya çekilir.
/// - `child-session.link.post.json`, `child-session.assign.post.json`: çocuk token'ı + çocuk kullanıcısı. Başarıdan
///   sonra erişim çocuk fixture'ını okur ([MockChildSession]).
/// - Hata yolları özel kodlarla: [mockInvalidCode] → `kod_gecersiz`, [mockAttemptsCode] → `deneme_asildi`,
///   [mockDeviceLimitCode] → `cihaz_siniri` (cihaz listesiyle). Her biri kendi `child-session.link-*.post.json`
///   dosyasını okur (gerçek hata zarfı ayrıştırılır).
class ChildLinkService {
  ChildLinkService(this._client, {DateTime Function()? clock}) : _clock = clock ?? (() => DateTime.now().toUtc());

  final DioClient _client;
  final DateTime Function() _clock;

  static const mockInvalidCode = '000000';
  static const mockAttemptsCode = '111111';
  static const mockDeviceLimitCode = '222222';
  static const codeLifetime = Duration(minutes: 5);

  /// `GET onay-metinleri/cocuk-profili` (anonim). 404 / 422 `cocuk.aydinlatma_yok`: özellik kapalı.
  Future<ApiResult<ChildConsentText>> consentText() =>
      _client.get(ApiEndpoints.childConsentText, parse: (d) => ChildLinkMapper.consentText(Json.map(d)));

  /// `POST cocuklar/{cocukId}/baglama-kodu {veliBeyani: true, onayMetniId}`.
  Future<ApiResult<ChildLinkCode>> createLinkCode({required String childId, required String consentTextId}) async {
    final r = await _client.post(
      ApiEndpoints.childLinkCode(childId),
      body: {'veliBeyani': true, 'onayMetniId': consentTextId},
      parse: (d) => ChildLinkMapper.linkCode(Json.map(d)),
    );
    return switch (r) {
      Success(:final data) => Success(
        ChildLinkCode(code: data.code, linkId: data.linkId, qrPayload: data.qrPayload, expiresAt: _clock().add(codeLifetime)),
      ),
      Failure(:final error) => Failure(error),
    };
  }

  /// `POST cocuk-oturumu/bagla {kod, baglamaId?, cihazTipi, cihazAdi}`; giriş istemez.
  Future<ApiResult<ChildSessionTokens>> link({
    required String code,
    String? linkId,
    required String deviceType,
    required String deviceName,
  }) async {
    final path = switch (code) {
      mockInvalidCode => '${ApiEndpoints.childLink}-invalid',
      mockAttemptsCode => '${ApiEndpoints.childLink}-attempts',
      mockDeviceLimitCode => '${ApiEndpoints.childLink}-device-limit',
      _ => ApiEndpoints.childLink,
    };
    final r = await _client.post(
      path,
      body: {'kod': code, 'baglamaId': ?linkId, 'cihazTipi': deviceType, 'cihazAdi': deviceName},
      parse: (d) => ChildLinkMapper.tokens(Json.map(d)),
    );
    if (r is Success) MockChildSession.active = true;
    return r;
  }

  /// `POST cocuk-oturumu/ata {cocukId, refreshToken, cihazAdi: null, veliBeyani: true, onayMetniId}` (veli token'ı).
  Future<ApiResult<ChildSessionTokens>> assign({
    required String childId,
    required String refreshToken,
    required String consentTextId,
  }) async {
    final r = await _client.post(
      ApiEndpoints.childAssign,
      body: {'cocukId': childId, 'refreshToken': refreshToken, 'cihazAdi': null, 'veliBeyani': true, 'onayMetniId': consentTextId},
      parse: (d) => ChildLinkMapper.tokens(Json.map(d)),
    );
    if (r is Success) MockChildSession.active = true;
    return r;
  }

  /// Yeni oturumun kullanıcısı (oturum başlığı). Mock: `/users/me`.
  Future<ApiResult<AuthUser>> currentUser() => _client.get(ApiEndpoints.me, parse: (d) => AuthUser.fromJson(Json.map(d)));
}

/// Mock: bu çalıştırmada kod ya da atamayla çocuk oturumu açıldı mı. Açıksa erişim (`ChildProfileService.access`)
/// çocuk fixture'ını okur; oturum kapanınca DI sıfırlar. Canlıda kullanılmaz.
abstract final class MockChildSession {
  static bool active = false;

  @visibleForTesting
  static void reset() => active = false;
}
