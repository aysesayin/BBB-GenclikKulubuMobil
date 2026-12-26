import 'package:freezed_annotation/freezed_annotation.dart';

part 'benefits.freezed.dart';
part 'benefits.g.dart';

// Not: `/users/me/discounts` ve `/coupons` profil özelliğiyle ortak uçlardır; alan adları
// lib/data/models/profile/{discount,coupon}.dart ile aynı tutulur. Sepet yalnız gereken alanları okur.

enum DiscountStatus { approved, expiring, pending, rejected, expired, unknown }

/// Kupon kodu önizlemesi (canlı `kupon/dogrula` → `KuponDogrulamaSonucu`). Kupon harcanmaz; indirim onaylamada
/// (`rezervasyon/onayla {kuponKodu}`) uygulanır. [message]: geçersizse sunucunun sebebi (ör. "Kuponun geçerlilik
/// süresi dolmuş.").
@immutable
class CouponCheck {
  const CouponCheck({required this.valid, this.discount = 0, this.message, this.leftover = 0, this.leftoverToBalance = false});

  final bool valid;
  final num discount;
  final String? message;

  /// Tutar kuponunun bu kayıtta kullanılmayan kısmı; yoksa 0. Hiçbir durumda yanmaz.
  final num leftover;

  /// [leftover] kurumdaki bakiyeye geçer; değilse kuponda kalır, sonraki kayıtta kullanılır.
  final bool leftoverToBalance;
}

/// Ödemeden önce kendiliğinden uygulanacak tek indirim (`IndirimSatiriDto {kod, ad, tutar}`, ₺). [name] sunucunun
/// Türkçe adıdır; [staffCode] ve [siblingCode] uygulamanın dilinde gösterilir (site `indirimOzeti.ts` `CEVRILEN`).
@immutable
class DiscountLine {
  const DiscountLine({required this.code, this.name = '', required this.amount});

  final String code, name;
  final num amount;

  /// Personel indirimi (ortak karar 0078).
  static const staffCode = 'PERSONEL_INDIRIMI';

  /// Kardeş indirimi (mobil-program-kayit §10).
  static const siblingCode = 'KARDES_INDIRIMI';

  bool get isStaff => code == staffCode;
  bool get isSibling => code == siblingCode;

  @override
  bool operator ==(Object other) =>
      other is DiscountLine && other.code == code && other.name == name && other.amount == amount;

  @override
  int get hashCode => Object.hash(code, name, amount);
}

/// `GET indirim/onizleme` (`IndirimOnizlemeDto`, ₺): programda kendiliğinden uygulanacak indirimlerin dökümü. Kupon
/// ve bakiye dahil değil; kesin tutar ödeme başlatılırken sunucudan gelir.
@immutable
class DiscountPreview {
  const DiscountPreview({
    this.listPrice = 0,
    this.totalDiscount = 0,
    this.finalPrice = 0,
    this.lines = const [],
    this.capped = false,
  });

  final num listPrice, totalDiscount, finalPrice;
  final List<DiscountLine> lines;

  /// Toplanan indirimler birleşme tavanına takıldı (`tavanUygulandi`).
  final bool capped;

  static const none = DiscountPreview();

  /// Program sayfasında indirimli fiyat gösterilir mi (site `programIndirimi`): sunucunun nihai fiyatı daha düşükse.
  bool get applies => listPrice > 0 && finalPrice < listPrice;

  /// İndirimin etiketteki yüzdesi: sunucunun uyguladığı tutarın indirimsiz fiyata oranı (birleşme tavanı tutarı
  /// küçültmüş olabilir), en çok bir ondalık.
  num percentOf(DiscountLine line) {
    final v = (line.amount / listPrice * 1000).round() / 10;
    return v % 1 == 0 ? v.toInt() : v;
  }

  /// Aynı kayıttaki dökümlerin satırları koda göre toplanır; sıfır ve eksi tutar gösterilmez (site `indirimSatirlari`).
  static List<DiscountLine> mergeLines(Iterable<DiscountPreview> previews) {
    final merged = <String, DiscountLine>{};
    for (final line in previews.expand((p) => p.lines)) {
      if (line.amount <= 0) continue;
      final old = merged[line.code];
      merged[line.code] = DiscountLine(code: line.code, name: line.name, amount: _round((old?.amount ?? 0) + line.amount));
    }
    return merged.values.toList();
  }

  static num _round(num v) => (v * 100).round() / 100;
}

/// `GET /users/me/discounts` öğesi — sepetteki "Uygun indirimler" satırı.
@freezed
abstract class EligibleDiscount with _$EligibleDiscount {
  const EligibleDiscount._();

  const factory EligibleDiscount({
    required String id,
    @Default('') String typeId,
    @JsonKey(name: 'typeName') @Default('') String name,

    /// Yüzde (50 → %50).
    @Default(0) int rate,
    @JsonKey(unknownEnumValue: DiscountStatus.unknown) @Default(DiscountStatus.pending) DiscountStatus status,
    DateTime? validUntil,
  }) = _EligibleDiscount;

  factory EligibleDiscount.fromJson(Map<String, dynamic> json) => _$EligibleDiscountFromJson(json);

  bool get usable => (status == DiscountStatus.approved || status == DiscountStatus.expiring) && rate > 0;
}

/// `GET /coupons` öğesi (yalnız sepetin ihtiyaç duyduğu alanlar).
@freezed
abstract class Coupon with _$Coupon {
  const factory Coupon({
    required String id,
    @Default('') String title,

    /// `amount` | `percent`
    @Default('amount') String kind,
    @Default(0) num value,
    @Default(false) bool used,
  }) = _Coupon;

  factory Coupon.fromJson(Map<String, dynamic> json) => _$CouponFromJson(json);
}

/// `GET /coupons` — tutar kuponlarının bakiyesi (rapor telafisi vb.).
@freezed
abstract class CouponWallet with _$CouponWallet {
  const factory CouponWallet({
    @Default(0) num balance,
    @Default(<Coupon>[]) List<Coupon> items,
  }) = _CouponWallet;

  factory CouponWallet.fromJson(Map<String, dynamic> json) => _$CouponWalletFromJson(json);
}
