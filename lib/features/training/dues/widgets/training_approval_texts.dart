import '../../../../core/network/app_exception.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../l10n/l10n.dart';

/// Antrenman üye onayı (GK-038) uçlarının hata kodları.
abstract final class TrainingApprovalCodes {
  /// 422: kurumun güncel hukuki metinleri onaylanmamış (ek `eksikTipler`); kart Onaylarım bağlantısını gösterir.
  static const consentMissing = 'sepet.onay_eksik';

  /// 422: kurumun metni yayında değil; kabul şimdilik kapalı.
  static const textsUnpublished = 'onay.metin_yayinda_degil';

  /// 422: kayıt grubun cinsiyet şartına uymuyor (sunucu metni gösterilir).
  static const genderRule = 'antrenman.cinsiyet_sarti';

  /// 404: başkasının ya da artık onay beklemeyen kayıt (sunucu metni gösterilir).
  static const notFound = 'antrenman.onay_bulunamadi';

  /// Bu kodlardan sonra liste yeniden okunur: kart güncel `eksikOnaylar` / `metinYok` ile çizilir.
  static bool needsReload(AppException e) => e.code == consentMissing || e.code == textsUnpublished;
}

/// Kabul/ret hatasının metni; site `AntrenmanOnayKarti` ile aynı sıra: çevirisi olan kod (`hata.<kod>`), yoksa sunucu
/// metni, o da yoksa "İşlem yapılamadı" (`antrenman.onay.hata`).
String trainingApprovalErrorFor(AppLocalizations l, AppException e) {
  if (isUnavailable(e)) return l.errorUnavailable;
  if (childProfileMessageFor(l, e) case final m?) return m;
  if (e.code == TrainingApprovalCodes.textsUnpublished) return l.trnOnayErrTextsUnpublished;
  if (e.serverMessage case final m? when m.trim().isNotEmpty) return m;
  if (e is NetworkException) return offlineMessageOf(l);
  return l.trnOnayError;
}
