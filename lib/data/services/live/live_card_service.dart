import 'dart:async';
import 'dart:convert';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/card_palette.dart';
import '../../models/card/digital_card.dart';
import '../card_service.dart';
import 'mappers/member_card_mappers.dart';

/// Kartım = canlı `POST kartim/kod`: kişiye bağlı, kısa ömürlü, tek kullanımlık QR kodu + 6 haneli kısa kod. Eğitmen
/// yoklama ekranında okutunca kart sahibinin (ya da çocuğunun) o dersteki kaydına yoklama yazılır.
/// Kart yüzü profilden; "üye no" ve BUAN seviyesi canlıda yok (ekranda gizlenir). "QR Okut" (BUAN check-in) yok.
class LiveCardService extends CardService {
  LiveCardService(super.live) : _live = live;

  final DioClient _live;

  @override
  Future<ApiResult<DigitalCard>> card() =>
      _live.get(LiveEndpoints.profile, parse: (d) => MemberCardMappers.card(Json.map(d)), cacheKey: 'live.card');

  /// Uç sunucuda yoksa (404, eski sürüm) [UnavailableException]. Yazılınca profil yeniden okunur: çevrimdışı açılışta
  /// kart önbellekteki eski renge dönmesin.
  @override
  Future<ApiResult<void>> setColor(CardColor color) async {
    final r = await _live.put(LiveEndpoints.profileCardColor, body: {'kartRengi': color.code}, parse: Json.ignore);
    if (r is Success<void>) unawaited(card());
    return switch (r) {
      Failure(error: NotFoundException()) => const Failure(UnavailableException()),
      _ => r,
    };
  }

  /// `kartim/kod` kapalıysa (404) [UnavailableException]: Kartım genel hata ve "Tekrar dene" gösterir; uç açılınca
  /// uygulama güncellemesi gerekmeden (bir sonraki açılışta) çalışır.
  @override
  Future<ApiResult<CardToken>> token() async {
    final r = await _live.post(
      LiveEndpoints.cardCode,
      body: const <String, dynamic>{},
      parse: (d) => MemberCardMappers.token(Json.map(d)),
    );
    return switch (r) {
      Failure(error: NotFoundException()) => const Failure(UnavailableException()),
      _ => r,
    };
  }

  /// Merkeze geliş (BU'AN `TESIS_GELIS`): tesiste asılı QR `{site}/merkez-giris#t=<tesis>&k=<kod>` taşır; konum ve
  /// doğruluğu zorunlu (konum alınamadıysa [GeoPoint.requiredCode], istek gitmez). Tesis başına günde bir giriş
  /// (409 `tesis_girisi.bugun_geldin`); puan birkaç dakikada gelir.
  @override
  Future<ApiResult<QrCheckInResult>> checkIn({required String rotatingToken, GeoPoint? geo, String? idempotencyKey}) async {
    final qr = parseFacilityQr(rotatingToken);
    if (qr == null) return const Failure(ValidationException(code: 'tesis_girisi.kod_gecersiz'));
    if (geo == null) return const Failure(ValidationException(code: GeoPoint.requiredCode));
    return _live.post(
      LiveEndpoints.facilityCheckIn,
      body: {'tesisId': qr.facilityId, 'kod': qr.code, 'enlem': geo.lat, 'boylam': geo.lng, 'dogruluk': geo.accuracy ?? 100.0},
      parse: (d) {
        final j = Json.map(d);
        final points = j['buanPuani'];
        return QrCheckInResult(
          placeId: j['tesisId'] as String?,
          placeName: (j['tesisAdi'] as String?) ?? '',
          buan: points is num ? points.toInt() : 0,
        );
      },
    );
  }

  /// QR içeriği: adresin parçası (`#t=…&k=…`), sorgusu ya da `{"tesisId","kod"}` JSON'u; tanınmazsa null.
  static ({String facilityId, String code})? parseFacilityQr(String raw) {
    final s = raw.trim();
    Map<String, String> params;
    if (s.startsWith('{')) {
      try {
        final j = Json.map(jsonDecode(s));
        params = {'t': '${j['tesisId'] ?? ''}', 'k': '${j['kod'] ?? ''}'};
      } on Object {
        return null;
      }
    } else {
      final uri = Uri.tryParse(s);
      if (uri == null) return null;
      final fragment = uri.fragment.isNotEmpty ? Uri.splitQueryString(uri.fragment) : const <String, String>{};
      params = {...uri.queryParameters, ...fragment};
    }
    final t = params['t']?.trim() ?? '', k = params['k']?.trim() ?? '';
    return t.isEmpty || k.isEmpty ? null : (facilityId: t, code: k);
  }
}
