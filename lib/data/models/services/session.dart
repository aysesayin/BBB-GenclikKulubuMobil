import 'package:freezed_annotation/freezed_annotation.dart';

import 'facility.dart';
import 'registration_status.dart';

part 'session.freezed.dart';
part 'session.g.dart';

enum DayStatus { open, holiday, maintenance, closed, unknown }

enum SlotStatus { open, full, cancelled, maintenance, holiday, unknown }

enum Gender { male, female, mixed, unknown }

enum Relation { self, child, unknown }

/// Kimin için: kullanıcının kendisi veya kayıtlı çocuğu.
@freezed
abstract class Participant with _$Participant {
  const Participant._();

  const factory Participant({
    required String id,
    required String name,

    /// Tamamlanmış yaş; 0 = bir yaşından küçük bebek, null = bilinmiyor.
    required int? age,
    @JsonKey(unknownEnumValue: Gender.unknown) @Default(Gender.unknown) Gender gender,
    @JsonKey(unknownEnumValue: Relation.unknown) @Default(Relation.self) Relation relation,

    /// Çocuğun soyadı (canlı `soyad`); kişinin kendisinde [name] zaten ad soyaddır, bu alan boştur.
    @Default('') String surname,

    /// Çocuğun profil görseli (mutlak https); null → baş harf. Kişinin kendi görseli oturumdan gelir.
    String? avatarUrl,
  }) = _Participant;

  factory Participant.fromJson(Map<String, dynamic> json) => _$ParticipantFromJson(json);

  /// Ad soyad (onay ve ödeme özeti); soyad bilinmiyorsa yalnız ad.
  String get fullName => surname.isEmpty ? name : '$name $surname';
}

@freezed
abstract class SessionDay with _$SessionDay {
  const factory SessionDay({
    required DateTime date,
    @JsonKey(unknownEnumValue: DayStatus.unknown) @Default(DayStatus.open) DayStatus status,
  }) = _SessionDay;

  factory SessionDay.fromJson(Map<String, dynamic> json) => _$SessionDayFromJson(json);
}

/// Tek seans / grup. Kontenjan canlıdır: [booked] / [capacity].
@freezed
abstract class SessionSlot with _$SessionSlot {
  const SessionSlot._();

  const factory SessionSlot({
    required String id,
    required DateTime start,
    required DateTime end,

    /// "Bay Günlük", "Sal–Per Grubu" — API içeriği.
    required String label,
    @JsonKey(unknownEnumValue: Gender.unknown) @Default(Gender.mixed) Gender gender,
    @Default(0) num price,

    /// Geç katılım indirimi öncesi liste fiyatı (varsa).
    num? listPrice,
    int? lateJoinRate,
    @Default(0) int capacity,
    @Default(0) int booked,
    @JsonKey(unknownEnumValue: SlotStatus.unknown) @Default(SlotStatus.open) SlotStatus status,

    /// Seans satılamıyor ve neden programdan (takvim `programKayitKodu`): kayıt henüz açılmadı, kapandı…
    /// null → program kaynaklı engel yok.
    @JsonKey(unknownEnumValue: RegistrationCode.unknown) RegistrationCode? closedBy,

    /// Yeri var ama sunucu bu seansı satmıyor (takvim `satilabilirMi: false`): satışı seanstan bir süre önce kapandı ya
    /// da günü satış ufkunun dışında.
    @Default(false) bool saleClosed,

    /// Dolu seansta yedek (bekleme) kontenjanı açık (takvim `yedekAcik`): seans listesinde öncelik için.
    @Default(false) bool waitlistOpen,
  }) = _SessionSlot;

  factory SessionSlot.fromJson(Map<String, dynamic> json) => _$SessionSlotFromJson(json);

  bool get isFull => status == SlotStatus.full || (capacity > 0 && booked >= capacity);

  /// Program kayda kapalı ya da seansın kendi satışı kapalı.
  bool get notOnSale => closedBy != null || saleClosed;
}

@freezed
abstract class ItemRules with _$ItemRules {
  const factory ItemRules({
    @Default(false) bool requiresSwimConfirmation,
    @Default(AgeRules()) AgeRules ageRules,

    /// Kalemin kendi yaş aralığı (ör. kurs 6–15). null → sınır yok.
    int? minAge,
    int? maxAge,
  }) = _ItemRules;

  factory ItemRules.fromJson(Map<String, dynamic> json) => _$ItemRulesFromJson(json);
}

/// `GET /services/items/{id}/sessions?from=&to=` — haftalık ızgara.
@freezed
abstract class SessionWeek with _$SessionWeek {
  const factory SessionWeek({
    required String itemId,
    required String title,
    @Default('') String facilityName,

    /// Sepette kontenjan ayırma süresi (dk).
    @Default(5) int holdMinutes,
    @Default(ItemRules()) ItemRules rules,

    /// Giriş yapan kullanıcının yaşı / cinsiyeti (uygunluk denetimi için).
    /// TODO(varsayım): Gerçek kaynak `/users/me`; DioClient özel `meta` alanı aktarmadığından
    /// mock'ta `data` içinde taşınır. null → yalnız katılımcı bilgisi kullanılır.
    int? viewerAge,
    @JsonKey(unknownEnumValue: Gender.unknown) @Default(Gender.unknown) Gender viewerGender,
    @Default(<Participant>[]) List<Participant> participants,
    @Default(<SessionDay>[]) List<SessionDay> days,
    @Default(<SessionSlot>[]) List<SessionSlot> slots,

    /// Programın kayıt durumu (geri sayım, kapalı nedeni); null → bilinmiyor.
    RegistrationStatus? registration,

    /// Eksen bazlı fiyat tanımı varsa (`fiyat/hesapla`) programın güncel fiyatı; null → seans ücretleri geçerli.
    num? listPrice,

    /// Program serisi (aynı kursun diğer dönemleri); null → seri yok.
    String? seriesId,
  }) = _SessionWeek;

  factory SessionWeek.fromJson(Map<String, dynamic> json) => _$SessionWeekFromJson(json);
}

/// Haftanın yalnız takvimi (günler + seanslar). Canlı kontenjan yoklaması bunu ister; program ayrıntısı, katılımcılar
/// ve fiyat her 30 sn'de yeniden okunmaz.
typedef SessionCalendar = ({List<SessionDay> days, List<SessionSlot> slots});

/// `POST /services/items/{id}/waitlist` yanıtı: bekleme listesindeki sıra.
@freezed
abstract class WaitlistResult with _$WaitlistResult {
  const factory WaitlistResult({@Default(0) int position}) = _WaitlistResult;

  factory WaitlistResult.fromJson(Map<String, dynamic> json) => _$WaitlistResultFromJson(json);
}
