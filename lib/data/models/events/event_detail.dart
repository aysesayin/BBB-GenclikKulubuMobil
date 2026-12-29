import 'package:freezed_annotation/freezed_annotation.dart';

import '../services/program_application.dart';
import '../services/registration_status.dart';
import '../services/session.dart' show Gender;

part 'event_detail.freezed.dart';
part 'event_detail.g.dart';

/// Kategori kotası ("6 ayda 1 katılım"). Metin ve hak durumu sunucudan gelir.
@freezed
abstract class EventQuota with _$EventQuota {
  const factory EventQuota({
    required String title,
    @Default('') String message,
    @Default(true) bool eligible,
  }) = _EventQuota;

  factory EventQuota.fromJson(Map<String, dynamic> json) => _$EventQuotaFromJson(json);
}

/// Katılımcı avatarı (yalnız baş harfler — KVKK).
@freezed
abstract class EventAttendee with _$EventAttendee {
  const factory EventAttendee({required String initials, @Default('tile2') String tone}) = _EventAttendee;

  factory EventAttendee.fromJson(Map<String, dynamic> json) => _$EventAttendeeFromJson(json);
}

/// `GET /events/{id}` (G2).
@freezed
abstract class EventDetail with _$EventDetail {
  const EventDetail._();

  const factory EventDetail({
    required String id,
    required String title,
    required String categoryId,
    required String categoryLabel,
    required DateTime startsAt,
    DateTime? endsAt,
    DateTime? applyDeadline,

    /// Sitedeki adres (`SliderPaths.program`); üstteki slider bununla sorulur. Mock'ta yok.
    String? sitePath,

    @Default('') String placeName,
    String? placeNote,
    String? placeId,
    double? lat,
    double? lng,

    /// 0 → ücretsiz.
    @Default(0) num price,
    String? priceNote,
    int? ageMin,
    int? ageMax,
    String? ageNote,
    @Default(0) int capacity,
    @Default(0) int attendeeCount,
    @Default(<EventAttendee>[]) List<EventAttendee> attendees,

    /// Check-in'de kazanılacak BUAN (null → rozet yok).
    int? checkInBuan,
    EventQuota? quota,
    @Default('') String program,

    /// Kapak: görsel adresi yoksa [cover] çizimi (mountain, generic) kullanılır.
    String? coverUrl,
    @Default('generic') String cover,
    @Default('calendar') String icon,
    @Default('tile4') String tone,
    @Default(false) bool waitlistOpen,

    /// none | applied | waitlisted
    @Default('none') String applicationStatus,

    /// Kayıt durumu ve açılış takvimi (canlı `kayitDurumu` + `doluluk`); null → eski davranış.
    RegistrationStatus? registration,

    /// Program serisi: aynı kursun diğer dönemleri `programlar/{id}/seri`'den (null → seri yok).
    String? seriesId,

    /// Seans seçilerek satılır (canlı `kayitModeli: SEANS`, ör. kort kiralama): başvuru seans ekranında yapılır,
    /// çünkü tarih ve saat orada seçilir.
    @Default(false) bool sessionSale,

    /// Seansla satılan programda bugünden kaç gün sonrasının seansı satışta (canlı `satisUfkuGun`); null → site
    /// varsayılanı (tenis kortunda 14, diğerlerinde 7).
    int? saleHorizonDays,

    /// Üst dönem (canlı `ustDonemAdi`, ör. "2026-2027 Kış Spor Okulları"); başlığın altında.
    @Default('') String termGroup,

    /// Spor dalı (canlı `sporDaliSlug`): kapakta dalın ikonu.
    @Default('') String sport,

    /// Ders günleri (1 = Pazartesi … 7 = Pazar) ve ders sayısı (canlı `dersGunleri`, `dersSayisi`).
    @Default(<int>[]) List<int> days,
    @Default(0) int lessonCount,

    /// Dönemlik programın grupları (canlı `gruplar`, ör. spor okulunda yaş + gün + saat); başvuruda biri seçilir.
    @Default(<ApplicationGroup>[]) List<ApplicationGroup> groups,

    /// Seansla satılan programın haftalık seans düzeni (canlı ayrıntıda `seansDuzeni`; liste ucunda yok). Programın
    /// kendi `dersGunleri` / saatleri gerçek seansları anlatmaz; haftalık program bu satırlardan çizilir.
    @Default(<SessionPattern>[]) List<SessionPattern> sessionPattern,
  }) = _EventDetail;

  factory EventDetail.fromJson(Map<String, dynamic> json) => _$EventDetailFromJson(json);

  bool get isFull => capacity > 0 && attendeeCount >= capacity;
  bool get hasApplied => applicationStatus == 'applied';
  bool get isWaitlisted => applicationStatus == 'waitlisted';
  double get fillRatio => capacity <= 0 ? 0 : (attendeeCount / capacity).clamp(0, 1).toDouble();

  /// Son başvuru geçti mi? Yalnız tarih verilmişse (00:00) gün sonuna kadar açık sayılır.
  bool isClosed(DateTime now) {
    final d = applyDeadline;
    if (d == null) return false;
    final end = d.hour == 0 && d.minute == 0 ? d.add(const Duration(days: 1)) : d;
    return now.isAfter(end);
  }
}

/// Haftalık seans düzeninin bir satırı (canlı `SeansDuzeniOzetiDto`): günler, saat aralığı ve kime ayrıldığı. Kontenjan
/// günlük seanstadır, burada yoktur.
@freezed
abstract class SessionPattern with _$SessionPattern {
  const factory SessionPattern({
    /// 1 = Pazartesi … 7 = Pazar.
    @Default(<int>[]) List<int> days,

    /// "08:00", "09:00".
    @Default('') String start,
    @Default('') String end,
    @Default(Gender.mixed) Gender gender,
  }) = _SessionPattern;

  factory SessionPattern.fromJson(Map<String, dynamic> json) => _$SessionPatternFromJson(json);
}

/// `POST /events/{id}/apply` yanıtı.
@freezed
abstract class EventApplyResult with _$EventApplyResult {
  const factory EventApplyResult({
    /// applied | waitlisted | paymentPending (kayıt var, ödeme yapılmadı) | paymentProcessing (ödeme sayfası açıldı,
    /// sonuç henüz kesinleşmedi) | paymentFailed (banka reddetti: kayıt iptal, yer bırakıldı)
    @Default('applied') String status,
    int? attendeeCount,
    String? message,

    /// Ödeme bekleyen kaydın kimliği (`odeme/baslat` girdisi).
    String? registrationId,

    /// Aynı başvuruda ödeme bekleyen öteki kayıtlar (veli eşliğinde velinin kendi kaydı); [registrationId]'den sonra
    /// sırayla ödenir.
    @Default(<String>[]) List<String> moreRegistrationIds,

    /// Ödeme bekleyen kaydın son ödeme anı (`rezervasyonBitis`): bu ana kadar ödenmezse kayıt iptal olur, yer bırakılır.
    DateTime? payBy,

    /// Kayıt istenen belgelerin personel incelemesinde (canlı `belgeIncelemede`): ödemesi şimdi alınmaz.
    @Default(false) bool documentReview,

    /// İncelemedeki kayıt ücretli: belgeler uygun bulununca ödeme adımı Başvurularım'da açılır.
    @Default(false) bool paymentAfterReview,
  }) = _EventApplyResult;

  factory EventApplyResult.fromJson(Map<String, dynamic> json) => _$EventApplyResultFromJson(json);
}
