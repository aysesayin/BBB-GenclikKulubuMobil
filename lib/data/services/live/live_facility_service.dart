import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/services/facility.dart';
import '../../models/services/program_application.dart';
import '../../models/services/program_conditions.dart';
import '../../models/services/session.dart';
import '../../models/services/sports.dart';
import '../facility_service.dart';
import 'mappers/cart_mappers.dart';
import 'mappers/services_mappers.dart';

/// Canlı katalog: `tesisler`, `programlar`, `programlar/{id}/takvim`, `spor-dallari`,
/// `donemler`, `kategoriler`. Mobil "hizmet kalemi" = canlı **program** (GUID).
class LiveFacilityService extends FacilityService {
  LiveFacilityService(super.live) : _live = live;

  final DioClient _live;

  /// Sayfalı uçlarda tek seferde en çok 100 kayıt (sunucu üst sınırı).
  static const _pageSize = 100;

  /// TODO(varsayım): tenis katalogu = `sporDali=tenis` branş slug'ı; canlı veride slug doğrulanmalı.
  static const _tennisBranch = 'tenis';

  static const _missing = NotFoundException(code: 'live.yok');

  @override
  Future<ApiResult<PoolCatalog>> pools() => _live.get(
    LiveEndpoints.facilities,
    query: const {'sayfa': 1, 'boyut': _pageSize},
    parse: (d) => FacilityMappers.poolCatalog(_rows(d)),
    cacheKey: 'live.tesisler',
  );

  @override
  Future<ApiResult<List<ServiceItem>>> items(String facilityId) => _live.get(
    LiveEndpoints.programs,
    query: {'tesisId': facilityId, 'sayfa': 1, 'boyut': _pageSize},
    parse: (d) => _rows(d).map((j) => FacilityMappers.serviceItem(j, facilityId: facilityId)).toList(),
    cacheKey: 'live.programlar.$facilityId',
  );

  /// Takvim penceresi sunucuda `tarih` ± N gün (varsayılan 3) → haftanın ortası istenir,
  /// program detayı (başlık, uygunluk) ve katılımcılar (profil + çocuklar) ayrı uçlardan eklenir.
  @override
  Future<ApiResult<SessionWeek>> sessions(String itemId, {required DateTime from, required DateTime to}) async {
    final mid = from.add(Duration(days: (to.difference(from).inDays / 2).floor()));
    final results = await Future.wait<ApiResult<Object?>>([
      _live.get(LiveEndpoints.programCalendar(itemId), query: {'tarih': LiveJson.ymd(mid)}, parse: (d) => d),
      _live.get(LiveEndpoints.program(itemId), parse: (d) => d),
      _live.get(LiveEndpoints.profile, parse: (d) => d),
      _live.get(LiveEndpoints.children, parse: (d) => d),
    ]);
    final calendar = results[0];
    if (calendar case Failure(:final error)) return Failure(error);
    try {
      return Success(
        SessionMappers.week(
          programId: itemId,
          takvim: LiveJson.maps(calendar.dataOrNull),
          program: _mapOrNull(results[1].dataOrNull),
          profile: _mapOrNull(results[2].dataOrNull),
          children: LiveJson.maps(results[3].dataOrNull is Map ? (results[3].dataOrNull as Map)['kayitlar'] : results[3].dataOrNull),
          from: from,
          to: to,
        ),
      );
    } on Object catch (e) {
      return Failure(ParseException(e));
    }
  }

  /// `GET programlar/{id}` (gruplar, başvuru formu, onay maddeleri, kontenjan) + profil + çocuklar.
  /// Önbelleğe alınmaz: onay maddesi hash'i ve kalan kontenjan güncel olmalı.
  @override
  Future<ApiResult<ProgramApplication>> programApplication(String programId) async {
    final results = await Future.wait<ApiResult<Object?>>([
      _live.get(LiveEndpoints.program(programId), parse: (d) => d),
      _live.get(LiveEndpoints.profile, parse: (d) => d),
      _live.get(LiveEndpoints.children, parse: (d) => d),
    ]);
    if (results[0] case Failure(:final error)) return Failure(error);
    try {
      final children = results[2].dataOrNull;
      return Success(
        ProgramApplicationMappers.application(
          _mapOrNull(results[0].dataOrNull) ?? const {},
          profile: _mapOrNull(results[1].dataOrNull),
          children: LiveJson.maps(children is Map ? children['kayitlar'] : children),
        ),
      );
    } on Object catch (e) {
      return Failure(ParseException(e));
    }
  }

  /// `GET programlar/{id}/sartlar?cocukId=`: durum katılımcıya göre beyansız değerlendirilir (beyan maddesi işaretlenene
  /// kadar EKSIK). Önbelleğe alınmaz: belge yüklenince durum değişir.
  @override
  Future<ApiResult<ProgramConditions>> programConditions(String programId, {required String participantId, bool child = false}) =>
      _live.get(
        LiveEndpoints.programConditions(programId),
        query: {if (child) 'cocukId': participantId},
        parse: (d) => ConditionMappers.conditions(Json.map(d)),
      );

  /// Canlıda vatandaş bekleme listesine kendisi girmez: dolu programa `rezervasyon/onayla`
  /// (`beklemeyeDus: true`) ile düşer, teklifler `bekleme-teklifleri`nden gelir.
  @override
  Future<ApiResult<WaitlistResult>> joinWaitlist(String itemId, {required String sessionId}) async => const Failure(_missing);

  @override
  Future<ApiResult<SportsCatalog>> sportsCatalog() async {
    final results = await Future.wait<ApiResult<Object?>>([
      _live.get(LiveEndpoints.sportBranches, parse: (d) => d, cacheKey: 'live.spor-dallari'),
      _live.get(LiveEndpoints.terms, parse: (d) => d, cacheKey: 'live.donemler'),
      _live.get(LiveEndpoints.categories, parse: (d) => d, cacheKey: 'live.kategoriler'),
      _live.get(
        LiveEndpoints.programs,
        query: const {'sadeceKayitAcik': true, 'sayfa': 1, 'boyut': _pageSize},
        parse: (d) => d,
        cacheKey: 'live.programlar.acik',
      ),
    ]);
    for (final r in results) {
      if (r case Failure(:final error)) return Failure(error);
    }
    try {
      return Success(
        SportsMappers.catalog(
          sporDallari: _rows(results[0].dataOrNull),
          donemler: _rows(results[1].dataOrNull),
          kategoriler: _rows(results[2].dataOrNull),
          programlar: _rows(results[3].dataOrNull),
        ),
        fromCache: results.any((r) => r is Success && r.fromCache),
      );
    } on Object catch (e) {
      return Failure(ParseException(e));
    }
  }

  @override
  Future<ApiResult<List<TennisProduct>>> tennisProducts() => _live.get(
    LiveEndpoints.programs,
    query: const {'sporDali': _tennisBranch, 'sayfa': 1, 'boyut': _pageSize},
    parse: (d) => _rows(d).map(FacilityMappers.tennisProduct).toList(),
    cacheKey: 'live.programlar.tenis',
  );

  /// Düz dizi ya da sayfalı `{kayitlar:[…]}`.
  static List<Map<String, dynamic>> _rows(Object? d) => LiveJson.maps(d is Map ? d['kayitlar'] : d);

  static Map<String, dynamic>? _mapOrNull(Object? d) => d is Map ? d.cast<String, dynamic>() : null;
}
