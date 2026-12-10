import 'package:freezed_annotation/freezed_annotation.dart';

import 'opportunity.dart';

part 'claim.freezed.dart';
part 'claim.g.dart';

/// `POST /opportunities/{id}/claim` → `{type, code, qr, pin, expiresAt}`.
///
/// - [ClaimType.code]: [code] kopyalanır (online alışveriş).
/// - [ClaimType.qr]: [qr] kasada okutulur, [pin] 6 haneli yedek kod (QR okutulamazsa söylenir).
/// - [ClaimType.pnr]: PNR ([pin]) QR'a dönüştürülmüştür ([qr] yoksa PNR'nin kendisi QR'lanır).
@freezed
abstract class ClaimResult with _$ClaimResult {
  const ClaimResult._();

  const factory ClaimResult({
    required String opportunityId,
    @JsonKey(unknownEnumValue: ClaimType.code) @Default(ClaimType.code) ClaimType type,
    String? code,
    String? qr,
    String? pin,

    /// Boş = süresiz (canlı `sonKullanmaAni` null): geri sayım gösterilmez.
    DateTime? expiresAt,

    /// Kasada kullanınca kazanılacak BU'AN (0 = ödül yok; canlıda henüz alan yok).
    @Default(0) int buanReward,

    /// Kod türünde kod kare kod olarak da gösterilir (canlı `kodQrGosterilir`, ör. bilet / PNR kodu).
    @Default(false) bool showQr,
    @Default('') String brand,
    @Default('') String logoText,
    String? logoUrl,
    @Default('') String title,
  }) = _ClaimResult;

  factory ClaimResult.fromJson(Map<String, dynamic> json) => _$ClaimResultFromJson(json);

  /// QR'a basılacak veri.
  String get qrData => qr ?? pin ?? code ?? opportunityId;

  /// Kutucuklara bölünmüş kişisel kod: yedek kod (6 hane) → tek tek, PNR → ikişerli.
  List<String> get pinParts {
    final p = (pin ?? '').replaceAll(RegExp(r'[\s-]'), '');
    if (p.isEmpty) return const [];
    final size = type == ClaimType.pnr ? 2 : 1;
    return [for (var i = 0; i < p.length; i += size) p.substring(i, (i + size).clamp(0, p.length))];
  }
}

enum WalletStatus { active, used, expired }

/// `GET /opportunities/mine` — kullanıcının fırsat cüzdanı öğesi.
@freezed
abstract class WalletItem with _$WalletItem {
  const factory WalletItem({
    required String id,
    required String opportunityId,
    @Default('') String brand,
    @Default('') String logoText,
    String? logoUrl,
    @Default('') String discountLabel,
    @Default('') String title,
    @Default(1) int tone,
    @JsonKey(unknownEnumValue: WalletStatus.expired) @Default(WalletStatus.active) WalletStatus status,
    DateTime? expiresAt,
    DateTime? usedAt,

    /// Kullanımda kazanılan BU'AN (0 = yok; canlıda henüz alan yok).
    @Default(0) int buanEarned,

    /// Aktif öğelerde kodun kendisi (çevrimdışı da gösterilebilsin diye).
    ClaimResult? claim,
  }) = _WalletItem;

  factory WalletItem.fromJson(Map<String, dynamic> json) => _$WalletItemFromJson(json);
}
