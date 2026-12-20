import 'package:dio/dio.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_endpoints.dart';
import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../../core/network/dio_client.dart';
import '../models/profile/account_ops.dart';
import '../models/profile/account_settings.dart';
import '../models/profile/active_session.dart';
import '../models/profile/child_approval.dart';
import '../models/profile/child_profile.dart';
import '../models/profile/delete_request.dart';
import '../models/profile/discount.dart';
import '../models/profile/my_rating.dart';
import '../models/profile/profile_stats.dart';
import '../models/profile/user_document.dart';
import '../models/profile/user_profile.dart';

/// Profil uç noktaları: kullanıcı, istatistik, iletişim, şifre, tercihler, çocuklar, indirimler, KVKK silme.
class ProfileService {
  ProfileService(this._client);

  final DioClient _client;

  static final _isoDate = DateFormat('yyyy-MM-dd');

  Future<ApiResult<UserProfile>> me() =>
      _client.get(ApiEndpoints.me, parse: (d) => UserProfile.fromJson(Json.map(d)), cacheKey: 'profile.me');

  Future<ApiResult<ProfileStats>> stats() =>
      _client.get(ApiEndpoints.meStats, parse: (d) => ProfileStats.fromJson(Json.map(d)), cacheKey: 'profile.stats');

  /// Yeni telefon / e-postaya OTP gönderir.
  Future<ApiResult<ContactChallenge>> updateContact(ContactKind kind, String value) => _client.put(
    ApiEndpoints.updateContact,
    body: {'type': kind.name, 'value': value},
    parse: (d) => ContactChallenge.fromJson(Json.map(d)),
  );

  Future<ApiResult<void>> verifyContact(String challengeId, String code) =>
      _client.post(ApiEndpoints.verifyContact, body: {'challengeId': challengeId, 'code': code}, parse: Json.ignore);

  Future<ApiResult<void>> changePassword({required String current, required String next}) =>
      _client.post(ApiEndpoints.changePassword, body: {'currentPassword': current, 'newPassword': next}, parse: Json.ignore);

  Future<ApiResult<NotificationPrefs>> preferences() =>
      _client.get(ApiEndpoints.preferences, parse: (d) => NotificationPrefs.fromJson(Json.map(d)), cacheKey: 'profile.preferences');

  Future<ApiResult<void>> updatePreferences(NotificationPrefs prefs) =>
      _client.put(ApiEndpoints.preferences, body: prefs.toJson(), parse: Json.ignore);

  Future<ApiResult<List<ChildProfile>>> children() =>
      _client.get(ApiEndpoints.children, parse: (d) => Json.list(d, ChildProfile.fromJson), cacheKey: 'profile.children');

  /// Listeyi kaynağından tazeler (canlıda merkezi hesapla eşitleme). Mock: yeniden okuma.
  Future<ApiResult<List<ChildProfile>>> refreshChildren() => children();

  /// Çocuk ekleme formu gösterilsin mi. Mock: hep açık.
  Future<ApiResult<bool>> childAddAvailable() async => const Success(true);

  /// Bursa Hesabı'na bağlı işlemlerin durumu (çocuk ekleme/kaldırma, telefon/e-posta değişimi). Mock: hepsi açık.
  Future<ApiResult<AccountOps>> accountOperations() async => const Success(AccountOps.allOpen);

  /// TCKN yalnız bu istekte gider; hiçbir yerde saklanmaz/önbelleğe yazılmaz (KVKK).
  Future<ApiResult<ChildAddResult>> addChild({required String tckn, required DateTime birthDate, required String idempotencyKey}) async =>
      (await _client.post(
        ApiEndpoints.children,
        body: {'tckn': tckn, 'birthDate': _isoDate.format(birthDate), 'guardianDeclaration': true},
        headers: {'Idempotency-Key': idempotencyKey},
        parse: (d) => ChildProfile.fromJson(Json.map(d)),
      )).map((c) => ChildAddResult(added: c));

  /// Çocuğu veliden ayırır, güncel listeyi döner. Mock sözleşmesinde uç yok: mevcut liste o çocuk olmadan.
  Future<ApiResult<List<ChildProfile>>> removeChild({required String id, required String idempotencyKey}) async =>
      (await children()).map((list) => list.where((c) => c.id != id).toList());

  // Veli onayı (hesap karar 0005): mock sözleşmesinde uç yok. Mock ekleme 409 `veli_onayi_gerekli` dönmediğinden
  // isteyen akışı açılmaz; gelen istek listesi boştur (kart çizilmez).

  /// Seçilen veliden onay ister; [idempotencyKey] gönderim başına.
  Future<ApiResult<ChildApprovalRequest>> requestChildApproval({required String selectionId, required String idempotencyKey}) async =>
      const Failure(NotFoundException());

  /// İsteğin durumu; onaylandıysa güncel çocuk listesiyle.
  Future<ApiResult<ChildApprovalRequest>> childApprovalStatus(String id) async => const Failure(NotFoundException());

  Future<ApiResult<ChildApprovalResend>> resendChildApprovalCode(String id) async => const Failure(NotFoundException());

  /// Velinin verdiği kod; doğruysa çocuk bağlanır.
  Future<ApiResult<ChildApprovalRequest>> submitChildApprovalCode(String id, String code) async => const Failure(NotFoundException());

  Future<ApiResult<void>> cancelChildApproval(String id) async => const Failure(NotFoundException());

  /// Bu veliye gelen bekleyen onay istekleri.
  Future<ApiResult<List<IncomingChildApproval>>> incomingChildApprovals() async => const Success([]);

  /// Gelen isteği onaylar ([approve]) ya da reddeder.
  Future<ApiResult<void>> decideChildApproval(String id, {required bool approve}) async => const Failure(NotFoundException());

  Future<ApiResult<List<DiscountType>>> discountTypes() =>
      _client.get(ApiEndpoints.discountTypes, parse: (d) => Json.list(d, DiscountType.fromJson), cacheKey: 'profile.discountTypes');

  Future<ApiResult<List<UserDiscount>>> discounts() =>
      _client.get(ApiEndpoints.discounts, parse: (d) => Json.list(d, UserDiscount.fromJson), cacheKey: 'profile.discounts');

  /// [discounts]'ın son saklanan yanıtı (ağa çıkmaz); yoksa null.
  List<UserDiscount>? cachedDiscounts() => _client.cached('profile.discounts', parse: (d) => Json.list(d, UserDiscount.fromJson));

  Future<ApiResult<UserDiscount>> createDiscount(String typeId, {String? documentId, String? idempotencyKey}) => _client.post(
    ApiEndpoints.discounts,
    body: {'typeId': typeId, 'documentId': ?documentId},
    headers: idempotencyKey == null ? null : {'Idempotency-Key': idempotencyKey},
    parse: (d) => UserDiscount.fromJson(Json.map(d)),
  );

  /// "Belgelerim". Mock sözleşmesinde yok → boş liste.
  Future<ApiResult<List<UserDocument>>> documents() async => const Success([]);

  /// Başvuru kriterleri için belge (sahibi [childId] ya da kişinin kendisi, türü [type]). Mock sözleşmesinde yok.
  Future<ApiResult<void>> uploadDocument({required String path, required String fileName, String? childId, String? type}) async =>
      const Failure(NotFoundException());

  /// Başvuru belgesi başvurudan önce yüklenir; dönen belge kimliği [createDiscount]'a gider.
  Future<ApiResult<String>> uploadDiscountDocument({required String path, required String fileName}) async =>
      _client.upload(
        ApiEndpoints.discountDocument,
        form: FormData.fromMap({'file': await MultipartFile.fromFile(path, filename: fileName)}),
        parse: (d) => Json.map(d)['documentId'] as String,
      );

  Future<ApiResult<void>> uploadAvatar({required String path, required String fileName}) async => _client.upload(
    ApiEndpoints.meAvatar,
    form: FormData.fromMap({'file': await MultipartFile.fromFile(path, filename: fileName)}),
    parse: Json.ignore,
  );

  Future<ApiResult<DeleteRequestReceipt>> requestDeletion({String? reason}) => _client.post(
    ApiEndpoints.deleteAccount,
    body: {'reason': ?reason},
    parse: (d) => DeleteRequestReceipt.fromJson(Json.map(d)),
  );

  Future<ApiResult<void>> logout() => _client.post(ApiEndpoints.logout, parse: Json.ignore);

  // Mock'ta açık oturum ve değerlendirme uçları yok: demo veri bellekte.
  final List<ActiveSession> _demoSessions = [
    ActiveSession(id: 'bu', deviceType: 'MOBIL', deviceName: 'Bu telefon', lastUsed: DateTime.now(), isCurrent: true),
    ActiveSession(
      id: 'web',
      deviceType: 'WEB',
      deviceName: 'Chrome · Windows',
      lastUsed: DateTime.now().subtract(const Duration(days: 2)),
    ),
  ];

  Future<ApiResult<List<ActiveSession>>> sessions() async => Success(List.of(_demoSessions));

  Future<ApiResult<void>> closeSession(String id) async {
    _demoSessions.removeWhere((s) => s.id == id && !s.isCurrent);
    return const Success(null);
  }

  /// Kapatılan oturum sayısı.
  Future<ApiResult<int>> closeOtherSessions() async {
    final n = _demoSessions.where((s) => !s.isCurrent).length;
    _demoSessions.removeWhere((s) => !s.isCurrent);
    return Success(n);
  }

  Future<ApiResult<List<MyRating>>> myRatings() async => const Success([]);

  Future<ApiResult<RatingEligibility>> ratingEligibility(RatingTarget target, String targetId, {String? lessonId}) async =>
      const Success(RatingEligibility(allowed: true));

  Future<ApiResult<void>> rate({
    required RatingTarget target,
    required String targetId,
    required int score,
    String? lessonId,
    String? comment,
    bool anonymous = false,
  }) async => const Success(null);
}
