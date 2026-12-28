import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/child_profile_codes.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/interceptors/live_token_interceptor.dart';
import '../../../core/network/live_features.dart';
import '../../models/buan/buan_badge.dart';
import '../../models/buan/buan_league.dart';
import '../../models/buan/buan_wallet.dart';
import '../../models/profile/account_ops.dart';
import '../../models/profile/account_settings.dart';
import '../../models/profile/active_session.dart';
import '../../models/profile/child_access.dart';
import '../../models/profile/child_approval.dart';
import '../../models/profile/child_profile.dart';
import '../../models/profile/delete_request.dart';
import '../../models/profile/discount.dart';
import '../../models/profile/my_rating.dart';
import '../../models/profile/profile_stats.dart';
import '../../models/profile/user_document.dart';
import '../../models/profile/user_profile.dart';
import '../../models/services/application.dart';
import '../auth_service.dart';
import '../profile_service.dart';
import 'live_document_uploader.dart';
import 'live_support_service.dart';
import 'live_survey_service.dart';
import 'mappers/buan_mappers.dart';
import 'mappers/cart_mappers.dart';
import 'mappers/profile_mappers.dart';
import 'mappers/services_mappers.dart';
import 'mappers/support_mappers.dart';

/// Canlı profil: `profil`, `profil/cocuklar`, `bildirim-tercihlerim`, `indirimlerim`, `indirim/basvur`, `dosya/*`.
/// Çocuk ekleme/kaldırma ve veli onayı `auth/bursa-hesap/cocuklar*` ile, telefon/e-posta değişimi `LiveContactChangeService` ile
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
    ChildAccess Function()? childAccess,
  }) : _live = live,
       _childAccess = childAccess ?? (() => ChildAccess.adult),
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

  /// Oturumun çocuk erişimi: çocukta veliye ait ve izni kapalı uçlar istenmez (sunucu 403 döner).
  final ChildAccess Function() _childAccess;

  /// Bu cihazın oturumunu tanımak ve "diğerlerini kapat"ta korumak için.
  final Future<String?> Function() _refreshToken;

  /// KVKK silme talebinin yasal sonuçlanma süresi (makbuzdaki tarih).
  static const deletionDays = 30;

  /// Silme talebi destek kaydının konusu (personel Türkçe okur; arayüz dilinden bağımsız).
  static const deletionSubject = 'KVKK hesap silme talebi';

  /// Canlı API'de karşılığı olmayan işlem (merkezi hesapta yapılır).
  static const notInLive = NotFoundException(code: 'live.yok');

  @override
  /// `GET profil` + seviye (`buan/seviye`, BU'AN canlıyken): başlıktaki "Sv 2 · Kâşif" çipi. Seviye okunamazsa profil
  /// yine gelir (çip çizilmez).
  Future<ApiResult<UserProfile>> me() async {
    final (profile, level) = await (
      _live.get(LiveEndpoints.profile, parse: (d) => ProfileMappers.userProfile(Json.map(d)), cacheKey: 'profile.me'),
      _buan ? _live.get(LiveEndpoints.buanLevel, parse: (d) => BuanMappers.level(Json.map(d)), cacheKey: 'buan.level') : _skip<BuanLevel>(),
    ).wait;
    final lv = level.dataOrNull;
    return lv == null || lv.name.isEmpty ? profile : profile.map((u) => u.copyWith(level: lv.level, levelName: lv.name));
  }

  static bool get _buan => LiveFeatures.on(LiveDomain.buan);
  static Future<ApiResult<T>> _skip<T>() async => Failure<T>(const UnavailableException());

  /// Ayrı istatistik ucu yok: `profil` yalnız oturumu doğrular (aynı önbellek anahtarı), sayaçlar listelerden türetilir:
  /// toplam kazanılan ← `puanlarim` özetindeki `kazanilanToplam`, kullanılan fırsat ← `firsatlarim?durum=KULLANILDI`
  /// sayfa toplamı, katıldığın etkinlik ve "ödeme bekliyor" ← `kayitlarim` durumları
  /// ([ApplicationMappers.countsAsAttended]; `profil.kayitSayisi` iptal ve ödenmemiş dahil tüm başvurulardır,
  /// kullanılmaz), "N açık" ← `anket/bekleyenler` + yanıtlanmamış
  /// `anketler/genel` ([LiveSurveyService.openCount]), ilçe sırası ← `buan/lig?kapsam=ILCE` (lige katılan), rozet vitrini ← `buan/rozetler`
  /// (kazanılanlar). Liste alınamazsa o sayaç 0 / rozet yok kalır; profil yine gelir; lig ya da rozet ucu yoksa o
  /// bölüm çizilmez ([ProfileStats.rankLive], [ProfileStats.badgesLive]).
  /// Çocuk oturumunda veliye ait anket sayacı (`anket/bekleyenler`) hiç istenmez; BUAN ya da FIRSAT kapalıysa o
  /// sayaçların uçları da istenmez (sunucu 403 `cocuk.veli_gerekli` / `izin_kapali` döner). Sayaç 0 kalır.
  @override
  Future<ApiResult<ProfileStats>> stats() async {
    final access = _childAccess();
    final buanOn = _buan && access.allows(ChildPermission.buan);
    final opportunityOn = access.allows(ChildPermission.opportunity);
    final today = DateTime.now();
    final (profile, registrations, openSurveys, earned, usedOpportunities, league, badges) = await (
      _live.get(LiveEndpoints.profile, parse: (_) => const ProfileStats(), cacheKey: 'profile.me'),
      _live.get(
        LiveEndpoints.registrations,
        parse: (d) {
          final rows = LiveJson.maps(d is Map ? d['kayitlar'] : d);
          return (
            pending: rows
                .where((j) => ApplicationMappers.status(LiveJson.str(j, 'durum'), LiveJson.str(j, 'odemeDurumu')) == ApplicationStatus.pendingPayment)
                .length,
            attended: rows.where((j) => ApplicationMappers.countsAsAttended(j, today: today, includeChildren: access.isChild)).length,
          );
        },
        cacheKey: 'live.kayitlarim',
      ),
      access.isChild ? Future.value(const Success(0)) : LiveSurveyService.openCount(_live),
      !access.allows(ChildPermission.buan) ? _skip<int>() : _live.get(
        LiveEndpoints.myPoints,
        query: const {'sayfa': 1, 'boyut': 1},
        parse: (d) => BuanMappers.points(Json.map(d)).earned,
        cacheKey: 'profile.points.earned',
      ),
      !opportunityOn ? _skip<int>() : _live.get(
        LiveEndpoints.myOpportunities,
        query: const {'durum': 'KULLANILDI', 'sayfa': 1, 'boyut': 1},
        parse: pageTotal,
        cacheKey: 'profile.opportunities.used',
      ),
      buanOn
          ? _live.get(LiveEndpoints.buanLeague, query: const {'kapsam': 'ILCE'}, parse: (d) => BuanMappers.league(Json.map(d)))
          : _skip<BuanLeague>(),
      buanOn ? _live.get(LiveEndpoints.buanBadges, parse: BuanMappers.badges, cacheKey: 'buan.badges') : _skip<List<BuanBadge>>(),
    ).wait;
    final ilce = league.dataOrNull;
    final earnedBadges = [...?badges.dataOrNull?.where((b) => b.earned)];
    return profile.map(
      (s) => s.copyWith(
        eventsAttended: registrations.dataOrNull?.attended ?? 0,
        pendingPayments: registrations.dataOrNull?.pending ?? 0,
        openSurveys: openSurveys.dataOrNull ?? 0,
        totalBuanEarned: earned.dataOrNull ?? 0,
        opportunitiesUsed: usedOpportunities.dataOrNull ?? 0,
        rankLive: ilce != null,
        districtRank: ilce != null && ilce.enabled && ilce.join == BuanLeagueJoin.joined ? ilce.me?.rank ?? 0 : 0,
        badgesLive: badges.dataOrNull != null,
        badgeCount: earnedBadges.length,
        featuredBadges: [for (final b in earnedBadges.take(4)) BuanMappers.featuredBadge(b)],
      ),
    );
  }

  /// Sayfalı canlı yanıtın toplam kayıt sayısı (`toplamKayit`); yoksa gelen satır sayısı.
  static int pageTotal(Object? d) {
    if (d is Map) {
      final total = d['toplamKayit'];
      if (total is num) return total.toInt();
      return LiveJson.maps(d['kayitlar'] ?? d['items']).length;
    }
    return LiveJson.maps(d).length;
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

  /// Veli onayı uçlarının yenileme jetonu (gövdede `refreshToken`). Sıra [addChild] ile aynı: `auth/*` erişim
  /// jetonunu yenilemez; önce yenileyebilen `profil/cocuklar` okunur, jeton o yenilemeden sonra alınır.
  Future<String?> _approvalRefreshToken() async {
    await children();
    return _refreshToken();
  }

  /// `POST auth/bursa-hesap/cocuklar/onay-istegi {refreshToken, secimKimligi}` + `Idempotency-Key` → 201
  /// `CocukOnayIstegiDto`. Aynı veliye açık istek varsa merkez onu döner.
  @override
  Future<ApiResult<ChildApprovalRequest>> requestChildApproval({required String selectionId, required String idempotencyKey}) async {
    final refresh = await _approvalRefreshToken();
    if (refresh == null) return const Failure(UnauthorizedException());
    return _live.post(
      LiveEndpoints.childApprovalRequest,
      body: {'refreshToken': refresh, 'secimKimligi': selectionId},
      headers: {'Idempotency-Key': idempotencyKey},
      parse: (d) => ProfileMappers.approvalRequest(Json.map(d)),
    );
  }

  /// `POST …/onay-istegi/{id}/durum {refreshToken}`: onaylandıysa liste sunucuda eşitlenmiş gelir.
  @override
  Future<ApiResult<ChildApprovalRequest>> childApprovalStatus(String id) async {
    final refresh = await _approvalRefreshToken();
    if (refresh == null) return const Failure(UnauthorizedException());
    return _live.post(
      LiveEndpoints.childApprovalStatus(id),
      body: {'refreshToken': refresh},
      parse: (d) => ProfileMappers.approvalRequest(Json.map(d)),
    );
  }

  /// `POST …/onay-istegi/{id}/kod-gonder {refreshToken}` → `{kodKanali, yenidenGonderSaniye}` (429 `cok_sik`).
  @override
  Future<ApiResult<ChildApprovalResend>> resendChildApprovalCode(String id) async {
    final refresh = await _approvalRefreshToken();
    if (refresh == null) return const Failure(UnauthorizedException());
    return _live.post(
      LiveEndpoints.childApprovalResend(id),
      body: {'refreshToken': refresh},
      parse: (d) => ProfileMappers.approvalResend(Json.map(d)),
    );
  }

  /// `POST …/onay-istegi/{id}/kod {refreshToken, kod}`: doğruysa çocuk bağlanır, liste eşitlenir. Kod yalnız bu gövdede.
  @override
  Future<ApiResult<ChildApprovalRequest>> submitChildApprovalCode(String id, String code) async {
    final refresh = await _approvalRefreshToken();
    if (refresh == null) return const Failure(UnauthorizedException());
    return _live.post(
      LiveEndpoints.childApprovalCode(id),
      body: {'refreshToken': refresh, 'kod': code},
      parse: (d) => ProfileMappers.approvalRequest(Json.map(d)),
    );
  }

  /// `DELETE …/onay-istegi/{id} {refreshToken}` → 204.
  @override
  Future<ApiResult<void>> cancelChildApproval(String id) async {
    final refresh = await _approvalRefreshToken();
    if (refresh == null) return const Failure(UnauthorizedException());
    return _live.delete(LiveEndpoints.childApprovalCancel(id), body: {'refreshToken': refresh}, parse: Json.ignore);
  }

  /// `POST …/onay-istekleri {refreshToken}` → `MerkeziGelenOnayIstegi[]` (veli tarafı).
  @override
  Future<ApiResult<List<IncomingChildApproval>>> incomingChildApprovals() async {
    final refresh = await _approvalRefreshToken();
    if (refresh == null) return const Failure(UnauthorizedException());
    return _live.post(
      LiveEndpoints.childApprovalIncoming,
      body: {'refreshToken': refresh},
      parse: (d) => Json.list(d, ProfileMappers.incomingApproval),
    );
  }

  /// `POST …/onay-istekleri/{id}/onayla` ya da `…/reddet` `{refreshToken}` → 204.
  @override
  Future<ApiResult<void>> decideChildApproval(String id, {required bool approve}) async {
    final refresh = await _approvalRefreshToken();
    if (refresh == null) return const Failure(UnauthorizedException());
    return _live.post(
      approve ? LiveEndpoints.childApprovalApprove(id) : LiveEndpoints.childApprovalReject(id),
      body: {'refreshToken': refresh},
      parse: Json.ignore,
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

  /// `POST indirim/basvur {indirimId, belgeId?}` → `IndirimBasvuruSonucu {basarili, hakId, durum, hataKodu, mesaj}`.
  /// Belge zorunlu tanımda sunucu belgesiz başvuruyu `indirim.belge_zorunlu` ile reddeder; belge önce
  /// [uploadDiscountDocument] ile yüklenir, kimliği [documentId] ile gider.
  @override
  Future<ApiResult<UserDiscount>> createDiscount(String typeId, {String? documentId, String? idempotencyKey}) async {
    final r = await _live.post(
      LiveEndpoints.discountApply,
      body: {'indirimId': typeId, 'belgeId': ?documentId},
      parse: Json.map,
    );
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

  /// Başvuru belgesi başvurudan ÖNCE yüklenir (site ile aynı: `varlikTipi=INDIRIM`, `varlikId` yok); dönen
  /// `belgeId` [createDiscount]'a gider. Sunucu (`BelgeKoprusu.BasvuruBelgesiMi`) kişinin kendi, yüklemesi
  /// tamamlanmış ve virüslü olmayan belgesini kabul eder.
  @override
  Future<ApiResult<String>> uploadDiscountDocument({required String path, required String fileName}) =>
      _uploader.upload(path: path, fileName: fileName, entityType: 'INDIRIM');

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

  /// KVKK silme merkezi hesapta yürütülür; Gençlik Kulübü'nde uç yok.
  @override
  Future<ApiResult<DeleteRequestReceipt>> requestDeletion({String? reason}) async {
    // Çevrim içi silme ucu yok; site de silme talebini Destek'e yönlendiriyor. Talep uygulama içinden destek kaydı
    // olarak açılır (konu panelden: KVKK/hesap adlı konu, yoksa "Diğer"), kayıt numarası makbuz olur. Bursa Hesabı
    // ayrı hesaptır, merkezde silinir.
    final cats = await _support.categories();
    if (cats case Failure(:final error)) return Failure(error);
    final category = SupportMappers.deletionCategory(cats.dataOrNull!);
    if (category == null) return const Failure(NotFoundException(code: 'ticket.kategori_yok'));
    final r = await _support.submit(
      categoryId: category.id,
      subject: deletionSubject,
      message: [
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

  /// Çıkış: `auth/bursa-hesap/cikis` + merkez çıkış adresi ([AuthService.signOutRemote]). Veli bağlamış çocuk
  /// oturumunda 403 `cocuk.cikis_onayi_gerekli` (çıkış PIN/veli onayıyla) [ForbiddenException] olarak döner.
  @override
  Future<ApiResult<void>> logout() async {
    try {
      await _auth.signOutRemote();
    } on ChildLogoutApprovalRequired {
      return const Failure(ForbiddenException(code: ChildProfileCodes.logoutApprovalRequired));
    }
    return const Success(null);
  }

  /// Yenileme jetonu başlığa/gövdeye yalnız işaret olarak konur: jeton bu arada dönerse (istek öncesi yenileme, 401
  /// tekrarı) [LiveTokenInterceptor] gönderim anında güncelini yazar; yoksa bu cihaz tanınmaz ya da kapatılırdı.
  @override
  Future<ApiResult<List<ActiveSession>>> sessions() async {
    final token = await _refreshToken();
    return _live.get(
      LiveEndpoints.sessions,
      headers: token == null ? null : {LiveTokenInterceptor.currentRefreshHeader: token},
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
      body: {LiveTokenInterceptor.currentRefreshField: token},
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
