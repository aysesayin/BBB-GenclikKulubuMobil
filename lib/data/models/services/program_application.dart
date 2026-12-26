import 'package:freezed_annotation/freezed_annotation.dart';

import 'registration_status.dart';
import 'session.dart';

part 'program_application.freezed.dart';
part 'program_application.g.dart';

enum ApplicationFieldType { text, choice, yesNo }

/// Programın vatandaşa açık grubu (`ProgramGrubuOzetiDto`). [days] 1 = Pazartesi … 7 = Pazar,
/// [start] / [end] "SS:dd". [left] kalan kontenjan.
@freezed
abstract class ApplicationGroup with _$ApplicationGroup {
  const ApplicationGroup._();

  const factory ApplicationGroup({
    required String id,
    required String name,
    @Default(<int>[]) List<int> days,
    @Default('') String start,
    @Default('') String end,
    String? note,
    @Default(0) int left,
    @Default(false) bool waitlistOpen,

    /// Grubun yaş aralığı (`yasMin` / `yasMaks`); sınırsızsa null.
    int? minAge,
    int? maxAge,

    /// Bu grubun ders günleri: programın `dersTarihleri`nden grubun günlerine düşenler (grup tek tarihliyse o gün).
    /// Program ders tarihi vermiyorsa boş.
    @Default(<DateTime>[]) List<DateTime> lessonDates,

    /// Seansa kimler katılabilir: [Gender.female] yalnız kadınlar, [Gender.male] yalnız erkekler, [Gender.mixed]
    /// herkes. Seansın kendi kuralı (`cinsiyet`), yoksa programınki (`uygunluk.cinsiyetSiniri`).
    @JsonKey(unknownEnumValue: Gender.mixed) @Default(Gender.mixed) Gender gender,
  }) = _ApplicationGroup;

  factory ApplicationGroup.fromJson(Map<String, dynamic> json) => _$ApplicationGroupFromJson(json);

  bool get isFull => left <= 0;

  /// Yalnız tek cinsiyete açık seans.
  bool get genderOnly => gender == Gender.female || gender == Gender.male;

  /// Seçilen seansın gün ve saati bu gruba uyuyor mu?
  bool matches(DateTime slotStart) {
    final hhmm = '${slotStart.hour.toString().padLeft(2, '0')}:${slotStart.minute.toString().padLeft(2, '0')}';
    return (days.isEmpty || days.contains(slotStart.weekday)) && start.startsWith(hhmm);
  }
}

/// Başvuru formundaki bir alan ya da soru. [key] sabit alanda alan adı (`VELI_TELEFONU`), soruda `soru:{soruId}`.
@freezed
abstract class ApplicationField with _$ApplicationField {
  const factory ApplicationField({
    required String key,
    required String label,
    @Default(false) bool required,
    @Default(500) int maxLength,
    @Default(ApplicationFieldType.text) ApplicationFieldType type,
    @Default(<String>[]) List<String> options,
  }) = _ApplicationField;

  factory ApplicationField.fromJson(Map<String, dynamic> json) => _$ApplicationFieldFromJson(json);
}

/// Program onay maddesi. Kabul `id → hash` olarak gönderilir; metin değiştiyse sunucu 422 döner.
@freezed
abstract class ApplicationConsent with _$ApplicationConsent {
  const factory ApplicationConsent({
    required String id,
    required String title,
    @Default('') String body,
    @Default(false) bool required,
    @Default('') String hash,
  }) = _ApplicationConsent;

  factory ApplicationConsent.fromJson(Map<String, dynamic> json) => _$ApplicationConsentFromJson(json);
}

/// Yer tutmadan önce doldurulacak her şey (`GET programlar/{id}` + profil + çocuklar).
/// [left] null → kontenjan sınırı yok.
@freezed
abstract class ProgramApplication with _$ProgramApplication {
  const ProgramApplication._();

  const factory ProgramApplication({
    required String programId,
    @Default('') String title,
    @Default('') String facilityName,
    int? left,
    @Default(false) bool waitlistOpen,
    @Default(false) bool requiresSwimConfirmation,

    /// SEANS modeli (`kayitModeli`; ör. havuz günlük giriş): seçilen tek seans satılır; canlıda yer tutma ve ön
    /// denetim `seansId` ister, diğer modellerde `seansId` gönderilmez (sunucu 400 döner).
    @Default(false) bool sessionSale,
    @Default(<ApplicationGroup>[]) List<ApplicationGroup> groups,
    @Default(<ApplicationField>[]) List<ApplicationField> fields,
    @Default(<ApplicationConsent>[]) List<ApplicationConsent> consents,
    @Default(<Participant>[]) List<Participant> participants,

    /// Programın yaş aralığı (`uygunluk.minYas` / `maksYas`); sınırsızsa null.
    int? minAge,
    int? maxAge,

    /// Spor dalı (`sporDaliSlug`) ve kategori adı: çocuk ekleme penceresinin "Basketbol için" etiketi.
    @Default('') String sport,
    @Default('') String categoryLabel,

    /// Kayıt düğmesinin eylemi (`kayitEylemi`, ortak karar 0071): gönder düğmesinin metni buna göre seçilir.
    @JsonKey(unknownEnumValue: RegistrationAction.register) @Default(RegistrationAction.register) RegistrationAction action,

    /// Ücretli program (`ucretliMi`): gönder düğmesi "Kaydol ve öde".
    @Default(false) bool paid,

    /// İndirimsiz dönem ücreti (₺, `ucret`; ücretsizse 0): kayıt özetindeki indirim önizlemesine gider.
    @Default(0) num fee,

    /// Hizmet özeti (site `HizmetOzetKutusu`): dönem adı (`donemAdi`), tarih aralığı, programın kendi günleri ve
    /// saatleri. Grup ya da seans seçiliyse takvim onunkidir; bilinmeyen alanın satırı çizilmez.
    @Default('') String termName,
    DateTime? startsOn,
    DateTime? endsOn,
    @Default(<int>[]) List<int> days,
    @Default('') String start,
    @Default('') String end,
  }) = _ProgramApplication;

  factory ProgramApplication.fromJson(Map<String, dynamic> json) => _$ProgramApplicationFromJson(json);

  ApplicationGroup? group(String? id) => groups.where((g) => g.id == id).firstOrNull;
}

/// Yer tutma isteği. [answers] boş değerler atılmış yanıtlar, [consents] yalnız işaretlenen maddeler (id → hash).
@freezed
abstract class ApplicationSubmission with _$ApplicationSubmission {
  const factory ApplicationSubmission({
    required String programId,
    required String participantId,

    /// Seans ekranında seçilen seans. Canlıda yalnız [sessionSale] ise `seansId` olarak gönderilir.
    String? sessionId,

    /// Program SEANS modelinde ([ProgramApplication.sessionSale]).
    @Default(false) bool sessionSale,
    String? groupId,
    @Default(<String, String>{}) Map<String, String> answers,
    @Default(<String, String>{}) Map<String, String> consents,
    @Default(false) bool health,
    @Default(false) bool parentConsent,
    @Default(false) bool swimConfirmed,

    /// Katılım şartlarında işaretlenen beyan kodları (şartların tanıdığı kodlardan).
    @Default(<String>{}) Set<String> declarations,

    /// Kontenjan doluysa bekleme listesine yazılmaya açık onay.
    @Default(false) bool waitlistConsent,

    /// İstenen belgeler (proje kararı 0013): program belge şartı kimliği → yüklenen belge kimliği (`istenenBelgeler`).
    @Default(<String, String>{}) Map<String, String> documents,
  }) = _ApplicationSubmission;
}

/// `rezervasyon/on-denetim` maddesi ya da uygunluk nedeni (sunucunun Türkçe metni). [action] `belge-yukle:{tür}`.
@freezed
abstract class PrecheckItem with _$PrecheckItem {
  const factory PrecheckItem({required String code, @Default('') String message, String? action}) = _PrecheckItem;
}

/// [block] gönderimi kapatır; [warnings] bilgi amaçlıdır. [reasons] uygunluk engelinin (`sepet.uygunsuz`) tek tek
/// nedenleri: eksik belge, yaş, yeterlilik…
@freezed
abstract class Precheck with _$Precheck {
  const factory Precheck({
    PrecheckItem? block,
    @Default(<PrecheckItem>[]) List<PrecheckItem> warnings,
    @Default(<PrecheckItem>[]) List<PrecheckItem> reasons,
  }) = _Precheck;
}
