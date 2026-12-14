import 'package:freezed_annotation/freezed_annotation.dart';

part 'registration_status.freezed.dart';
part 'registration_status.g.dart';

/// Programın kayıt durumu kodu (`kayitDurumu.kod`, kural sunucuda `Program.KayitKodu`). Bilinmeyen kod kapalı sayılır.
enum RegistrationCode { open, notYetOpen, salesEnded, programStarted, closed, invited, unknown }

/// `doluluk`: kayıt durumundan bağımsız. SEANS modelinde program hep [available] döner (yer seans başınadır).
enum Occupancy { available, waitlist, full, unknown }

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
  }) = _RegistrationStatus;

  factory RegistrationStatus.fromJson(Map<String, dynamic> json) => _$RegistrationStatusFromJson(json);

  /// Kayıt düğmesi açık mı? Kapalı kod ya da bekleme listesi de dolu ([Occupancy.full]) → hayır.
  bool get canApply => code == RegistrationCode.open && occupancy != Occupancy.full;

  /// Kontenjan dolu, kayıt bekleme listesine düşer.
  bool get waitlistOnly => code == RegistrationCode.open && occupancy == Occupancy.waitlist;
  bool get counting => code == RegistrationCode.notYetOpen && opensAt != null;
}
