import 'package:freezed_annotation/freezed_annotation.dart';

part 'account_settings.freezed.dart';
part 'account_settings.g.dart';

/// `GET/PUT /users/me/preferences` — bildirim tercihleri ve dil.
/// Mock: kategori anahtarları. Canlı: [channels] dolu, kategori anahtarları kullanılmaz.
@freezed
abstract class NotificationPrefs with _$NotificationPrefs {
  const factory NotificationPrefs({
    @Default(true) bool opportunities,
    @Default(true) bool events,
    @Default(true) bool streakReminder,
    @Default(false) bool announcements,
    @Default(true) bool achievements,
    @Default('tr') String language,
    @JsonKey(includeFromJson: false, includeToJson: false) NotificationChannels? channels,
  }) = _NotificationPrefs;

  factory NotificationPrefs.fromJson(Map<String, dynamic> json) => _$NotificationPrefsFromJson(json);
}

/// Canlı `bildirim-tercihlerim` (`TercihGorunumu`). Sunucuda kanal anahtarları yalnız ticari iletiyi etkiler:
/// [commercial] kapalıyken kampanya hiç gönderilmez, açıkken seçili kanallardan gider. İşlem mesajları (başvuru,
/// ödeme) tercihten bağımsız her zaman gider. [reminderHours] (1–168) ekranda yok, olduğu gibi geri yazılır.
/// [programAnnouncements] (`duyuruAcik`): program duyuruları bildirim alanına düşsün mü; sunucu döndürmediyse null
/// (anahtar gizlenir, PUT'ta gönderilmez → sunucuda değişmez).
@freezed
abstract class NotificationChannels with _$NotificationChannels {
  const factory NotificationChannels({
    @Default(true) bool push,
    @Default(true) bool sms,
    @Default(true) bool email,
    @Default(false) bool whatsapp,
    @Default(false) bool commercial,
    @Default(24) int reminderHours,
    bool? programAnnouncements,
  }) = _NotificationChannels;
}

enum ContactKind { phone, email }

/// `PUT /users/me/contact` yanıtı: yeni adrese OTP gönderildi.
@freezed
abstract class ContactChallenge with _$ContactChallenge {
  const factory ContactChallenge({
    required String challengeId,
    @Default('') String maskedTarget,
    @Default(120) int expiresIn,
    @Default(6) int codeLength,
  }) = _ContactChallenge;

  factory ContactChallenge.fromJson(Map<String, dynamic> json) => _$ContactChallengeFromJson(json);
}
