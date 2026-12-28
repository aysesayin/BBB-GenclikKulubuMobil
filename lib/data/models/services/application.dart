import 'package:freezed_annotation/freezed_annotation.dart';

import '../home/app_link.dart';
import 'escort.dart';

export 'escort.dart';

part 'application.freezed.dart';
part 'application.g.dart';

/// [documentReview]: başvuru istenen belgelerin personel incelemesinde (canlı `BELGE_INCELEMEDE`, proje kararı 0013);
/// yer tutulur, belgeler uygun bulununca kayıt kesinleşir ya da ödeme adımı açılır. [left]: kişi programı bıraktı
/// (canlı `BIRAKTI`); site gibi iptal sayılmaz, Geçmiş'te görünür. [paymentIncomplete]: ödeme süresi doldu ya da ödeme
/// reddedildi (canlı `odemeTamamlanmadi`; sunucuda durum IPTAL kalır): kayıt oluşmadı, ücret çekilmedi, iptal denmez.
enum ApplicationStatus {
  approved,
  accepted,
  pendingPayment,
  waitlist,
  documentReview,
  attended,
  left,
  paymentIncomplete,
  cancelled,
  rejected,
  unknown,
}

/// İptal talebinin yaşam döngüsü (canlı `IptalTalebiDurumu`, proje kararı 0014).
enum CancelRequestStatus { pending, approved, rejected, withdrawn, closed, unknown }

/// Ödemeli kaydın iptal talebi (`IptalTalebiOzetDto`): yönetici onaylarsa kayıt iptal olur ve iade kurumun yöntemiyle
/// başlar; reddederse kayıt değişmez ([decisionNote] zorunlu not).
@freezed
abstract class CancelRequest with _$CancelRequest {
  const CancelRequest._();

  const factory CancelRequest({
    required String id,
    @JsonKey(unknownEnumValue: CancelRequestStatus.unknown) @Default(CancelRequestStatus.unknown) CancelRequestStatus status,
    DateTime? requestedAt,
    DateTime? decidedAt,
    String? decisionNote,
    num? refundAmount,
    @Default(false) bool hasDocument,
    String? note,
  }) = _CancelRequest;

  factory CancelRequest.fromJson(Map<String, dynamic> json) => _$CancelRequestFromJson(json);

  bool get pending => status == CancelRequestStatus.pending;
}

/// Başvurunun istenen belge özeti (canlı `belgeDurumu`): inceleniyor · uygun · geri çevrildi (yeniden yüklenecek).
enum DocumentReview { pending, approved, returned }

/// Bekleme listesinden yer açıldı: süreli teklif (canlı `bekleme-teklifleri`). Yer bu kişi için ayrılmıştır; kabul
/// edilince kayıt onaylanır, reddedilince ya da [deadline] geçince yer sıradakine geçer.
@immutable
class WaitlistOffer {
  const WaitlistOffer({
    required this.id,
    required this.applicationId,
    required this.title,
    required this.deadline,
    this.place = '',
    this.group = '',
  });

  final String id, applicationId, title, place, group;

  /// Son yanıt zamanı (sunucu saati, UTC).
  final DateTime deadline;
}

/// Vazgeçme düğmesinin türü: İptal / Vazgeç / İptal talebi.
enum CancelKind { cancel, withdraw, request }

enum ApplicationSource { service, event, unknown }

/// Kaydın ders takvimi (canlı `baslangicTarihi`, `bitisTarihi`, `dersGunleri`, saatler); seansta tek gün. Saatler İstanbul
/// duvar saatidir. "Takvime ekle" bundan üretilir.
@freezed
abstract class LessonSchedule with _$LessonSchedule {
  const factory LessonSchedule({
    required DateTime startsOn,
    required DateTime endsOn,

    /// `HH:mm`.
    required String startTime,
    required String endTime,

    /// ISO hafta günleri (1 = Pazartesi … 7 = Pazar); boşsa tek gün ([startsOn]).
    @Default(<int>[]) List<int> weekdays,
  }) = _LessonSchedule;

  factory LessonSchedule.fromJson(Map<String, dynamic> json) => _$LessonScheduleFromJson(json);
}

@freezed
abstract class ApplicationTicket with _$ApplicationTicket {
  const factory ApplicationTicket({
    required String qrToken,
    @Default('') String code,

    /// Süreli QR'ın bitişi (canlı `gecerlilik`); geçince yeniden üretilir.
    DateTime? validUntil,
  }) = _ApplicationTicket;

  factory ApplicationTicket.fromJson(Map<String, dynamic> json) => _$ApplicationTicketFromJson(json);
}

/// `GET /applications?status=` — kota bilgisi ([quotaNote]) aynı yanıtta.
@freezed
abstract class Application with _$Application {
  const Application._();

  const factory Application({
    required String id,
    required String title,
    @Default('') String subtitle,
    @JsonKey(unknownEnumValue: ApplicationStatus.unknown) @Default(ApplicationStatus.unknown) ApplicationStatus status,
    @Default(false) bool paid,
    DateTime? paymentDueAt,
    int? earnedBuan,

    /// İptal sonrası tanımlanan bakiye kuponu (rapor telafisi).
    num? couponAmount,
    @Default(false) bool medicalMakeUp,
    String? quotaNote,
    String? note,

    /// Bekleme listesindeki sıra (canlı `beklemeSirasi`); listede değilse null.
    int? queuePosition,
    ApplicationTicket? ticket,

    /// Bilet listede gelmez, açılınca üretilir (canlı `POST kayitlarim/{id}/qr`, süreli).
    @Default(false) bool ticketOnDemand,
    @Default(true) bool canCancel,
    @JsonKey(unknownEnumValue: CancelKind.cancel) @Default(CancelKind.cancel) CancelKind cancelKind,
    @JsonKey(unknownEnumValue: ApplicationSource.unknown) @Default(ApplicationSource.service) ApplicationSource sourceType,
    @Default('') String sourceId,

    /// Kayıt çocuk adınaysa çocuğun kimliği (canlı `cocukId`; kalan hak sorgusu).
    String? childId,

    /// Kayıt çocuk adına (canlı `katilimciTipi: COCUGU`); Başvurularım'da kişi süzgeci (Ben / Çocuklarım).
    @Default(false) bool forChild,

    /// Programın kategorisi (canlı `kategoriAdi`, ör. "Yüzme Kursu"); Başvurularım'da hizmet türü süzgeci.
    String? category,
    @Default(3) int tile,
    @Default('wave') String icon,

    /// Veli eşliği: velinin eşlik kaydı ([Escort.parent], tek başına iptal edilemez) ya da çocuğun kaydı.
    @JsonKey(unknownEnumValue: Escort.none) @Default(Escort.none) Escort escort,

    /// Kaydın iade edilmemiş ödemesi var (canlı `iptalOnayGerekir`): doğrudan iptal yok, iptal talebi gönderilir.
    @Default(false) bool cancelNeedsApproval,

    /// Şimdi iptal talebi gönderilebilir (ödemeli, onaylı, bekleyen talep yok; iptal süresi geçmiş olabilir).
    @Default(false) bool canRequestCancel,

    /// Vatandaş iptalinin engeli: `IPTAL_KAPALI | SURE_GECTI | DURUM | VELI_KAYDI` (iptal edilebiliyorsa null).
    String? cancelBlocker,

    /// Kaydın en son iptal talebi; hiç talep yoksa null.
    CancelRequest? cancelRequest,

    /// İstenen belgeler (proje kararı 0013); belge istemeyen programda null.
    @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue) DocumentReview? documentReview,

    /// Geri çevrilen belgenin yeniden yükleneceği son an (UTC); geçerse kayıt iptal edilir.
    DateTime? documentDeadline,

    /// Ödemesi tamamlanmayan başvuruda "Yeniden dene": program hâlâ kayıt alıyorsa sayfası, yoksa null.
    AppLink? retryLink,

    /// Tesis: Yol tarifi ve takvimdeki yer. Konum yoksa adresle aranır.
    @Default('') String placeName,
    String? placeAddress,
    double? placeLat,
    double? placeLng,
    LessonSchedule? schedule,

    /// Sunucunun önerdiği yeni dönem programı ("Yeni döneme kaydol", canlı `sonrakiProgramYolu`); yoksa null.
    AppLink? nextTermLink,
  }) = _Application;

  factory Application.fromJson(Map<String, dynamic> json) => _$ApplicationFromJson(json);

  bool get isActive => switch (status) {
        ApplicationStatus.approved ||
        ApplicationStatus.accepted ||
        ApplicationStatus.pendingPayment ||
        ApplicationStatus.waitlist ||
        ApplicationStatus.documentReview =>
          true,
        _ => false,
      };

  /// Bekleyen iptal talebi var: kart "inceleniyor" notu ve "Talebi geri çek" düğmesi gösterir.
  bool get cancelRequestPending => cancelRequest?.pending ?? false;
}

/// `POST /applications/{id}/cancel` yanıtı.
@freezed
abstract class CancelResult with _$CancelResult {
  const factory CancelResult({
    @JsonKey(unknownEnumValue: ApplicationStatus.unknown) @Default(ApplicationStatus.cancelled) ApplicationStatus status,
    num? couponAmount,
  }) = _CancelResult;

  factory CancelResult.fromJson(Map<String, dynamic> json) => _$CancelResultFromJson(json);
}
