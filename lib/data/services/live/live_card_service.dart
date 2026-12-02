import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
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

  /// `kartim/kod` canlıda henüz yoksa (404) [UnavailableException]: Kartım "Çok yakında" gösterir; uç yayınlanınca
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

  @override
  Future<ApiResult<QrCheckInResult>> checkIn({required String rotatingToken, GeoPoint? geo, String? idempotencyKey}) async =>
      const Failure(UnavailableException());
}
