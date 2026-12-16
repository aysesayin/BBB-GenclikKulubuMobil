import '../../core/network/api_result.dart';
import '../models/services/facility.dart';
import '../models/services/program_application.dart';
import '../models/services/program_conditions.dart';
import '../models/services/program_extras.dart';
import '../models/services/session.dart';
import '../models/services/sports.dart';
import '../services/facility_service.dart';

/// Havuz / spor okulu / tenis kataloğu ve haftalık seanslar.
abstract interface class FacilityRepository {
  Future<ApiResult<PoolCatalog>> pools();
  Future<ApiResult<List<ServiceItem>>> items(String facilityId);
  Future<ApiResult<SessionWeek>> sessions(String itemId, {required DateTime from, required DateTime to});

  /// [sessions]'ın yalnız takvim kısmı (kontenjan yoklaması).
  Future<ApiResult<SessionCalendar>> sessionCalendar(String itemId, {required DateTime from, required DateTime to});
  Future<ApiResult<WaitlistResult>> joinWaitlist(String itemId, {required String sessionId});
  Future<ApiResult<ProgramApplication>> programApplication(String programId);
  Future<ApiResult<ProgramConditions>> programConditions(String programId, {required String participantId, bool child = false});
  Future<ApiResult<SportsCatalog>> sportsCatalog();
  Future<ApiResult<List<TennisProduct>>> tennisProducts();

  /// [sportsCatalog] / [tennisProducts]'ın diskte saklı son yanıtı (ağa çıkmaz); yoksa null.
  SportsCatalog? cachedSportsCatalog();
  List<TennisProduct>? cachedTennisProducts();
  Future<ApiResult<List<GroupAvailability>>> groupAvailability(String programId, {String? childId});
  Future<ApiResult<List<ProgramPeriod>>> programSeries(String programId);
  Future<ApiResult<Map<String, String>>> applicationSuggestions({String? childId});
}

class FacilityRepositoryImpl implements FacilityRepository {
  FacilityRepositoryImpl(this._service);

  final FacilityService _service;

  @override
  Future<ApiResult<PoolCatalog>> pools() => _service.pools();

  @override
  Future<ApiResult<List<ServiceItem>>> items(String facilityId) => _service.items(facilityId);

  @override
  Future<ApiResult<SessionWeek>> sessions(String itemId, {required DateTime from, required DateTime to}) =>
      _service.sessions(itemId, from: from, to: to);

  @override
  Future<ApiResult<SessionCalendar>> sessionCalendar(String itemId, {required DateTime from, required DateTime to}) =>
      _service.sessionCalendar(itemId, from: from, to: to);

  @override
  Future<ApiResult<WaitlistResult>> joinWaitlist(String itemId, {required String sessionId}) =>
      _service.joinWaitlist(itemId, sessionId: sessionId);

  @override
  Future<ApiResult<ProgramApplication>> programApplication(String programId) => _service.programApplication(programId);

  @override
  Future<ApiResult<ProgramConditions>> programConditions(String programId, {required String participantId, bool child = false}) =>
      _service.programConditions(programId, participantId: participantId, child: child);

  @override
  Future<ApiResult<SportsCatalog>> sportsCatalog() => _service.sportsCatalog();

  @override
  Future<ApiResult<List<TennisProduct>>> tennisProducts() => _service.tennisProducts();

  @override
  SportsCatalog? cachedSportsCatalog() => _service.cachedSportsCatalog();

  @override
  List<TennisProduct>? cachedTennisProducts() => _service.cachedTennisProducts();

  @override
  Future<ApiResult<List<GroupAvailability>>> groupAvailability(String programId, {String? childId}) =>
      _service.groupAvailability(programId, childId: childId);

  @override
  Future<ApiResult<List<ProgramPeriod>>> programSeries(String programId) => _service.programSeries(programId);

  @override
  Future<ApiResult<Map<String, String>>> applicationSuggestions({String? childId}) =>
      _service.applicationSuggestions(childId: childId);
}
