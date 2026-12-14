import 'package:freezed_annotation/freezed_annotation.dart';

part 'firm.freezed.dart';

/// Kişinin yetkilisi olduğu iş ortağı (canlı `firma/yetkililigim`). [logoText] logo yokken gösterilen kısaltma.
@freezed
abstract class FirmSummary with _$FirmSummary {
  const factory FirmSummary({required String id, required String name, @Default('') String logoText, String? logoUrl}) =
      _FirmSummary;
}

/// Firma panelinde QR'ı gösterilebilen fırsat (yayında, süre içinde, kasada okutma).
@freezed
abstract class FirmOffer with _$FirmOffer {
  const factory FirmOffer({
    required String id,
    required String title,
    @Default('') String discountLabel,

    /// Okutunca kazanılan BU'AN; null = ödülsüz.
    int? buanReward,
    int? stockLeft,
    DateTime? endsAt,
  }) = _FirmOffer;
}

/// `firma/{id}`: firma başlığı, fırsatlar ve eski kod alanı.
@freezed
abstract class FirmPanel with _$FirmPanel {
  const factory FirmPanel({
    required FirmSummary firm,
    @Default(<FirmOffer>[]) List<FirmOffer> offers,

    /// Süresi dolmamış eski kasada kodu var: "Eski kodu doğrula" alanı görünür.
    @Default(false) bool legacyCodes,
  }) = _FirmPanel;
}

/// Firma panelinin dönen QR'ı. [expiresAt] ve [serverNow] sunucu saatiyle: kalan süre ikisinin farkından hesaplanır
/// (cihaz saati kaymış olabilir).
@freezed
abstract class FirmQr with _$FirmQr {
  const factory FirmQr({
    required String content,

    /// Kamerası çalışmayan kişinin elle gireceği 6 haneli kod.
    required String shortCode,
    required DateTime expiresAt,
    @Default(30) int refreshSeconds,
    required DateTime serverNow,
  }) = _FirmQr;
}

/// Günün kullanım satırı; kişi yalnız maskeli ad.
@freezed
abstract class FirmUsage with _$FirmUsage {
  const factory FirmUsage({
    required String requestId,
    required String offerId,
    required String offerTitle,
    required DateTime usedAt,
    String? personName,
    int? buanReward,

    /// Eski kasada koduyla (`GKF-…`) yapılan kullanım.
    @Default(false) bool legacyCode,
  }) = _FirmUsage;
}

/// Eski kasada kodunu doğrulama / kullanma sonucu (`FirsatKodDogrulamaSonucu`).
@freezed
abstract class FirmCodeCheck with _$FirmCodeCheck {
  const FirmCodeCheck._();

  const factory FirmCodeCheck({
    @Default(false) bool valid,

    /// Talebin durumu (`AKTIF`, `KULLANILDI`, `SURESI_DOLDU`…).
    @Default('') String status,
    @Default('') String message,
    required String requestId,
    @Default('') String offerTitle,
    @Default('') String partnerName,
    @Default('') String discountLabel,
    DateTime? usedAt,
    String? personName,
  }) = _FirmCodeCheck;

  static const activeStatus = 'AKTIF';

  /// "Kullanıldı olarak işaretle" yalnız geçerli ve kullanılmamış kodda.
  bool get usable => valid && status.toUpperCase() == activeStatus;
}

/// Davet bağlantısının bilgisi (`firma/davet/bilgi`). [personName] davet edilen yetkilinin adı.
@freezed
abstract class FirmInvite with _$FirmInvite {
  const factory FirmInvite({required String firmName, @Default('') String personName, DateTime? expiresAt}) = _FirmInvite;
}
