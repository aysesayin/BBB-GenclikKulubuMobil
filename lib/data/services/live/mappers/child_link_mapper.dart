import '../../../../core/network/app_exception.dart';
import '../../../../core/network/child_profile_codes.dart';
import '../../../../core/utils/html_text.dart';
import '../../../models/auth/auth_session.dart';
import '../../../models/profile/child_link.dart';

/// Cihaz bağlama yanıtları (sözleşme `mobil-cocuk-profili.md` §3). Canlı ve mock aynı alan adlarını taşır.
abstract final class ChildLinkMapper {
  static String _s(Object? v) => v is String ? v : (v == null ? '' : '$v');
  static DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v)?.toUtc() : null;

  /// `OnayMetniGorunumu {id, tip, surum, baslik, icerik, yayinTarihi}`. Kimlik ya da içerik yoksa [FormatException]
  /// (boş metin onaylatılmaz).
  static ChildConsentText consentText(Map<String, dynamic> j) {
    final id = _s(j['id']).trim(), body = _s(j['icerik']).trim();
    // `icerik` temizlenmiş HTML (backend 0.44.0): `<p></p>` gibi görünür metinsiz gövde de boş sayılır.
    if (id.isEmpty || !HtmlText.hasContent(body)) throw const FormatException('onay metni eksik');
    return ChildConsentText(
      id: id,
      version: (j['surum'] as num?)?.toInt() ?? 0,
      title: _s(j['baslik']).trim(),
      body: body,
      publishedAt: _date(j['yayinTarihi']),
    );
  }

  /// `BaglamaKoduDto {kod, baglamaId, qrYuku, sonGecerlilik}`.
  static ChildLinkCode linkCode(Map<String, dynamic> j) {
    final code = _s(j['kod']), payload = _s(j['qrYuku']), expires = _date(j['sonGecerlilik']);
    if (code.isEmpty || payload.isEmpty || expires == null) throw const FormatException('bağlama kodu eksik');
    return ChildLinkCode(code: code, linkId: _s(j['baglamaId']), qrPayload: payload, expiresAt: expires);
  }

  /// `TokenYaniti {accessToken, accessTokenBitis, refreshToken, refreshTokenBitis, oturumId}`; mock `user` da taşır.
  static ChildSessionTokens tokens(Map<String, dynamic> j) {
    final access = j['accessToken'], refresh = j['refreshToken'];
    if (access is! String || access.isEmpty || refresh is! String || refresh.isEmpty) {
      throw const FormatException('TokenYaniti eksik');
    }
    final user = j['user'];
    return ChildSessionTokens(
      accessToken: access,
      refreshToken: refresh,
      accessExpiry: _date(j['accessTokenBitis']),
      sessionId: j['oturumId'] as String?,
      user: user is Map ? AuthUser.fromJson(user.cast<String, dynamic>()) : null,
    );
  }

  /// `CocukCihaziDto {oturumId, cihazTipi, cihazAdi, baglamaYolu, baglanmaAni, sonKullanim}`.
  static ChildLinkedDevice device(Map<String, dynamic> j) {
    final name = _s(j['cihazAdi']).trim();
    return ChildLinkedDevice(
      sessionId: _s(j['oturumId']),
      deviceType: _s(j['cihazTipi']),
      deviceName: name.isEmpty ? null : name,
      linkPath: j['baglamaYolu'] as String?,
      linkedAt: _date(j['baglanmaAni']),
      lastUsed: _date(j['sonKullanim']),
    );
  }

  /// 409 `cocuk.cihaz_siniri` ekleri (`cihazSiniri`, `cihazlar`); bozuk satırlar atlanır.
  static ChildDeviceLimit deviceLimit(AppException e) {
    final raw = e.extras[ChildProfileCodes.devicesExtra];
    final devices = <ChildLinkedDevice>[];
    if (raw is List) {
      for (final row in raw.whereType<Map<dynamic, dynamic>>()) {
        try {
          devices.add(device(row.cast<String, dynamic>()));
        } on Object {
          // satır okunamadı: listede gösterilmez
        }
      }
    }
    final limit = e.extras[ChildProfileCodes.deviceLimitExtra];
    return ChildDeviceLimit(limit: limit is num ? limit.toInt() : null, devices: devices);
  }
}
