import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../core/theme/card_palette.dart';
import '../profile/user_profile.dart';

part 'digital_card.freezed.dart';
part 'digital_card.g.dart';

/// Üyelik durumu: aktif · askıda (giriş var, kayıt yok) · yasaklı.
enum MemberStatus { active, suspended, banned, unknown }

/// `GET /users/me/card` — dijital gençlik kartı.
@freezed
abstract class DigitalCard with _$DigitalCard {
  const DigitalCard._();

  const factory DigitalCard({
    required String firstName,
    @Default('') String lastName,

    /// "0016 4821"
    required String memberNo,

    /// Belediye ya da bağlı kuruluş personeli (canlıda `profil.nitelikler` içinde `personel` ya da `personel:{kurum}`;
    /// yakın niteliği sayılmaz): kart yüzünde "Personel" etiketi. Yalnız bilgidir, kurum kodu gösterilmez. Seviye
    /// rozeti karta `GET buan/seviye`'den gelir (kart modelinde değil).
    @Default(false) bool staff,

    /// KVKK: yalnız maskeli TCKN gelir ("1234*****90").
    String? maskedTckn,

    /// Bursa Hesabı kullanıcı kodu (canlıda `profil.kullaniciKodu`, ortak karar 0056): saklanan biçim (ayraçsız,
    /// 8 karakter). Kart yüzünde ve "Kart bilgileri"nde `ABCD-EFGH` biçiminde, kopyalanabilir. Boşsa gizlenir.
    @Default('') String userCode,
    DateTime? birthDate,

    /// Kulübe katılış (canlıda `profil.olusturmaTarihi`). Kartta yazmaz (ne yüzde ne "Kart bilgileri"nde).
    DateTime? memberSince,

    /// Üyelik durumu (canlıda `profil.durum`: AKTIF / ASKIDA / YASAKLI). Kartta yazmaz (ne yüzde ne "Kart bilgileri"nde).
    @JsonKey(unknownEnumValue: MemberStatus.unknown) @Default(MemberStatus.unknown) MemberStatus status,

    /// Hesaba bağlı iletişim, maskeli (`telefonMaskeli`, `epostaMaskeli`): yalnız "Kart bilgileri"nde.
    @Default('') String phoneMasked,
    @Default('') String emailMasked,

    /// Üyenin seçtiği kart rengi (canlıda `profil.kartRengi`); yoksa ya da bilinmiyorsa Bursa yeşili.
    @JsonKey(fromJson: CardColor.fromCode, toJson: CardColor.toCode) @Default(CardColor.bursa) CardColor cardColor,
  }) = _DigitalCard;

  factory DigitalCard.fromJson(Map<String, dynamic> json) => _$DigitalCardFromJson(json);

  String get fullName => lastName.isEmpty ? firstName : '$firstName $lastName';

  /// [userCode]'un ekran (ve kopyalama) biçimi; kod yoksa null.
  String? get displayUserCode => userCode.isEmpty ? null : UserProfile.formatUserCode(userCode);
}

/// `GET /users/me/card/token` — 30 sn'de bir dönen check-in jetonu + 4 haneli kod.
@freezed
abstract class CardToken with _$CardToken {
  const factory CardToken({required String token, required String pin, @Default(30) int ttlSeconds}) = _CardToken;

  factory CardToken.fromJson(Map<String, dynamic> json) => _$CardTokenFromJson(json);
}

/// `POST /buan/qr-checkin` yanıtı.
@freezed
abstract class QrCheckInResult with _$QrCheckInResult {
  const factory QrCheckInResult({
    String? placeId,
    required String placeName,

    /// Sunucunun hazırladığı başlık (Türkçe ek uyumu için) — yoksa l10n kalıbı.
    String? headline,
    @Default(0) int buan,
    String? badgeHint,
  }) = _QrCheckInResult;

  factory QrCheckInResult.fromJson(Map<String, dynamic> json) => _$QrCheckInResultFromJson(json);
}

/// Check-in sırasında gönderilen konum (izin varsa).
class GeoPoint {
  const GeoPoint(this.lat, this.lng, {this.accuracy});
  final double lat, lng;

  /// Doğruluk yarıçapı, metre (canlı merkeze geliş ister).
  final double? accuracy;

  /// Canlı merkeze geliş konumsuz gönderilmez: istemcinin kendi hata kodu. Sunucunun `tesis_girisi.konum_tanimsiz`i
  /// "tesisin konumu tanımlı değil" demektir; kişiye başka şey söylenir (izin, konum servisi, tekrar dene).
  static const requiredCode = 'konum.gerekli';

  Map<String, dynamic> toJson() => {'lat': lat, 'lng': lng};
}
