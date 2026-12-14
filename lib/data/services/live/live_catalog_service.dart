import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/catalog/catalog.dart';
import '../catalog_service.dart';
import 'mappers/catalog_mappers.dart';
import 'mappers/content_mappers.dart';
import 'mappers/services_mappers.dart';

/// Canlı katalog: `GET programlar/{id}/dersler`, `GET egitmenler/{id}` (yalnız aktif profil; pasif 404),
/// `GET takvim?tarih=` (genel takvim; etkinlikler aynı pencerenin `tip=ETKINLIK` yanıtından ayrılır, o istek düşerse
/// her seans seans ekranına gider).
class LiveCatalogService extends CatalogService {
  LiveCatalogService(super.live) : _live = live;

  final DioClient _live;

  @override
  Future<ApiResult<List<ProgramLesson>>> lessons(String programId) => _live.get(
    LiveEndpoints.programLessons(programId),
    parse: (d) => CatalogMappers.lessons(Json.list(d, (j) => j)),
    cacheKey: 'catalog.lessons.$programId',
  );

  @override
  Future<ApiResult<TrainerProfile>> trainer(String id) => _live.get(
    LiveEndpoints.trainer(id),
    parse: (d) => CatalogMappers.trainer(Json.map(d)),
    cacheKey: 'catalog.trainer.$id',
  );

  @override
  Future<ApiResult<List<CalendarDay>>> calendar({required DateTime date}) async {
    final day = LiveJson.ymd(date);
    final (all, events) = await (
      _live.get(LiveEndpoints.calendar, query: {'tarih': day}, parse: (d) => Json.list(d, (j) => j), cacheKey: 'catalog.calendar'),
      _live.get(
        LiveEndpoints.calendar,
        query: {'tarih': day, 'tip': ContentMappers.eventCategoryType},
        parse: (d) => Json.list(d, (j) => j),
      ),
    ).wait;
    final eventIds = CatalogMappers.programIds(events.dataOrNull ?? const []);
    return all.map((days) => CatalogMappers.calendar(days, eventProgramIds: eventIds));
  }
}
