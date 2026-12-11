import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/profile/account_ops.dart';
import '../../models/profile/account_settings.dart';
import '../../models/profile/active_session.dart';
import '../../models/profile/child_profile.dart';
import '../../models/profile/delete_request.dart';
import '../../models/profile/discount.dart';
import '../../models/profile/my_rating.dart';
import '../../models/profile/profile_stats.dart';
import '../../models/profile/support.dart';
import '../../models/profile/user_document.dart';
import '../../models/profile/user_profile.dart';
import '../../models/services/application.dart';
import '../auth_service.dart';
import '../profile_service.dart';
import 'live_document_uploader.dart';
import 'live_support_service.dart';
import 'mappers/cart_mappers.dart';
import 'mappers/profile_mappers.dart';
import 'mappers/services_mappers.dart';

/// Canlı profil: `profil`, `profil/cocuklar`, `bildirim-tercihlerim`, `indirimlerim`, `indirim/basvur`, `dosya/*`.
/// Çocuk ekleme/kaldırma `auth/bursa-hesap/cocuklar*` ile, telefon/e-posta değişimi `LiveContactChangeService` ile
/// yapılır (uygulama Bursa Hesabı'na yalnız giriş/üyelik için gider). Kimlik, parola ve avatarın canlı ucu yok → `live.yok`.
/// Hesap silme: KVKK talebi destek kaydı olarak ([requestDeletion]).
class LiveProfileService extends ProfileService {
  LiveProfileService(
    super.live, {
    required AuthService authService,
    LiveDocumentUploader? uploader,
    LiveSupportService? support,
    DateTime Function()? now,
    Future<String?> Function()? refreshToken,
  }) : _live = live,
       _refreshToken = refreshToken ?? (() async => null),
       _auth = authService,
       _uploader = uploader ?? LiveDocumentUploader(live),
       _support = support ?? LiveSupportService(live),
       _now = now ?? DateTime.now;

  final DioClient _live;
  final AuthService _auth;
  final LiveDocumentUploader _uploader;
  final LiveSupportService _support;
  final DateTime Function() _now;

  /// Bu cihazın oturumunu tanımak ve "diğerlerini kapat"ta korumak için.
  final Future<String?> Function() _refreshToken;

  /// KVKK silme talebinin yasal sonuçlanma süresi (makbuzdaki tarih).
  static const deletionDays = 30;

  /// Silme talebi destek kaydının konusu (personel Türkçe okur; arayüz dilinden bağımsız).
  static const deletionSubject = 'KVKK hesap silme talebi';

  /// Canlı API'de karşılığı olmayan işlem (merkezi hesapta yapılır).
  static const notInLive = NotFoundException(code: 'live.yok');

  @override
  Future<ApiResult<UserProfile>> me() =>
      _live.get(LiveEndpoints.profile, parse: (d) => ProfileMappers.userProfile(Json.map(d)), cacheKey: 'profile.me');

  /// Ayrı istatistik ucu yok: sayaçlar `profil` yanıtından (aynı önbellek anahtarı), menü rozetleri listelerden
  /// türetilir: "ödeme bekliyor" ← `kayitlarim` durumları, "N açık" ← `anket/bekleyenler` (anket servisiyle aynı
  /// önbellek anahtarı). Liste alınamazsa o rozet çıkmaz, sayaçlar yine gelir.
  @override
  Future<ApiResult<ProfileStats>> stats() async {
    final (profile, pendingPayments, openSurveys) = await (
      _live.get(LiveEndpoints.profile, parse: (d) => ProfileMappers.statsFromProfile(Json.map(d)), cacheKey: 'profile.me'),
      _live.get(
        LiveEndpoints.registrations,
        parse: (d) => LiveJson.maps(d is Map ? d['kayitlar'] : d)
            .where((j) => ApplicationMappers.status(LiveJson.str(j, 'durum'), LiveJson.str(j, 'odemeDurumu')) == ApplicationStatus.pendingPayment)
            .length,
        cacheKey: 'live.kayitlarim',
      ),
      _live.get(LiveEndpoints.pendingSurveys, parse: (d) => LiveJson.maps(d is Map ? d['kayitlar'] : d).length, cacheKey: 'surveys.pending'),
    ).wait;
    return profile.map(
      (s) => s.copyWith(pendingPayments: pendingPayments.dataOrNull ?? 0, openSurveys: openSurveys.dataOrNull ?? 0),
    );
  }

  @override
  Future<ApiResult<ContactChallenge>> updateContact(ContactKind kind, String value) async => const Failure(notInLive);
  @override
  Future<ApiResult<void>> verifyContact(String challengeId, String code) async => const Failure(notInLive);

  /// `profil/parola` yerel hesaplar içindir; OIDC hesabında parola merkezde.
  @override
  Future<ApiResult<void>> changePassword({required String current, required String next}) async => const Failure(notInLive);

  @override
  Future<ApiResult<NotificationPrefs>> preferences() async {
    final profile = await _live.get(LiveEndpoints.profile, parse: Json.map, cacheKey: 'profile.me');
    final lang = profile.dataOrNull?['tercihEdilenDil'] as String? ?? 'tr';
    return _live.get(
      LiveEndpoints.notificationPrefs,
      parse: (d) => ProfileMappers.prefs(Json.map(d), language: lang),
      cacheKey: 'profile.preferences',
    );
  }

  /// Kanallar `bildirim-tercihlerim`'e (PUT tüm alanları ister; [preferences] hepsini taşır), dil ayrı uçtan
  /// (`profil/dil`) yazılır. Kanalsız tercih (okunmamış) gönderilmez.
  @override
  Future<ApiResult<void>> updatePreferences(NotificationPrefs prefs) async {
    final channels = prefs.channels;
    if (channels != null) {
      final put = await _live.put(LiveEndpoints.notificationPrefs, body: ProfileMappers.prefsBody(channels), parse: Json.ignore);
      if (put case Failure(:final error)) return Failure(error);
    }
    return _live.put(LiveEndpoints.profileLanguage, body: {'dil': prefs.language}, parse: Json.ignore);
  }

  @override
  Future<ApiResult<List<ChildProfile>>> children() =>
      _live.get(LiveEndpoints.children, parse: (d) => Json.list(d, ProfileMappers.child), cacheKey: 'profile.children');

  /// Bursa Hesabı'nda eklenen / çıkarılan çocukları eşitler. Önce `profil/cocuklar` okunur: bu istek gerekiyorsa
  /// erişim jetonunu yeniler (eşitleme ucu `auth/*` altında olduğundan kendisi yenilemez; gövdesi de yenileme
  /// jetonunu taşır). Eşitleme hatası çağırana döner; ekrandaki liste korunur.
  @override
  Future<ApiResult<List<ChildProfile>>> refreshChildren() async {
    await children();
    return _auth.syncChildren();
  }

  /// Ekleme formu sunucuda açık mı (`etkin`); okunamazsa kapalı sayılır, ekran Bursa Hesabı bağlantısını gösterir.
  @override
  Future<ApiResult<bool>> childAddAvailable() => _live.get(LiveEndpoints.childAddStatus, parse: (d) => Json.map(d)['etkin'] == true);

  /// `GET auth/bursa-hesap/islemler` → işlem başına `acik | yenidenBaglan | yakinda`. Okunamazsa hepsi "yakında":
  /// ne form ne dış bağlantı gösterilir (site ile aynı).
  @override
  Future<ApiResult<AccountOps>> accountOperations() async {
    final r = await _live.get(LiveEndpoints.accountOps, parse: (d) => AccountOps.fromJson(Json.map(d)));
    return Success(r.dataOrNull ?? AccountOps.allSoon);
  }

  /// Çocuk Bursa Hesabı'nda açılır, sunucu listeyi eşitleyip döndürür. Önce `profil/cocuklar` okunur: `auth/*`
  /// erişim jetonunu yenilemez, yenileme jetonu da o yenilemeden sonra okunmalı. KVKK: TCKN yalnız bu gövdede.
  @override
  Future<ApiResult<ChildAddResult>> addChild({required String tckn, required DateTime birthDate, required String idempotencyKey}) async {
    await children();
    final refresh = await _refreshToken();
    if (refresh == null) return const Failure(UnauthorizedException());
    return _live.post(
      LiveEndpoints.childAdd,
      body: {'refreshToken': refresh, 'tcKimlikNo': tckn, 'dogumTarihi': LiveJson.ymd(birthDate), 'sorumlulukBeyani': true},
      headers: {'Idempotency-Key': idempotencyKey},
      parse: (d) => ProfileMappers.childAdd(Json.map(d)),
    );
  }

  /// `DELETE auth/bursa-hesap/cocuklar/{id}` {refreshToken}: veli bağı Bursa Hesabı'nda sonlanır, sunucu güncel
  /// listeyi döner. Jeton sırası [addChild] ile aynı (önce yenileyen bir GET, sonra yenileme jetonu).
  @override
  Future<ApiResult<List<ChildProfile>>> removeChild({required String id, required String idempotencyKey}) async {
    await children();
    final refresh = await _refreshToken();
    if (refresh == null) return const Failure(UnauthorizedException());
    return _live.delete(
      LiveEndpoints.childRemove(id),
      body: {'refreshToken': refresh},
      headers: {'Idempotency-Key': idempotencyKey},
      parse: (d) => Json.list(d, ProfileMappers.child),
    );
  }

  /// Vatandaşa açık tanım listesi yok → mevcut haklardan türetilir (yeniden başvuru).
  @override
  Future<ApiResult<List<DiscountType>>> discountTypes() async {
    final defs = await _live.get(
      LiveEndpoints.discountDefinitions,
      parse: (d) => Json.list(d, ProfileMappers.discountType),
      cacheKey: 'profile.discountTypes',
    );
    // Uç yoksa (eski API) türler mevcut haklardan türetilir.
    if (defs case Failure(error: NotFoundException())) return (await discounts()).map(ProfileMappers.discountTypesFrom);
    return defs;
  }

  @override
  Future<ApiResult<List<UserDiscount>>> discounts() =>
      _live.get(LiveEndpoints.myDiscounts, parse: (d) => Json.list(d, ProfileMappers.discount), cacheKey: 'profile.discounts');

  @override
  List<UserDiscount>? cachedDiscounts() => _live.cached('profile.discounts', parse: (d) => Json.list(d, ProfileMappers.discount));

  /// `POST indirim/basvur {indirimId}` → `IndirimBasvuruSonucu {basarili, hakId, durum, hataKodu, mesaj}`.
  @override
  Future<ApiResult<UserDiscount>> createDiscount(String typeId, {String? idempotencyKey}) async {
    final r = await _live.post(LiveEndpoints.discountApply, body: {'indirimId': typeId}, parse: Json.map);
    if (r case Failure(:final error)) return Failure(error);
    final j = r.dataOrNull!;
    if (j['basarili'] != true || j['hakId'] == null) {
      return Failure(ValidationException(serverMessage: j['mesaj'] as String?, code: j['hataKodu'] as String?));
    }
    return Success(
      UserDiscount(
        id: j['hakId'] as String,
        typeId: typeId,
        status: ProfileMappers.discountStatus(j['durum'] as String?),
        submittedAt: DateTime.now(),
      ),
    );
  }

  /// Belge, başvuru (hak) kaydına `varlikTipi=INDIRIM, varlikId=hakId` ile bağlanır.
  // TODO(varsayım): `indirim/basvur` belgeyi `belgeId` ile de alabiliyor; mobil akış önce başvuru sonra belge
  // olduğundan bağ `varlikId` üzerinden kurulur. Panelin bu bağı görmesi backend ekibine sorulacak.
  @override
  Future<ApiResult<void>> uploadDiscountDocument(String discountId, {required String path, required String fileName}) async =>
      (await _uploader.upload(path: path, fileName: fileName, entityType: 'INDIRIM', entityId: discountId)).map((_) {});

  /// `GET dosya/belgelerim` → `BelgeOzeti[]`. Yeni belge taranırken (`TARAMA_BEKLIYOR`) kriterlerde sayılmaz.
  @override
  Future<ApiResult<List<UserDocument>>> documents() =>
      _live.get(LiveEndpoints.myFiles, parse: (d) => Json.list(d, ProfileMappers.document), cacheKey: 'profile.documents');

  /// Kriter belgesi: sunucu belgeyi rezervasyona değil kişiye bağlar; `belgeTipi` ve sahibi (`cocukId`) eşleşen,
  /// taramadan geçmiş (AKTIF) belge sayılır. Varlık tipi çocuk için COCUK, kişinin kendisi için VATANDAS.
  @override
  Future<ApiResult<void>> uploadDocument({required String path, required String fileName, String? childId, String? type}) async =>
      (await _uploader.upload(
        path: path,
        fileName: fileName,
        entityType: childId == null ? 'VATANDAS' : 'COCUK',
        childId: childId,
        documentType: type,
      )).map((_) {});

  @override
  Future<ApiResult<void>> uploadAvatar({required String path, required String fileName}) async => const Failure(notInLive);

  /// KVKK silme merkezi hesapta yürütülür; Gençlik Kulübü'nde uç yok.
  @override
  Future<ApiResult<DeleteRequestReceipt>> requestDeletion({String? reason}) async {
    // Çevrim içi silme ucu yok; site de silme talebini Destek'e yönlendiriyor. Talep uygulama içinden destek kaydı
    // ("Genel talep") olarak açılır, kayıt numarası makbuz olur. Bursa Hesabı ayrı hesaptır, merkezde silinir.
    final r = await _support.submit(
      type: SupportType.talep,
      topic: 'kvkk',
      message: [
        deletionSubject,
        'KVKK kapsamında Gençlik Kulübü hesabımın ve kişisel verilerimin silinmesini talep ediyorum.',
        if (reason != null && reason.trim().isNotEmpty) 'Gerekçe: ${reason.trim()}',
      ].join('\n'),
    );
    return r.map(
      (t) => DeleteRequestReceipt(
        requestId: t.id,
        requestNo: t.number,
        processUntil: _now().add(const Duration(days: deletionDays)),
        emailSent: false,
      ),
    );
  }

  /// Çıkış: `auth/bursa-hesap/cikis` + merkez çıkış adresi ([AuthService.signOutRemote]).
  @override
  Future<ApiResult<void>> logout() async {
    await _auth.signOutRemote();
    return const Success(null);
  }

  @override
  Future<ApiResult<List<ActiveSession>>> sessions() async {
    final token = await _refreshToken();
    return _live.get(
      LiveEndpoints.sessions,
      headers: token == null ? null : {'X-Mevcut-Refresh-Token': token},
      parse: (d) => Json.list(d, ProfileMappers.session),
    );
  }

  @override
  Future<ApiResult<void>> closeSession(String id) => _live.delete(LiveEndpoints.session(id), parse: Json.ignore);

  @override
  Future<ApiResult<int>> closeOtherSessions() async {
    final token = await _refreshToken();
    // Token yoksa sunucu bu cihazı da kapatırdı: göndermeden durdur.
    if (token == null || token.isEmpty) return const Failure(UnauthorizedException());
    return _live.post(
      LiveEndpoints.closeOtherSessions,
      body: {'mevcutRefreshToken': token},
      parse: (d) => d is num ? d.toInt() : 0,
    );
  }

  @override
  Future<ApiResult<List<MyRating>>> myRatings() =>
      _live.get(LiveEndpoints.myRatings, parse: (d) => Json.list(d, ProfileMappers.myRating), cacheKey: 'profile.ratings');

  @override
  Future<ApiResult<RatingEligibility>> ratingEligibility(RatingTarget target, String targetId, {String? lessonId}) =>
      _live.get(
        LiveEndpoints.myRating(target.code, targetId),
        query: {'dersId': ?lessonId},
        parse: (d) => ProfileMappers.ratingEligibility(Json.map(d)),
      );

  @override
  Future<ApiResult<void>> rate({
    required RatingTarget target,
    required String targetId,
    required int score,
    String? lessonId,
    String? comment,
    bool anonymous = false,
  }) async {
    final r = await _live.post(
      LiveEndpoints.rate,
      body: {
        'hedefTipi': target.code,
        'hedefId': targetId,
        'puan': score,
        'dersId': ?lessonId,
        'yorum': ?comment,
        'anonimMi': anonymous,
      },
      parse: Json.map,
    );
    return switch (r) {
      Success(:final data) when data['basarili'] == false =>
        Failure(ValidationException(code: (data['hataKodu'] as String?) ?? 'degerlendirme.reddedildi')),
      Success() => const Success(null),
      Failure(:final error) => Failure(error),
    };
  }
}
