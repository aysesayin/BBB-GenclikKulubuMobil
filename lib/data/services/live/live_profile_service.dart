import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/profile/account_settings.dart';
import '../../models/profile/child_profile.dart';
import '../../models/profile/delete_request.dart';
import '../../models/profile/discount.dart';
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
/// Merkezi hesapta (hesap.bursa.bel.tr) kimlik/iletişim/çocuk/parola/avatar orada yönetilir → `live.yok`.
/// Hesap silme: KVKK talebi destek kaydı olarak ([requestDeletion]).
class LiveProfileService extends ProfileService {
  LiveProfileService(
    super.live, {
    required AuthService authService,
    LiveDocumentUploader? uploader,
    LiveSupportService? support,
    DateTime Function()? now,
  }) : _live = live,
       _auth = authService,
       _uploader = uploader ?? LiveDocumentUploader(live),
       _support = support ?? LiveSupportService(live),
       _now = now ?? DateTime.now;

  final DioClient _live;
  final AuthService _auth;
  final LiveDocumentUploader _uploader;
  final LiveSupportService _support;
  final DateTime Function() _now;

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

  /// `POST profil/cocuk` yalnız yerel kimlikte (404); çocuklar Bursa Hesabı'nda yönetilir.
  @override
  Future<ApiResult<ChildProfile>> addChild({required String tckn, required DateTime birthDate}) async => const Failure(notInLive);

  /// Vatandaşa açık tanım listesi yok → mevcut haklardan türetilir (yeniden başvuru).
  @override
  Future<ApiResult<List<DiscountType>>> discountTypes() async => (await discounts()).map(ProfileMappers.discountTypesFrom);

  @override
  Future<ApiResult<List<UserDiscount>>> discounts() =>
      _live.get(LiveEndpoints.myDiscounts, parse: (d) => Json.list(d, ProfileMappers.discount), cacheKey: 'profile.discounts');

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
}
