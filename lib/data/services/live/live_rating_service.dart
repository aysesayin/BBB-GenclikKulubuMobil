import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/utils/server_time.dart';
import '../../models/profile/my_rating.dart';
import '../../models/ratings/public_rating.dart';
import '../rating_service.dart';
import 'mappers/catalog_mappers.dart';
import 'mappers/content_mappers.dart';

/// Canlı değerlendirmeler: `GET degerlendirme/{hedefTipi}/{hedefId}?sayfa&boyut` (herkese açık),
/// `POST degerlendirme/{id}/begen` → `BegeniSonucu`, `POST degerlendirme/{id}/bildir` → `DegerlendirmeSonucu`.
/// Tesis ekranı slug ile açılır; uç kimlik ister → slug `tesisler/{slug}` yanıtından (yer detayıyla aynı önbellek
/// anahtarı) kimliğe çevrilir.
class LiveRatingService extends RatingService {
  LiveRatingService(this._live);

  final DioClient _live;
  final _idBySlug = <String, String>{};

  @override
  Future<ApiResult<RatingPage>> list(RatingTarget target, String targetId, {int page = 1, int size = 10}) async {
    final id = await _resolve(target, targetId);
    if (id case Failure(:final error)) return Failure(error);
    return _live.get(
      LiveEndpoints.ratings(target.code, id.dataOrNull!),
      query: {'sayfa': page, 'boyut': size},
      parse: (d) => ratingPage(Json.map(d)),
    );
  }

  @override
  Future<ApiResult<RatingLikeResult>> like(String ratingId) async {
    final r = await _live.post(LiveEndpoints.ratingLike(ratingId), parse: Json.map);
    return switch (r) {
      Failure(:final error) => Failure(error),
      Success(:final data) when data['basarili'] == false => Failure(_rejected(data)),
      Success(:final data) => Success(
        RatingLikeResult(liked: data['begenildi'] == true, helpfulCount: (data['faydaliSayisi'] as num?)?.toInt() ?? 0),
      ),
    };
  }

  @override
  Future<ApiResult<void>> report(String ratingId) async {
    final r = await _live.post(LiveEndpoints.ratingReport(ratingId), parse: Json.map);
    return switch (r) {
      Failure(:final error) => Failure(error),
      Success(:final data) when data['basarili'] == false => Failure(_rejected(data)),
      Success() => const Success(null),
    };
  }

  static AppException _rejected(Map<String, dynamic> d) =>
      ValidationException(code: ContentMappers.str(d['hataKodu'], 'degerlendirme.reddedildi'), serverMessage: d['mesaj'] as String?);

  Future<ApiResult<String>> _resolve(RatingTarget target, String id) async {
    if (target != RatingTarget.facility || CatalogMappers.isGuid(id)) return Success(id);
    if (_idBySlug[id] case final known?) return Success(known);
    // Tesis sayfası detayı az önce aynı anahtarla sakladı: slug'ın GUID'i değişmez, ikinci kez istenmez.
    final saved = _live.cached('place.$id', parse: (d) => ContentMappers.str(Json.map(d)['id']));
    if (saved != null && saved.isNotEmpty) return Success(_idBySlug[id] = saved);
    final r = await _live.get(LiveEndpoints.facility(id), parse: (d) => ContentMappers.str(Json.map(d)['id']), cacheKey: 'place.$id');
    if (r case Success(:final data) when data.isNotEmpty) return Success(_idBySlug[id] = data);
    return switch (r) {
      Failure(:final error) => Failure(error),
      Success() => const Failure(NotFoundException()),
    };
  }

  /// `DegerlendirmeListesi` → [RatingPage].
  static RatingPage ratingPage(Map<String, dynamic> j) => RatingPage(
    average: (j['ortalama'] as num?)?.toDouble() ?? 0,
    total: (j['toplamDegerlendirme'] as num?)?.toInt() ?? 0,
    items: [for (final r in (j['degerlendirmeler'] as List?) ?? const []) rating((r as Map).cast<String, dynamic>())],
  );

  /// `HerkeseAcikDegerlendirme {id, yazarAdi, puan, yorum, anonimMi, faydaliSayisi, olusturmaAni}`.
  static PublicRating rating(Map<String, dynamic> j) {
    final anonymous = j['anonimMi'] == true;
    final author = ContentMappers.str(j['yazarAdi']).trim();
    final comment = ContentMappers.str(j['yorum']).trim();
    return PublicRating(
      id: ContentMappers.str(j['id']),
      score: ((j['puan'] as num?)?.toInt() ?? 0).clamp(0, 5),
      author: anonymous || author.isEmpty ? null : author,
      comment: comment.isEmpty ? null : comment,
      anonymous: anonymous,
      helpfulCount: (j['faydaliSayisi'] as num?)?.toInt() ?? 0,
      createdAt: parseAn(j['olusturmaAni']),
    );
  }
}
