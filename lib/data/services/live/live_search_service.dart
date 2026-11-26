import 'package:dio/dio.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/search/search_result.dart';
import '../search_service.dart';
import 'mappers/content_mappers.dart';
import 'mappers/place_mappers.dart';

/// Canlı API'de tek arama ucu yok: `programlar?arama=` (etkinlik) + `tesisler?arama=` (yer)
/// birleştirilir. Fırsat / ödül türleri canlıda yok → gelmez. Popüler etiket ucu yok → boş.
class LiveSearchService extends SearchService {
  LiveSearchService(super.live) : _live = live;

  final DioClient _live;

  static const pageSize = 50;

  @override
  Future<ApiResult<List<SearchResult>>> search(String query, {List<String>? types, CancelToken? cancelToken}) async {
    final wanted = types == null || types.isEmpty ? const {'event', 'place'} : types.toSet();
    final results = <SearchResult>[];

    if (wanted.contains('event')) {
      final r = await _live.get(
        LiveEndpoints.programs,
        query: {'arama': query, 'tip': ContentMappers.eventCategoryType, 'sayfa': 1, 'boyut': pageSize},
        parse: (d) => Json.list(d, ContentMappers.programSearchResult),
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
    return Success(results);
  }

  @override
  Future<ApiResult<List<String>>> popular() async => const Success([]);
}
