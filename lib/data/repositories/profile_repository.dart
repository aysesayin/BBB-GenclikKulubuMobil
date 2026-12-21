import '../../core/network/api_result.dart';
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
import '../services/profile_service.dart';

/// Profil, hesap ayarları, çocuk ve indirim işlemleri.
abstract interface class ProfileRepository {
  Future<ApiResult<UserProfile>> me();
  Future<ApiResult<ProfileStats>> stats();

  Future<ApiResult<ContactChallenge>> updateContact(ContactKind kind, String value);
  Future<ApiResult<void>> verifyContact(String challengeId, String code);
  Future<ApiResult<void>> changePassword({required String current, required String next});

  Future<ApiResult<NotificationPrefs>> preferences();
  Future<ApiResult<void>> updatePreferences(NotificationPrefs prefs);

  Future<ApiResult<List<ChildProfile>>> children();

  /// Çocuk listesini kaynağından tazeler (canlı: Bursa Hesabı ile eşitleme).
  Future<ApiResult<List<ChildProfile>>> refreshChildren();

  /// Çocuk ekleme formu açık mı (canlı: Bursa Hesabı ekleme yetkisi yapılandırılmış mı).
  Future<ApiResult<bool>> childAddAvailable();

  /// Bursa Hesabı'na bağlı işlemlerin durumu: açık / yeniden giriş gerekir / yakında (canlı: `auth/bursa-hesap/islemler`).
  Future<ApiResult<AccountOps>> accountOperations();

  /// [idempotencyKey] gönderim başına üretilir; yalnız ağ hatasından sonra aynı gönderim için yeniden kullanılır.
  Future<ApiResult<ChildAddResult>> addChild({required String tckn, required DateTime birthDate, required String idempotencyKey});

  /// Çocuğu veliden ayırır; güncel çocuk listesi döner. Anahtar kuralı [addChild] ile aynı.
  Future<ApiResult<List<ChildProfile>>> removeChild({required String id, required String idempotencyKey});

  /// Veli onayı (hesap karar 0005): ekleme `409 cocuk_ekleme.veli_onayi_gerekli` dönünce seçilen veliden onay ister.
  /// [idempotencyKey] gönderim başına; yalnız ağ hatasından sonra aynı seçim için yeniden kullanılır.
  Future<ApiResult<ChildApprovalRequest>> requestChildApproval({required String selectionId, required String idempotencyKey});

  /// İsteğin durumu; onaylandıysa güncel çocuk listesiyle.
  Future<ApiResult<ChildApprovalRequest>> childApprovalStatus(String id);

  /// Veliye kodu yeniden gönderir.
  Future<ApiResult<ChildApprovalResend>> resendChildApprovalCode(String id);

  /// Velinin verdiği kod; doğruysa çocuk bağlanır, liste eşitlenmiş gelir.
  Future<ApiResult<ChildApprovalRequest>> submitChildApprovalCode(String id, String code);

  /// İsteyen bekleyen isteği iptal eder.
  Future<ApiResult<void>> cancelChildApproval(String id);

  /// Bu veliye gelen bekleyen onay istekleri.
  Future<ApiResult<List<IncomingChildApproval>>> incomingChildApprovals();

  /// Gelen isteği onaylar ([approve] true) ya da reddeder.
  Future<ApiResult<void>> decideChildApproval(String id, {required bool approve});

  Future<ApiResult<List<DiscountType>>> discountTypes();
  Future<ApiResult<List<UserDiscount>>> discounts();

  /// [discounts]'ın cihazda saklı son yanıtı (ağa çıkmaz): ekran yanıtı beklerken bunu çizer. Yoksa null.
  List<UserDiscount>? cachedDiscounts();
  /// İndirim başvurusu; belge gereken türde [documentId] ([uploadDiscountDocument]'ın döndüğü kimlik) zorunludur.
  Future<ApiResult<UserDiscount>> createDiscount(String typeId, {String? documentId, String? idempotencyKey});

  /// Başvuru belgesini başvurudan önce yükler; belge kimliğini döner.
  Future<ApiResult<String>> uploadDiscountDocument({required String path, required String fileName});

  /// "Belgelerim": yüklenen belgeler ve durumları.
  Future<ApiResult<List<UserDocument>>> documents();

  /// Başvuru kriterleri için belge yükler (sahibi [childId] ya da kişinin kendisi, türü [type]).
  Future<ApiResult<void>> uploadDocument({required String path, required String fileName, String? childId, String? type});

  Future<ApiResult<void>> uploadAvatar({required String path, required String fileName});

  /// KVKK hesap silme talebi; makbuz (talep no + süreç bitiş tarihi) döner.
  Future<ApiResult<DeleteRequestReceipt>> requestDeletion({String? reason});
  Future<ApiResult<void>> logout();

  /// Ayarlar › Açık oturumlar.
  Future<ApiResult<List<ActiveSession>>> sessions();
  Future<ApiResult<void>> closeSession(String id);
  Future<ApiResult<int>> closeOtherSessions();

  /// Değerlendirmelerim ve puanlama.
  Future<ApiResult<List<MyRating>>> myRatings();
  Future<ApiResult<RatingEligibility>> ratingEligibility(RatingTarget target, String targetId, {String? lessonId});
  Future<ApiResult<void>> rate({
    required RatingTarget target,
    required String targetId,
    required int score,
    String? lessonId,
    String? comment,
    bool anonymous = false,
  });
}

class ProfileRepositoryImpl implements ProfileRepository {
  ProfileRepositoryImpl(this._service);

  final ProfileService _service;

  @override
  Future<ApiResult<UserProfile>> me() => _service.me();

  @override
  Future<ApiResult<ProfileStats>> stats() => _service.stats();

  @override
  Future<ApiResult<ContactChallenge>> updateContact(ContactKind kind, String value) => _service.updateContact(kind, value);

  @override
  Future<ApiResult<void>> verifyContact(String challengeId, String code) => _service.verifyContact(challengeId, code);

  @override
  Future<ApiResult<void>> changePassword({required String current, required String next}) =>
      _service.changePassword(current: current, next: next);

  @override
  Future<ApiResult<NotificationPrefs>> preferences() => _service.preferences();

  @override
  Future<ApiResult<void>> updatePreferences(NotificationPrefs prefs) => _service.updatePreferences(prefs);

  @override
  Future<ApiResult<List<ChildProfile>>> children() => _service.children();

  @override
  Future<ApiResult<List<ChildProfile>>> refreshChildren() => _service.refreshChildren();

  @override
  Future<ApiResult<bool>> childAddAvailable() => _service.childAddAvailable();

  @override
  Future<ApiResult<AccountOps>> accountOperations() => _service.accountOperations();

  @override
  Future<ApiResult<ChildAddResult>> addChild({required String tckn, required DateTime birthDate, required String idempotencyKey}) =>
      _service.addChild(tckn: tckn, birthDate: birthDate, idempotencyKey: idempotencyKey);

  @override
  Future<ApiResult<List<ChildProfile>>> removeChild({required String id, required String idempotencyKey}) =>
      _service.removeChild(id: id, idempotencyKey: idempotencyKey);

  @override
  Future<ApiResult<ChildApprovalRequest>> requestChildApproval({required String selectionId, required String idempotencyKey}) =>
      _service.requestChildApproval(selectionId: selectionId, idempotencyKey: idempotencyKey);

  @override
  Future<ApiResult<ChildApprovalRequest>> childApprovalStatus(String id) => _service.childApprovalStatus(id);

  @override
  Future<ApiResult<ChildApprovalResend>> resendChildApprovalCode(String id) => _service.resendChildApprovalCode(id);

  @override
  Future<ApiResult<ChildApprovalRequest>> submitChildApprovalCode(String id, String code) => _service.submitChildApprovalCode(id, code);

  @override
  Future<ApiResult<void>> cancelChildApproval(String id) => _service.cancelChildApproval(id);

  @override
  Future<ApiResult<List<IncomingChildApproval>>> incomingChildApprovals() => _service.incomingChildApprovals();

  @override
  Future<ApiResult<void>> decideChildApproval(String id, {required bool approve}) => _service.decideChildApproval(id, approve: approve);

  @override
  Future<ApiResult<List<DiscountType>>> discountTypes() => _service.discountTypes();

  @override
  Future<ApiResult<List<UserDiscount>>> discounts() => _service.discounts();

  @override
  List<UserDiscount>? cachedDiscounts() => _service.cachedDiscounts();

  @override
  Future<ApiResult<UserDiscount>> createDiscount(String typeId, {String? documentId, String? idempotencyKey}) =>
      _service.createDiscount(typeId, documentId: documentId, idempotencyKey: idempotencyKey);

  @override
  Future<ApiResult<String>> uploadDiscountDocument({required String path, required String fileName}) =>
      _service.uploadDiscountDocument(path: path, fileName: fileName);

  @override
  Future<ApiResult<List<UserDocument>>> documents() => _service.documents();

  @override
  Future<ApiResult<void>> uploadDocument({required String path, required String fileName, String? childId, String? type}) =>
      _service.uploadDocument(path: path, fileName: fileName, childId: childId, type: type);

  @override
  Future<ApiResult<void>> uploadAvatar({required String path, required String fileName}) =>
      _service.uploadAvatar(path: path, fileName: fileName);

  @override
  Future<ApiResult<DeleteRequestReceipt>> requestDeletion({String? reason}) => _service.requestDeletion(reason: reason);

  @override
  Future<ApiResult<void>> logout() => _service.logout();

  @override
  Future<ApiResult<List<ActiveSession>>> sessions() => _service.sessions();

  @override
  Future<ApiResult<void>> closeSession(String id) => _service.closeSession(id);

  @override
  Future<ApiResult<int>> closeOtherSessions() => _service.closeOtherSessions();

  @override
  Future<ApiResult<List<MyRating>>> myRatings() => _service.myRatings();

  @override
  Future<ApiResult<RatingEligibility>> ratingEligibility(RatingTarget target, String targetId, {String? lessonId}) =>
      _service.ratingEligibility(target, targetId, lessonId: lessonId);

  @override
  Future<ApiResult<void>> rate({
    required RatingTarget target,
    required String targetId,
    required int score,
    String? lessonId,
    String? comment,
    bool anonymous = false,
  }) => _service.rate(target: target, targetId: targetId, score: score, lessonId: lessonId, comment: comment, anonymous: anonymous);
}
