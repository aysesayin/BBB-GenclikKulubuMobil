import 'package:dio/dio.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/search/search_result.dart';
import '../search_service.dart';
import 'mappers/content_mappers.dart';
import 'mappers/place_mappers.dart';

/// Canlı API'de tek arama ucu yok: `programlar?arama=` (etkinlik) + `tesisler?arama=` (yer) + fırsatlar
/// (`opportunities`, yönetim panelinden eklenecek; web sitesiyle aynı uç) birleştirilir. Fırsat ucu henüz
/// yayında değilse (404 / ulaşılamıyor) fırsat sonucu boş kalır, arama bozulmaz. Popüler etiket ucu yok → boş.
class LiveSearchService extends SearchService {
  LiveSearchService(super.live) : _live = live;

  final DioClient _live;

  static const pageSize = 50;

  @override
  Future<ApiResult<List<SearchResult>>> search(String query, {List<String>? types, CancelToken? cancelToken}) async {
    final wanted = types == null || types.isEmpty ? const {'event', 'place', 'opportunity'} : types.toSet();
    final results = <SearchResult>[];

    if (wanted.contains('event')) {
      final r = await _live.get(
        LiveEndpoints.programs,
        query: {'arama': query, 'tip': ContentMappers.eventCategoryType, 'sayfa': 1, 'boyut': pageSize},
        parse: (d) => Json.list(d, (j) => j).where(ContentMappers.isEventProgram).map(ContentMappers.programSearchResult).toList(),
        cancelToken: cancelToken,
      );
      if (r case Failure(:final error)) return Failure(error);
      results.addAll(r.dataOrNull!);
    }
    if (wanted.contains('place')) {
      final r = await _live.get(
        LiveEndpoints.facilities,
        query: {'arama': query, 'sayfa': 1, 'boyut': pageSize},
        parse: (d) => Json.list(d, PlaceMappers.searchResult),
        cancelToken: cancelToken,
      );
      if (r case Failure(:final error)) return Failure(error);
      results.addAll(r.dataOrNull!);
    }
    if (wanted.contains('opportunity')) results.addAll(await _opportunities(query, cancelToken));
    return Success(results);
  }

  /// Fırsat listesi (`{items|kayitlar:[…]}`) istemcide başlık / marka / kategoriye göre süzülür (sunucu arama
  /// parametresi sözleşmesi henüz belli değil). Uç yoksa ya da hata verirse boş liste.
  Future<List<SearchResult>> _opportunities(String query, CancelToken? cancelToken) async {
    final r = await _live.get(
      LiveEndpoints.opportunities,
      query: const {'page': 1, 'pageSize': pageSize, 'sayfa': 1, 'boyut': pageSize},
      parse: (d) => Json.list(d, ContentMappers.opportunitySearchResult),
      cancelToken: cancelToken,
    );
    final q = ContentMappers.fold(query);
    return [...?r.dataOrNull?.where((o) => q.isEmpty || ContentMappers.fold('${o.title} ${o.subtitle}').contains(q))];
  }

  @override
  Future<ApiResult<List<String>>> popular() async => const Success([]);
}
