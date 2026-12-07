import 'package:freezed_annotation/freezed_annotation.dart';

import 'escort.dart';

export 'escort.dart';

part 'application.freezed.dart';
part 'application.g.dart';

enum ApplicationStatus { approved, accepted, pendingPayment, waitlist, attended, cancelled, rejected, unknown }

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
    ApplicationTicket? ticket,

    /// Bilet listede gelmez, açılınca üretilir (canlı `POST kayitlarim/{id}/qr`, süreli).
    @Default(false) bool ticketOnDemand,
    @Default(true) bool canCancel,
    @JsonKey(unknownEnumValue: CancelKind.cancel) @Default(CancelKind.cancel) CancelKind cancelKind,
    @JsonKey(unknownEnumValue: ApplicationSource.unknown) @Default(ApplicationSource.service) ApplicationSource sourceType,
    @Default('') String sourceId,

    /// Kayıt çocuk adınaysa çocuğun kimliği (canlı `cocukId`; kalan hak sorgusu).
    String? childId,
    @Default(3) int tile,
    @Default('wave') String icon,

    /// Veli eşliği: velinin eşlik kaydı ([Escort.parent], tek başına iptal edilemez) ya da çocuğun kaydı.
    @JsonKey(unknownEnumValue: Escort.none) @Default(Escort.none) Escort escort,
  }) = _Application;

  factory Application.fromJson(Map<String, dynamic> json) => _$ApplicationFromJson(json);

  bool get isActive => switch (status) {
        ApplicationStatus.approved ||
        ApplicationStatus.accepted ||
        ApplicationStatus.pendingPayment ||
        ApplicationStatus.waitlist =>
          true,
        _ => false,
      };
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
