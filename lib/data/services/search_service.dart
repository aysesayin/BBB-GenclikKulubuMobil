import 'package:dio/dio.dart';

import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/dio_client.dart';
import '../../core/utils/formatters.dart';
import '../models/search/search_response.dart';
import '../models/search/search_result.dart';

/// Tek arama: fırsat / etkinlik / yer / tesis (mock sözleşmesi). Canlıda [LiveSearchService] `GET arama`.
class SearchService {
  SearchService(this._client);

  final DioClient _client;

  Future<ApiResult<List<SearchResult>>> search(String query, {List<String>? types, CancelToken? cancelToken}) => _client.get(
    ApiEndpoints.search,
    query: {'q': query, if (types != null && types.isNotEmpty) 'types': types.join(',')},
    parse: (d) => Json.list(d, SearchResult.fromJson),
    cancelToken: cancelToken,
  );

  /// Gruplu arama. [category] verilmezse her gruptan ilk sonuçlar (özet), verilirse yalnız o grup, [offset]/[limit]
  /// ile sayfalı. [countAsPage]: sonuç ekranı açılışı (canlıda `niyet=SAYFA`, Arama raporunda sayılır).
  /// Mock: [search] sonucu türden türetilen gruplara bölünür.
  Future<ApiResult<SearchResponse>> grouped(
    String query, {
    String? category,
    int offset = 0,
    int limit = groupPageSize,
    bool countAsPage = false,
    CancelToken? cancelToken,
  }) async {
    final r = await search(query, cancelToken: cancelToken);
    // Mock sorguyu yok sayar: istemcide süzülür.
    final q = trLower(query.trim());
    return r.map((items) {
      final groups = <String, List<SearchResult>>{};
      for (final i in items.where((e) => q.isEmpty || trLower('${e.title} ${e.subtitle}').contains(q))) {
        groups.putIfAbsent(SearchCategories.of(i), () => []).add(i);
      }
      return SearchResponse(
        groups: [
          for (final c in SearchCategories.all)
            if (groups[c] case final list? when category == null || category == c)
              SearchGroupData(
                category: c,
                total: list.length,
                items: category == null ? list.take(summaryPerGroup).toList() : list.skip(offset).take(limit).toList(),
              ),
        ],
      );
    });
  }

  /// Sonuca dokunma (canlıda Arama raporu, `POST arama/tiklama`). Mock'ta yok.
  Future<void> reportClick({required String query, required String category, bool countAsPage = false}) async {}

  /// Adres adıyla (slug) gelen programın kimliği (seans ekranı kimlik ister). Mock'ta slug kimliktir.
  Future<ApiResult<String>> programIdForSlug(String slug) async => Success(slug);

  Future<ApiResult<List<String>>> popular() => _client.get(
    ApiEndpoints.searchPopular,
    parse: (d) => [for (final e in (d is Map ? d['items'] : d) as List? ?? const []) e.toString()],
    cacheKey: 'search.popular',
  );

  /// Kategorisiz aramada grup başına sonuç (sunucuyla aynı).
  static const summaryPerGroup = 5;

  /// Kategori sekmesinde sayfa boyu (site `ARAMA_SAYFA_BOYU`).
  static const groupPageSize = 12;
}
