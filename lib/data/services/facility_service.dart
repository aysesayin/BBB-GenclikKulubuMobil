import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/dio_client.dart';
import '../models/services/facility.dart';
import '../models/services/program_application.dart';
import '../models/services/program_conditions.dart';
import '../models/services/program_extras.dart';
import '../models/services/session.dart';
import '../models/services/sports.dart';

/// Hizmetler (havuz, spor okulu, tenis) katalog ve seans uç noktaları.
class FacilityService {
  FacilityService(this._client);

  final DioClient _client;

  Future<ApiResult<PoolCatalog>> pools() =>
      _client.get(ApiEndpoints.pools, parse: (d) => PoolCatalog.fromJson(Json.map(d)), cacheKey: 'svc.pools');

  Future<ApiResult<List<ServiceItem>>> items(String facilityId) => _client.get(
        ApiEndpoints.serviceItems(facilityId),
        parse: (d) => Json.list(d, ServiceItem.fromJson),
        cacheKey: 'svc.items.$facilityId',
      );

  Future<ApiResult<SessionWeek>> sessions(String itemId, {required DateTime from, required DateTime to}) => _client.get(
        ApiEndpoints.sessions(itemId),
        query: {'from': _date(from), 'to': _date(to)},
        parse: (d) => SessionWeek.fromJson(Json.map(d)),
      );

  /// Kontenjan yoklaması: sözleşmede takvim ayrı bir uç değil, haftanın tamamından günler ve seanslar alınır.
  Future<ApiResult<SessionCalendar>> sessionCalendar(String itemId, {required DateTime from, required DateTime to}) async =>
      (await sessions(itemId, from: from, to: to)).map((w) => (days: w.days, slots: w.slots));

  /// Başvuru bilgileri: gruplar, form, onay maddeleri, kontenjan ve katılımcılar.
  Future<ApiResult<ProgramApplication>> programApplication(String programId) => _client.get(
        ApiEndpoints.programApplication(programId),
        parse: (d) => ProgramApplication.fromJson(Json.map(d)),
      );

  /// Katılımcıya uygulanan katılım şartları (beyanlar, belge durumu, veli kaydı). [child] katılımcı çocuksa.
  Future<ApiResult<ProgramConditions>> programConditions(String programId, {required String participantId, bool child = false}) =>
      _client.get(
        ApiEndpoints.programConditions(programId, participantId),
        parse: (d) => ProgramConditions.fromJson(Json.map(d)),
      );

  /// Dolu seans için bekleme listesine giriş.
  Future<ApiResult<WaitlistResult>> joinWaitlist(String itemId, {required String sessionId}) => _client.post(
        ApiEndpoints.waitlistSession(itemId),
        body: {'sessionId': sessionId},
        parse: (d) => WaitlistResult.fromJson(Json.map(d)),
      );

  Future<ApiResult<SportsCatalog>> sportsCatalog() => _client.get(
        ApiEndpoints.sportsBranches,
        parse: (d) => SportsCatalog.fromJson(Json.map(d)),
        cacheKey: 'svc.sports',
      );

  Future<ApiResult<List<TennisProduct>>> tennisProducts() => _client.get(
        ApiEndpoints.tennisProducts,
        parse: (d) => Json.list(d, TennisProduct.fromJson),
        cacheKey: 'svc.tennis',
      );

  /// [sportsCatalog] ve [tennisProducts]'ın diskte saklı son yanıtı (ağa çıkmaz): ekran beklerken iskelet yerine
  /// bunu çizer. Yoksa ya da çözülemezse null.
  SportsCatalog? cachedSportsCatalog() => _client.cached('svc.sports', parse: (d) => SportsCatalog.fromJson(Json.map(d)));
  List<TennisProduct>? cachedTennisProducts() => _client.cached('svc.tennis', parse: (d) => Json.list(d, TennisProduct.fromJson));

  // Program yan uçları (canlıda `LiveFacilityService`); mock sözleşmesinde yok → boş.
  /// Gruplar katılımcıya uygun mu (`gruplar/uygunluk`); boş → kısıt bilinmiyor.
  Future<ApiResult<List<GroupAvailability>>> groupAvailability(String programId, {String? childId}) async => const Success([]);

  /// Kursun diğer dönemleri (`programlar/{id}/seri`).
  Future<ApiResult<List<ProgramPeriod>>> programSeries(String programId) async => const Success([]);

  /// Başvuru formu ön doldurma önerileri (`rezervasyon/basvuru-onerileri`): alan anahtarı → değer.
  Future<ApiResult<Map<String, String>>> applicationSuggestions({String? childId}) async => const Success({});

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
