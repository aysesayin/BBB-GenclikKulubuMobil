import 'package:dio/dio.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/search/search_response.dart';
import '../../models/search/search_result.dart';
import '../search_service.dart';
import 'mappers/content_mappers.dart';
import 'mappers/site_content_mappers.dart';

/// Canlı genel arama (site ile aynı uç, backend `docs/entegrasyon/mobil-arama.md`): `GET arama` (anonim; kategorisiz
/// her gruptan ilk 5, kategoriyle sayfalı), `GET arama/populer` (sık arananlar), `POST arama/tiklama` (sonuca dokunma,
/// en iyi çaba). Sorgu metni saklanmaz ve uygulama analitiğine gitmez. `dil` verilmez: sunucu `Accept-Language`
/// (uygulama dili) ile arar.
class LiveSearchService extends SearchService {
  LiveSearchService(super.live) : _live = live;

  final DioClient _live;

  /// Sunucunun sınırları (`limit` 1–24, `atla` ≤ 480).
  static const maxLimit = 24, maxOffset = 480;

  @override
  Future<ApiResult<SearchResponse>> grouped(
    String query, {
    String? category,
    int offset = 0,
    int limit = SearchService.groupPageSize,
    bool countAsPage = false,
    CancelToken? cancelToken,
  }) {
    final cat = category != null && SearchCategories.isKnown(category) ? category : null;
    return _live.get(
      LiveEndpoints.search,
      query: {
        'q': query.trim(),
        if (cat != null) ...{
          'kategori': cat,
          'limit': limit.clamp(1, maxLimit),
          if (offset > 0) 'atla': offset.clamp(0, maxOffset),
        },
        if (countAsPage) 'niyet': 'SAYFA',
      },
      parse: (d) => SiteContentMappers.searchResponse(Json.map(d)),
      cancelToken: cancelToken,
    );
  }

  /// Eski düz liste sözleşmesi: kategorisiz arama, [types] (mock tür adları) süzgeci istemcide.
  @override
  Future<ApiResult<List<SearchResult>>> search(String query, {List<String>? types, CancelToken? cancelToken}) async {
    final r = await grouped(query, cancelToken: cancelToken);
    final wanted = types?.toSet() ?? const <String>{};
    return r.map((res) => [...res.items.where((i) => wanted.isEmpty || wanted.contains(i.type.name))]);
  }

  /// Sonuca dokunma: yalnız sorgu ve grup kodu gider (hedef yol, kimlik gitmez); 204, hata yutulur.
  @override
  Future<void> reportClick({required String query, required String category, bool countAsPage = false}) async {
    if (!SearchCategories.isKnown(category) || query.trim().length < 2) return;
    await _live.post(
      LiveEndpoints.searchClick,
      body: {'sorgu': query.trim(), 'kategori': category, if (countAsPage) 'niyet': 'SAYFA'},
      parse: Json.ignore,
    );
  }

  /// `/programlar/{slug}` sonucu: seans ekranı için kimlik `programlar/slug/{slug}`'dan (`detay.id`). Kimliksiz yanıt
  /// [NotFoundException]; bağlantı hatası olduğu gibi döner. Çevrilen ad saklanır: bağlantısızken daha önce açılmış
  /// program önbellekten çözülür (seans ekranı da kendi önbelleğine düşer).
  @override
  Future<ApiResult<String>> programIdForSlug(String slug) async {
    if (_guid.hasMatch(slug)) return Success(slug);
    final r = await _live.get(
      LiveEndpoints.programBySlug(slug),
      parse: (d) => ContentMappers.str(ContentMappers.programBySlug(Json.map(d))['id']),
      cacheKey: 'live.programId.$slug',
    );
    return switch (r) {
      Success(:final data, :final fromCache) when data.isNotEmpty => Success(data, fromCache: fromCache),
      Success() => const Failure(NotFoundException()),
      Failure(:final error) => Failure(error),
    };
  }

  /// Sık arananlar (sabitlenenler + çok arananlar). Boş ya da hata → bölüm çizilmez (yer tutucu yok).
  @override
  Future<ApiResult<List<String>>> popular() async {
    final r = await _live.get(
      LiveEndpoints.searchPopular,
      query: const {'limit': popularLimit},
      parse: (d) => <String>{
        for (final q in (Json.map(d)['sorgular'] as List?) ?? const [])
          if (ContentMappers.str(q).trim().length >= 2) ContentMappers.str(q).trim(),
      }.toList(),
    );
    return Success(r.dataOrNull ?? const []);
  }

  static const popularLimit = 8;

  static final _guid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
}
