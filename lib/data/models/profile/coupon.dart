import 'package:freezed_annotation/freezed_annotation.dart';

part 'coupon.freezed.dart';
part 'coupon.g.dart';

enum CouponKind {
  @JsonValue('amount')
  amount,
  @JsonValue('percent')
  percent,
}

/// `GET /coupons` — kupon bakiyesi + kupon listesi. [accounts]: kurum bazlı bakiye hesapları (canlı `hesaplar`,
/// karar 0007); bakiye yalnız oluştuğu kurumun programlarında harcanır, "Genel bakiye" her kurumda.
@freezed
abstract class CouponWallet with _$CouponWallet {
  const factory CouponWallet({
    @Default(0) num balance,
    @Default(<Coupon>[]) List<Coupon> items,
    @Default(<BalanceAccount>[]) List<BalanceAccount> accounts,
  }) = _CouponWallet;

  factory CouponWallet.fromJson(Map<String, dynamic> json) => _$CouponWalletFromJson(json);
}

/// Kurum bakiyesi; [institutionId] null → genel bakiye (her kurumda harcanır).
@freezed
abstract class BalanceAccount with _$BalanceAccount {
  const factory BalanceAccount({String? institutionId, String? institutionName, @Default(0) num balance}) = _BalanceAccount;

  factory BalanceAccount.fromJson(Map<String, dynamic> json) => _$BalanceAccountFromJson(json);
}

@freezed
abstract class Coupon with _$Coupon {
  const factory Coupon({
    required String id,
    required String title,
    @JsonKey(unknownEnumValue: CouponKind.amount) @Default(CouponKind.amount) CouponKind kind,
    @Default(0) num value,

    /// Kaynak açıklaması (API içeriği): "Gürsu Havuzu iptali".
    @Default('') String source,
    String? code,
    DateTime? expiresAt,
    @Default(false) bool used,
    DateTime? usedAt,
  }) = _Coupon;

  factory Coupon.fromJson(Map<String, dynamic> json) => _$CouponFromJson(json);
}

/// `GET /coupons/movements` öğesi. [value] işaretlidir (+ tanımlandı, − kullanıldı).
@freezed
abstract class CouponMovement with _$CouponMovement {
  const factory CouponMovement({
    required String id,
    required String title,
    required DateTime date,
    @JsonKey(unknownEnumValue: CouponKind.amount) @Default(CouponKind.amount) CouponKind kind,
    @Default(0) num value,
  }) = _CouponMovement;

  factory CouponMovement.fromJson(Map<String, dynamic> json) => _$CouponMovementFromJson(json);
}
