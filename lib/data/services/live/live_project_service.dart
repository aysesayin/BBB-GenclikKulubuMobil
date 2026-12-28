import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/projects/project.dart';
import '../project_service.dart';
import 'mappers/project_mappers.dart';
import 'mappers/services_mappers.dart';

/// Canlı projeler: `projeler`, `projeler/{slug}` ve projenin programları `programlar?projeSlug=` (sitedeki
/// `/projeler/{slug}` sayfasıyla aynı uçlar).
class LiveProjectService extends ProjectService {
  LiveProjectService(this._live);

  final DioClient _live;

  /// Sunucunun sayfa başına üst sınırı; güvenlik için en çok [_maxPages] sayfa çekilir (sitedeki gibi).
  static const _pageSize = 100;
  static const _maxPages = 10;

  @override
  Future<ApiResult<List<ProjectSummary>>> projects() =>
      _live.get(LiveEndpoints.projects, parse: ProjectMappers.summaries, cacheKey: 'live.projeler');

  /// Üst bilgi ile programlar birlikte istenir; programlar okunamazsa sayfa programsız açılır (sitedeki gibi).
  @override
  Future<ApiResult<ProjectPage>> page(String slug) async {
    final (detail, programs) = await (
      _live.get(LiveEndpoints.project(slug), parse: (d) => ProjectMappers.detail(Map<String, dynamic>.from(d as Map)), cacheKey: 'live.proje.$slug'),
      _programRows({'projeSlug': slug}, cacheKey: 'live.proje.$slug.programlar'),
    ).wait;
    return switch (detail) {
      Success(:final data, :final fromCache) => Success(
        ProjectPage(project: data, programs: [for (final j in programs.dataOrNull ?? const []) ProjectMappers.program(j)]),
        fromCache: fromCache,
      ),
      Failure(:final error, :final cached) => Failure(
        error,
        cached: cached == null ? null : ProjectPage(project: cached, programs: const []),
      ),
    };
  }

  /// Her proje için o branştaki programlar ayrı istenir (proje sayısı az); okunamayan proje atlanır.
  @override
  Future<ApiResult<List<ProjectHighlight>>> highlights({required String branch}) async {
    final list = await projects();
    if (list case Failure(:final error)) return Failure(error);
    final all = list.dataOrNull ?? const <ProjectSummary>[];
    final rows = await Future.wait([
      for (final p in all) _programRows({'projeSlug': p.slug, 'sporDali': branch}, cacheKey: 'live.proje.${p.slug}.$branch'),
    ]);
    return Success([
      for (var i = 0; i < all.length; i++) ?ProjectMappers.highlight(all[i], rows[i].dataOrNull ?? const []),
    ]);
  }

  /// Sayfalı `programlar` satırlarının hepsi (en çok [_maxPages] sayfa).
  Future<ApiResult<List<Map<String, dynamic>>>> _programRows(Map<String, Object> query, {required String cacheKey}) async {
    final first = await _live.get(
      LiveEndpoints.programs,
      query: {...query, 'sayfa': 1, 'boyut': _pageSize},
      parse: (d) => d,
      cacheKey: cacheKey,
    );
    if (first case Failure(:final error)) return Failure(error);
    final body = first.dataOrNull;
    final rows = _rows(body);
    final total = body is Map ? (body['toplamSayfa'] as num?)?.toInt() ?? 1 : 1;
    for (var page = 2; page <= total.clamp(1, _maxPages); page++) {
      final next = await _live.get(LiveEndpoints.programs, query: {...query, 'sayfa': page, 'boyut': _pageSize}, parse: _rows);
      if (next case Failure(:final error)) return Failure(error);
      rows.addAll(next.dataOrNull ?? const []);
    }
    return Success(rows);
  }

  /// Düz dizi ya da sayfalı `{kayitlar:[…]}`.
  static List<Map<String, dynamic>> _rows(Object? d) => LiveJson.maps(d is Map ? d['kayitlar'] : d);
}
