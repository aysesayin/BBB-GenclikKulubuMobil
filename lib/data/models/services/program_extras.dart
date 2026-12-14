import 'package:freezed_annotation/freezed_annotation.dart';

import 'application.dart' show $CancelRequestCopyWith, CancelRequest;
import 'registration_status.dart';

part 'program_extras.freezed.dart';

/// `GET programlar/{id}/gruplar/uygunluk` satırı: grup katılımcıya uygun mu, değilse neden (sunucunun metni).
@freezed
abstract class GroupAvailability with _$GroupAvailability {
  const factory GroupAvailability({required String groupId, @Default(true) bool available, String? reasonCode, String? message}) =
      _GroupAvailability;
}

/// Aynı kursun başka dönemi (`GET programlar/{id}/seri`, "Diğer dönemler").
@freezed
abstract class ProgramPeriod with _$ProgramPeriod {
  const factory ProgramPeriod({
    required String id,
    required String title,
    @Default('') String termLabel,
    @Default('') String placeName,
    DateTime? startsOn,
    DateTime? endsOn,

    /// Etkinlik kategorisindeki program etkinlik detayında, diğerleri seans ekranında açılır.
    @Default(false) bool isEvent,
    @Default(RegistrationStatus()) RegistrationStatus registration,
  }) = _ProgramPeriod;
}

/// Gönderilen başvuru yanıtı (`GET kayitlarim/{id}/basvuru`): etiket gönderildiği anki metindir.
@freezed
abstract class SubmittedAnswer with _$SubmittedAnswer {
  const factory SubmittedAnswer({required String key, @Default('') String label, @Default('') String value}) = _SubmittedAnswer;
}

@freezed
abstract class SubmittedApplication with _$SubmittedApplication {
  const SubmittedApplication._();

  const factory SubmittedApplication({
    @Default(<SubmittedAnswer>[]) List<SubmittedAnswer> answers,
    String? healthNote,
  }) = _SubmittedApplication;

  Map<String, String> get values => {for (final a in answers) a.key: a.value};
  bool get isEmpty => answers.isEmpty && (healthNote ?? '').trim().isEmpty;
}

/// İptal son onayı (`GET kayitlarim/{id}/iptal-onizleme`). [blocker] IPTAL_KAPALI | SURE_GECTI | DURUM | VELI_KAYDI.
@freezed
abstract class CancelPreview with _$CancelPreview {
  const factory CancelPreview({
    required String registrationId,
    @Default('') String programTitle,
    @Default(true) bool cancellable,
    DateTime? cancelDeadline,
    String? blocker,
    String? blockerMessage,
    @Default(0) num paid,
    @Default(0) num refunded,
    @Default(0) num couponRestored,
    @Default(0) num balanceRestored,

    /// İade edilmemiş ödeme var (canlı `onayGerekir`, proje kararı 0014): doğrudan iptal yok, iptal talebi gönderilir;
    /// yönetici onaylarken iade tutarını kurum belirler.
    @Default(false) bool needsApproval,

    /// Vatandaşın iptal penceresi kapalı (süre geçti ya da programda vatandaş iptali yok); talep yine gönderilebilir.
    @Default(false) bool deadlinePassed,

    /// Şimdi iptal talebi gönderilebilir (onaylı, ödemeli, bekleyen talep yok, veli kaydı engeli yok).
    @Default(false) bool canRequest,

    /// Para iadesinin yolu (kurum ayarı): `PARA | KUPON | BAKIYE`.
    String? refundMethod,

    /// Kaydın bekleyen iptal talebi.
    CancelRequest? pendingRequest,

    /// Veli eşliği zinciriyle aynı iptalde kapanacak kayıt sayısı.
    @Default(0) int closesTogether,
    @Default(false) bool offersToWaitlist,

    /// İade kurumun bakiyesine yapılacaksa kurumun adı.
    String? balanceInstitution,
  }) = _CancelPreview;
}
