import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../models/profile/account_settings.dart';
import '../../models/profile/child_profile.dart';
import '../../models/profile/delete_request.dart';
import '../../models/profile/discount.dart';
import '../../models/profile/profile_stats.dart';
import '../../models/profile/user_profile.dart';
import '../auth_service.dart';
import '../profile_service.dart';
import 'live_document_uploader.dart';
import 'mappers/profile_mappers.dart';

/// Canlı profil: `profil`, `profil/cocuklar`, `bildirim-tercihlerim`, `indirimlerim`, `indirim/basvur`, `dosya/*`.
/// Merkezi hesapta (hesap.bursa.bel.tr) kimlik/iletişim/çocuk/parola/avatar/silme orada yönetilir → `live.yok`.
class LiveProfileService extends ProfileService {
  LiveProfileService(super.live, {required AuthService authService, LiveDocumentUploader? uploader})
    : _live = live,
      _auth = authService,
      _uploader = uploader ?? LiveDocumentUploader(live);

  final DioClient _live;
  final AuthService _auth;
  final LiveDocumentUploader _uploader;

  /// Canlı API'de karşılığı olmayan işlem (merkezi hesapta yapılır).
  static const notInLive = NotFoundException(code: 'live.yok');

  @override
  Future<ApiResult<UserProfile>> me() =>
      _live.get(LiveEndpoints.profile, parse: (d) => ProfileMappers.userProfile(Json.map(d)), cacheKey: 'profile.me');

  /// Ayrı istatistik ucu yok; `profil` yanıtındaki sayaçlardan türetilir (aynı önbellek anahtarı).
  @override
  Future<ApiResult<ProfileStats>> stats() =>
      _live.get(LiveEndpoints.profile, parse: (d) => ProfileMappers.statsFromProfile(Json.map(d)), cacheKey: 'profile.me');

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

  /// Canlı PUT tüm kanalları ister → önce mevcut tercih okunur, dil ayrı uçtan (`profil/dil`) güncellenir.
  @override
  Future<ApiResult<void>> updatePreferences(NotificationPrefs prefs) async {
    final current = await _live.get(LiveEndpoints.notificationPrefs, parse: Json.map);
    if (current case Failure(:final error)) return Failure(error);
    final put = await _live.put(
      LiveEndpoints.notificationPrefs,
      body: ProfileMappers.prefsBody(prefs, current.dataOrNull!),
      parse: Json.ignore,
    );
    if (put case Failure(:final error)) return Failure(error);
    return _live.put(LiveEndpoints.profileLanguage, body: {'dil': prefs.language}, parse: Json.ignore);
  }

  @override
  Future<ApiResult<List<ChildProfile>>> children() =>
      _live.get(LiveEndpoints.children, parse: (d) => Json.list(d, ProfileMappers.child), cacheKey: 'profile.children');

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

  @override
  Future<ApiResult<void>> uploadAvatar({required String path, required String fileName}) async => const Failure(notInLive);

  /// KVKK silme merkezi hesapta yürütülür; Gençlik Kulübü'nde uç yok.
  @override
  Future<ApiResult<DeleteRequestReceipt>> requestDeletion({String? reason}) async => const Failure(notInLive);

  /// Çıkış: `auth/bursa-hesap/cikis` + merkez çıkış adresi ([AuthService.signOutRemote]).
  @override
  Future<ApiResult<void>> logout() async {
    await _auth.signOutRemote();
    return const Success(null);
  }
}
