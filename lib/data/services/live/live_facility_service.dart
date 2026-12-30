import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/services/facility.dart';
import '../../models/services/program_application.dart';
import '../../models/services/program_conditions.dart';
import '../../models/services/program_extras.dart';
import '../../models/services/session.dart';
import '../../models/services/sports.dart';
import '../facility_service.dart';
import 'mappers/cart_mappers.dart';
import 'mappers/registration_mappers.dart';
import 'mappers/services_mappers.dart';

/// Canlı katalog: `tesisler`, `programlar`, `programlar/{id}/takvim`, `spor-dallari`,
/// `donemler`, `kategoriler`. Mobil "hizmet kalemi" = canlı **program** (GUID).
class LiveFacilityService extends FacilityService {
  /// [isAuthenticated]: oturum açık mı (verilmezse açık sayılır). Misafirde profil ve çocuklar istenmez (401 döner).
  LiveFacilityService(super.live, {bool Function()? isAuthenticated}) : _live = live, _isAuthenticated = isAuthenticated ?? _yes;

  final DioClient _live;
  final bool Function() _isAuthenticated;

  static bool _yes() => true;

  /// Katılımcı kaynağı (`profil`, `profil/cocuklar`): misafirde istek atılmaz, boş döner (katılımcı listesi boş kalır).
  Future<ApiResult<Object?>> _account(String path) =>
      _isAuthenticated() ? _live.get(path, parse: (d) => d) : Future.value(const Success<Object?>(null));

  /// Sayfalı uçlarda tek seferde en çok 100 kayıt (sunucu üst sınırı).
  static const _pageSize = 100;

  /// Tenis katalogu = `sporDali=tenis` branş slug'ı: backend tohumu `HizmetBolumleriSeed` ("tenis") ve sitenin
  /// `TENIS_SLUG`'ı ile aynı (14 Ara 2026'da doğrulandı).
  static const _tennisBranch = 'tenis';

  static const _missing = NotFoundException(code: 'live.yok');

  /// Havuzlar + kartlardaki "N hizmette kayıt açık" sayısı. Kaydı açık programlar isteği isteğe bağlıdır: hata verirse
  /// kartta sayı satırı çizilmez. Tesise bağlı olmayan yüzme programı varsa sona [offSitePoolId] kartı eklenir; o istek
  /// de isteğe bağlıdır (hata verirse kart çıkmaz).
  @override
  Future<ApiResult<PoolCatalog>> pools() async {
    final all = await Future.wait<ApiResult<Object?>>([
      _live.get(LiveEndpoints.facilities, query: const {'sayfa': 1, 'boyut': _pageSize}, parse: (d) => d, cacheKey: 'live.tesisler'),
      _live.get(
        LiveEndpoints.programs,
        query: _openPrograms,
        parse: (d) => d,
        cacheKey: 'live.programlar.acik',
      ),
      _live.get(LiveEndpoints.programs, query: _offSitePrograms, parse: (d) => d, cacheKey: 'live.programlar.tesissiz'),
    ]);
    final (facilities, open, offSite) = (all[0], all[1], all[2]);
    if (facilities case Failure(:final error)) return Failure(error);
    try {
      return Success(
        FacilityMappers.poolCatalog(
          _rows(facilities.dataOrNull),
          acikProgramlar: open is Success ? _rows(open.dataOrNull) : null,
          tesissizProgramlar: _rows(offSite.dataOrNull),
        ),
        fromCache: facilities is Success && facilities.fromCache,
      );
    } on Object catch (e) {
      return Failure(ParseException(e));
    }
  }

  /// Havuzun yalnız yüzme programları (tesisin başka branşları, ör. voleybol okulu, Spor Okulları'nda).
  @override
  Future<ApiResult<List<ServiceItem>>> items(String facilityId) => facilityId == offSitePoolId
      ? _live.get(
          LiveEndpoints.programs,
          query: _offSitePrograms,
          parse: (d) => FacilityMappers.poolOrder(FacilityMappers.offSiteSwim(_rows(d))).map(FacilityMappers.serviceItem).toList(),
          cacheKey: 'live.programlar.tesissiz',
        )
      : _live.get(
          LiveEndpoints.programs,
          query: {'tesisId': facilityId, 'projeDisi': true, 'sayfa': 1, 'boyut': _pageSize},
          parse: (d) => FacilityMappers.poolOrder(
            _rows(d).where(FacilityMappers.isSwim),
          ).map((j) => FacilityMappers.serviceItem(j, facilityId: facilityId)).toList(),
          cacheKey: 'live.programlar.$facilityId',
        );

  /// Takvim [from]–[to] aralığı tam istenir ([_calendar]); program detayı (başlık, uygunluk) ve katılımcılar (profil +
  /// çocuklar) ayrı uçlardan eklenir.
  @override
  Future<ApiResult<SessionWeek>> sessions(String itemId, {required DateTime from, required DateTime to}) async {
    final results = await Future.wait<ApiResult<Object?>>([
      _calendar(itemId, from: from, to: to),
      _live.get(LiveEndpoints.program(itemId), parse: (d) => d),
      _account(LiveEndpoints.profile),
      _account(LiveEndpoints.children),
      _listPrice(itemId),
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
        ).copyWith(listPrice: results[4].dataOrNull as num?),
      );
    } on Object catch (e) {
      return Failure(ParseException(e));
    }
  }

  /// Kontenjan yoklaması: yalnız takvim (`programlar/{id}/takvim`); program, profil, çocuklar ve fiyat istenmez.
  @override
  Future<ApiResult<SessionCalendar>> sessionCalendar(String itemId, {required DateTime from, required DateTime to}) async {
    final r = await _calendar(itemId, from: from, to: to);
    if (r case Failure(:final error)) return Failure(error);
    try {
      final week = SessionMappers.week(programId: itemId, takvim: LiveJson.maps(r.dataOrNull), from: from, to: to);
      return Success((days: week.days, slots: week.slots));
    } on Object catch (e) {
      return Failure(ParseException(e));
    }
  }

  /// `takvim?tarih={from}&gun={gün sayısı}`: [from]'dan ileri tam aralık (sunucu en çok 31 gün verir; sitenin günlük
  /// giriş şeridi de böyle sorar). `gun` verilmeseydi `tarih` merkez gün olurdu ve pencere panelden ayarlı (± 3 gün).
  Future<ApiResult<Object?>> _calendar(String itemId, {required DateTime from, required DateTime to}) {
    final start = DateTime(from.year, from.month, from.day);
    final days = (DateTime(to.year, to.month, to.day).difference(start).inHours / 24).round() + 1;
    return _live.get(
      LiveEndpoints.programCalendar(itemId),
      query: {'tarih': LiveJson.ymd(start), 'gun': days.clamp(1, 31)},
      parse: (d) => d,
    );
  }

  /// Eksen bazlı fiyat (`POST fiyat/hesapla`, seçimsiz): tanım yoksa ya da hesap başarısızsa null → program/seans
  /// ücreti geçerli (site havuz kalemi sayfasıyla aynı). Seans ekranı 30 sn'de bir yenilendiği için 10 dk saklanır.
  Future<ApiResult<num?>> _listPrice(String programId) async {
    final cached = _prices[programId];
    if (cached != null && DateTime.now().difference(cached.$2) < _priceTtl) return Success(cached.$1);
    final r = await _live.post(
      LiveEndpoints.priceCalc,
      body: {'programId': programId, 'secim': null},
      parse: (d) => d is Map && d['basarili'] == true && d['tanimVar'] == true && d['fiyat'] is num ? d['fiyat'] as num : null,
    );
    if (r case Success(:final data)) _prices[programId] = (data, DateTime.now());
    return Success(r.dataOrNull);
  }

  final Map<String, (num?, DateTime)> _prices = {};
  static const _priceTtl = Duration(minutes: 10);

  /// Seçili katılımcının (kendisi ya da [childId]) gruplara uygunluğu; misafirde 401 → boş.
  @override
  Future<ApiResult<List<GroupAvailability>>> groupAvailability(String programId, {String? childId}) => _live.get(
    LiveEndpoints.programGroupAvailability(programId),
    query: {'cocukId': ?childId},
    parse: (d) => LiveJson.maps(d).map(RegistrationMappers.groupAvailability).toList(),
  );

  /// Aynı kursun satıştaki diğer dönemleri (programın kendisi hariç).
  @override
  Future<ApiResult<List<ProgramPeriod>>> programSeries(String programId) => _live.get(
    LiveEndpoints.programSeries(programId),
    parse: (d) => [
      for (final j in _rows(d))
        if (LiveJson.str(j, 'id') != programId) RegistrationMappers.period(j),
    ],
    cacheKey: 'live.programlar.$programId.seri',
  );

  /// Ön doldurma: `degerler` (OKUL, VELI_ADI, VELI_TELEFONU); boş değerler atılır.
  @override
  Future<ApiResult<Map<String, String>>> applicationSuggestions({String? childId}) => _live.get(
    LiveEndpoints.applicationSuggestions,
    query: {'cocukId': ?childId},
    parse: (d) {
      final values = d is Map ? d['degerler'] : null;
      return {
        if (values is Map)
          for (final e in values.entries)
            if ('${e.value ?? ''}'.trim().isNotEmpty) '${e.key}': '${e.value}'.trim(),
      };
    },
  );

  /// `GET programlar/{id}` (gruplar, başvuru formu, onay maddeleri, kontenjan) + profil + çocuklar.
  /// Önbelleğe alınmaz: onay maddesi hash'i ve kalan kontenjan güncel olmalı.
  @override
  Future<ApiResult<ProgramApplication>> programApplication(String programId) async {
    final results = await Future.wait<ApiResult<Object?>>([
      _live.get(LiveEndpoints.program(programId), parse: (d) => d),
      _account(LiveEndpoints.profile),
      _account(LiveEndpoints.children),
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
    final all = await Future.wait<ApiResult<Object?>>([
      _live.get(LiveEndpoints.sportBranches, parse: (d) => d, cacheKey: 'live.spor-dallari'),
      _live.get(LiveEndpoints.terms, parse: (d) => d, cacheKey: 'live.donemler'),
      _live.get(LiveEndpoints.categories, parse: (d) => d, cacheKey: 'live.kategoriler'),
      _live.get(LiveEndpoints.programs, query: _schoolPrograms, parse: (d) => d, cacheKey: 'live.programlar.sporOkulu'),
      // Yaş grupları süzgeci diğerleriyle aynı anda istenir; isteğe bağlıdır: uç yoksa ya da hata verirse
      // kategorilerden türetilir.
      _live.get(LiveEndpoints.ageGroups, parse: (d) => d, cacheKey: 'live.yas-gruplari'),
    ]);
    final results = all.take(4).toList(), ages = all[4];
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
          yasGruplari: _rows(ages.dataOrNull),
        ),
        fromCache: results.any((r) => r is Success && r.fromCache),
      );
    } on Object catch (e) {
      return Failure(ParseException(e));
    }
  }

  /// `projeDisi`: etkin bir projeye bağlı programlar havuz, spor okulu ve tenis listelerinde yok, yalnız projede görünür
  /// (site de böyle sorar). Eski sunucu bilmediği süzgeci yok sayar.
  static const _openPrograms = {'sadeceKayitAcik': true, 'projeDisi': true, 'sayfa': 1, 'boyut': _pageSize};

  /// Tesise bağlı olmayan programlar (ör. açık su yüzme kursu); site de böyle sorar.
  static const _offSitePrograms = {'tesissiz': true, 'projeDisi': true, 'sayfa': 1, 'boyut': _pageSize};

  /// `sporOkulu`: yalnız spor okulu programları (site gibi); havuz hizmetleri, takımlar ve kort kiralama gelmez.
  static const _schoolPrograms = {'sporOkulu': true, ..._openPrograms};
  static const _tennisPrograms = {'sporDali': _tennisBranch, 'projeDisi': true, 'sayfa': 1, 'boyut': _pageSize};

  /// [sportsCatalog]'un diskte saklı son yanıtlarından katalog (ağa çıkmaz); zorunlu dört yanıttan biri yoksa null.
  @override
  SportsCatalog? cachedSportsCatalog() {
    Object? saved(String key, [Map<String, dynamic>? query]) => _live.cached<Object?>(key, query: query, parse: (d) => d);
    final branches = saved('live.spor-dallari'), terms = saved('live.donemler'), categories = saved('live.kategoriler');
    final programs = saved('live.programlar.sporOkulu', _schoolPrograms);
    if (branches == null || terms == null || categories == null || programs == null) return null;
    try {
      return SportsMappers.catalog(
        sporDallari: _rows(branches),
        donemler: _rows(terms),
        kategoriler: _rows(categories),
        programlar: _rows(programs),
        yasGruplari: _rows(saved('live.yas-gruplari')),
      );
    } on Object {
      return null;
    }
  }

  /// Tenis programları + tesisler (kart fotoğrafı ve ilçe; Havuzlar'la aynı önbellek). Tesis isteği isteğe bağlıdır:
  /// hata verirse liste fotoğrafsız gelir.
  @override
  Future<ApiResult<List<TennisProduct>>> tennisProducts() async {
    final all = await Future.wait<ApiResult<Object?>>([
      _live.get(LiveEndpoints.programs, query: _tennisPrograms, parse: (d) => d, cacheKey: 'live.programlar.tenis'),
      _live.get(LiveEndpoints.facilities, query: _facilities, parse: (d) => d, cacheKey: 'live.tesisler'),
    ]);
    final (programs, facilities) = (all[0], all[1]);
    if (programs case Failure(:final error)) return Failure(error);
    try {
      return Success(
        _tennisProducts(programs.dataOrNull, facilities.dataOrNull),
        fromCache: programs is Success && programs.fromCache,
      );
    } on Object catch (e) {
      return Failure(ParseException(e));
    }
  }

  @override
  List<TennisProduct>? cachedTennisProducts() {
    final programs = _live.cached<Object?>('live.programlar.tenis', query: _tennisPrograms, parse: (d) => d);
    if (programs == null) return null;
    try {
      return _tennisProducts(programs, _live.cached<Object?>('live.tesisler', query: _facilities, parse: (d) => d));
    } on Object {
      return null;
    }
  }

  static const _facilities = {'sayfa': 1, 'boyut': _pageSize};

  static List<TennisProduct> _tennisProducts(Object? programs, Object? facilities) {
    final tesisler = {for (final t in _rows(facilities)) LiveJson.str(t, 'id'): t};
    return [for (final p in _rows(programs)) FacilityMappers.tennisProduct(p, tesisler: tesisler)];
  }

  /// Düz dizi ya da sayfalı `{kayitlar:[…]}`.
  static List<Map<String, dynamic>> _rows(Object? d) => LiveJson.maps(d is Map ? d['kayitlar'] : d);

  static Map<String, dynamic>? _mapOrNull(Object? d) => d is Map ? d.cast<String, dynamic>() : null;
}
