import 'package:dio/dio.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/search/search_result.dart';
import '../search_service.dart';
import 'mappers/content_mappers.dart';
import 'mappers/opportunity_mappers.dart';
import 'mappers/place_mappers.dart';

/// Canlı API'de tek arama ucu yok: `programlar?arama=` (etkinlik ve kurs / havuz / kiralama programları; `kategoriTipi`
/// ile ayrılır) + `tesisler?arama=` (yer) + `firsatlar` (web sitesiyle aynı uç) birleştirilir. Fırsat ucu hata
/// verirse fırsat sonucu boş kalır, arama bozulmaz. Popüler etiketler spor dallarından.
class LiveSearchService extends SearchService {
  LiveSearchService(super.live) : _live = live;

  final DioClient _live;

  static const pageSize = 50;

  @override
  Future<ApiResult<List<SearchResult>>> search(String query, {List<String>? types, CancelToken? cancelToken}) async {
    final wanted = types == null || types.isEmpty ? const {'event', 'program', 'place', 'opportunity'} : types.toSet();
    final results = <SearchResult>[];

    // Tek istek, tip süzgeci yok: sunucu program adında arar; etkinlikler etkinlik detayına, diğerleri (kurs, havuz
    // seansı, kiralama) seans ekranına gider.
    if (wanted.contains('event') || wanted.contains('program')) {
      final r = await _live.get(
        LiveEndpoints.programs,
        query: {'arama': query, 'sayfa': 1, 'boyut': pageSize},
        parse: (d) => [
          for (final j in Json.list(d, (j) => j))
            if (ContentMappers.isEventProgram(j)) ...[
              if (wanted.contains('event')) ContentMappers.programSearchResult(j),
            ] else if (wanted.contains('program'))
              ContentMappers.serviceSearchResult(j),
        ],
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

  /// `firsatlar`ta arama parametresi yok: ilk sayfa istemcide başlık / iş ortağı / indirim metnine göre süzülür.
  /// Hata verirse boş liste.
  Future<List<SearchResult>> _opportunities(String query, CancelToken? cancelToken) async {
    final r = await _live.get(
      LiveEndpoints.opportunities,
      query: const {'sayfa': 1, 'boyut': pageSize},
      parse: (d) => Json.list(d, OpportunityMappers.searchResult),
      cancelToken: cancelToken,
    );
    final q = ContentMappers.fold(query);
    return [...?r.dataOrNull?.where((o) => q.isEmpty || ContentMappers.fold('${o.title} ${o.subtitle}').contains(q))];
  }

  /// Popüler etiket ucu yok: aktif spor dalları (`spor-dallari`) etiket olur. Sunucu araması tesis ve program
  /// adında geçen metni bulduğundan ("Yüzme" → "… Yüzme Havuzu") etiketler sonuç getirir. Hata → etiket yok.
  @override
  Future<ApiResult<List<String>>> popular() async {
    final r = await _live.get(
      LiveEndpoints.sportBranches,
      parse: (d) => [
        for (final j in Json.list(d, (j) => j))
          if (j['aktifMi'] != false && ContentMappers.str(j['ad']).isNotEmpty) ContentMappers.str(j['ad']),
      ].take(popularLimit).toList(),
      cacheKey: 'search.popular',
    );
    return Success(r.dataOrNull ?? const []);
  }

  static const popularLimit = 10;
}
