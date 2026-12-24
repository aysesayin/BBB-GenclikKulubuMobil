import 'package:freezed_annotation/freezed_annotation.dart';

part 'registration_status.freezed.dart';
part 'registration_status.g.dart';

/// Programın kayıt durumu kodu (`kayitDurumu.kod`, kural sunucuda `Program.KayitKodu`). Bilinmeyen kod kapalı sayılır.
enum RegistrationCode { open, notYetOpen, salesEnded, programStarted, closed, invited, unknown }

/// `doluluk`: kayıt durumundan bağımsız. SEANS modelinde program hep [available] döner (yer seans başınadır).
enum Occupancy { available, waitlist, full, unknown }

/// Kayıt düğmesinin eylemi (`kayitEylemi`, ortak karar 0071; site `utils/kayitEylemi.ts`). Sunucu söyler, uygulama
/// tahmin etmez: [register] `KAYDOL` (yer o an kesinleşir, "Kaydol"), [apply] `BASVUR` (zorunlu belge personel
/// incelemesine girer, "Başvur"), [none] `YOK` (vatandaş kendisi kaydolamaz, DAVETLI; düğme yok). Bilinmeyen ya da
/// eksik değer [register] okunur (eski sunucu alanı taşımaz).
enum RegistrationAction { register, apply, none }

/// Programın kayıt durumu ve açılış takvimi (Paket A). Geri sayım cihaz saatine değil sunucunun kalan süresine
/// dayanır: [opensAt] = yanıt alındığı an + `acilisaKalanSaniye`.
@freezed
abstract class RegistrationStatus with _$RegistrationStatus {
  const RegistrationStatus._();

  const factory RegistrationStatus({
    @JsonKey(unknownEnumValue: RegistrationCode.unknown) @Default(RegistrationCode.unknown) RegistrationCode code,

    /// Kaydın açılacağı an (yerel saat; satış başlangıcı ile yayın zamanının geç olanı). Yalnız metinde gösterilir.
    DateTime? salesStart,
    DateTime? salesEnd,

    /// Geri sayımın bitiş anı; yalnız [RegistrationCode.notYetOpen] ve açılış tarihi varken dolu.
    DateTime? opensAt,
    @JsonKey(unknownEnumValue: Occupancy.unknown) @Default(Occupancy.unknown) Occupancy occupancy,

    /// Kayıt düğmesinin eylemi (`kayitEylemi`); yalnız program ayrıntısında gelir, listede hep [RegistrationAction.register].
    @JsonKey(unknownEnumValue: RegistrationAction.register) @Default(RegistrationAction.register) RegistrationAction action,

    /// Belediye ve bağlı kuruluş personeline ayrılmış program (`personeleOzel`, ortak karar 0078): kartta ve ayrıntıda
    /// "Personele özel" etiketi. Kişinin hedef kitlede olup olmadığına sunucu karar verir (şartlarda `HEDEF_KITLE`).
    @Default(false) bool staffOnly,
  }) = _RegistrationStatus;

  factory RegistrationStatus.fromJson(Map<String, dynamic> json) => _$RegistrationStatusFromJson(json);

  /// Kayıt düğmesi açık mı? Kapalı kod ya da bekleme listesi de dolu ([Occupancy.full]) → hayır.
  bool get canApply => code == RegistrationCode.open && occupancy != Occupancy.full;

  /// Kontenjan dolu, kayıt bekleme listesine düşer.
  bool get waitlistOnly => code == RegistrationCode.open && occupancy == Occupancy.waitlist;
  bool get counting => code == RegistrationCode.notYetOpen && opensAt != null;
}
