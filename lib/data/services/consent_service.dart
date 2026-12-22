import '../../core/network/api_result.dart';
import '../../core/network/app_exception.dart';
import '../models/profile/consent.dart';

/// "Onaylarım" ve belge bağlantısı. Mock sözleşmesinde karşılığı yok ([UnavailableException]): ekranlar ve başvuru
/// öncesi onay kapısı yalnız canlıda çalışır. Canlısı `LiveConsentService`.
class ConsentService {
  const ConsentService();

  /// [programId]: o programın kurumunun metin seti (proje kararı 0015); program yoksa [institutionId] kurumunun seti
  /// (antrenman kaydı onayı); ikisi de yoksa genel set.
  Future<ApiResult<List<ConsentStatus>>> consents({String? programId, String? institutionId}) async =>
      const Failure(UnavailableException());

  /// Seçili metinleri onaylar (yalnız yürürlükteki sürüm kabul edilir); [programId] verilirse onay o sete yazılır.
  Future<ApiResult<ConsentApproveResult>> approve(List<String> textIds, {String? programId, String? institutionId}) async =>
      const Failure(UnavailableException());

  /// Belgenin süreli indirme adresi. [inline]: tarayıcıda görüntülenecek biçimde (PDF/görsel).
  Future<ApiResult<Uri>> documentUrl(String documentId, {bool inline = true}) async => const Failure(UnavailableException());
}
