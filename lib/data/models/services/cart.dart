import 'package:freezed_annotation/freezed_annotation.dart';

import 'escort.dart';

export 'escort.dart';

part 'cart.freezed.dart';
part 'cart.g.dart';

@freezed
abstract class CartItem with _$CartItem {
  const factory CartItem({
    required String id,
    required String title,
    @Default('') String itemId,
    String? sessionId,
    @Default('') String facilityName,
    DateTime? start,

    /// Kaydın bitişi (canlı `bitisTarihi`): başlangıçtan farklı günse dönemlik kayıt, ödeme özetinde tarih aralığı.
    DateTime? end,

    /// Seçilen seansın adı (canlı `grupAdi`); seanssız programda boş.
    @Default('') String groupName,
    @Default('') String participantName,

    /// true → katılımcı kullanıcının kendisi ("Kendim").
    @Default(false) bool forSelf,

    /// Çocuk kaydında çocuğun kimliği (`SepetKalemiDto.cocukId`); null → kullanıcının kendi kalemi.
    String? childId,
    @Default(0) num price,
    @Default(3) int tile,
    @Default('wave') String icon,

    /// Kontenjan doluydu, yer tutulamadı: onayda bekleme listesine yazılır (sayaç yok).
    @Default(false) bool waitlist,

    /// Kullanıcı bekleme listesine yazılmayı açıkça onayladı mı?
    @Default(false) bool waitlistConsent,

    /// Veli eşlikli kayıtta velinin kalemi ya da eşlik edilen çocuğun kalemi (ikisi birlikte kaldırılır).
    @JsonKey(unknownEnumValue: Escort.none) @Default(Escort.none) Escort escort,

    /// Başvuruda belge yüklendi: kayıt personel incelemesine girer, ödeme belgeler uygun bulununca açılır.
    @Default(false) bool documentReview,
  }) = _CartItem;

  factory CartItem.fromJson(Map<String, dynamic> json) => _$CartItemFromJson(json);
}

/// `GET /cart` — sunucu saatine göre rezerv bitişi ([expiresAt] & [serverTime]).
@freezed
abstract class Cart with _$Cart {
  const Cart._();

  const factory Cart({
    @Default(<CartItem>[]) List<CartItem> items,
    DateTime? expiresAt,
    DateTime? serverTime,
    @Default(5) int holdMinutes,
  }) = _Cart;

  factory Cart.fromJson(Map<String, dynamic> json) => _$CartFromJson(json);

  num get subtotal => items.fold<num>(0, (s, i) => s + i.price);
}

/// `POST /cart/hold` yanıtı: kontenjan rezervi. [waitlist] → yer tutulamadı, [expiresAt] yok.
@freezed
abstract class CartHold with _$CartHold {
  const factory CartHold({
    required String cartItemId,
    DateTime? expiresAt,
    DateTime? serverTime,
    @Default(false) bool waitlist,
  }) = _CartHold;

  factory CartHold.fromJson(Map<String, dynamic> json) => _$CartHoldFromJson(json);
}

enum CheckoutStatus { paid, pending3ds, failed, unknown }

/// `POST /cart/checkout` yanıtı. [CheckoutStatus.pending3ds] → kart gerekli: ödeme ekranı [orderId] kaydını öder
/// (kart formu + 3D Secure). [paymentUrl] yalnız mock sözleşmesinde gelir, kullanılmaz.
@freezed
abstract class CheckoutResult with _$CheckoutResult {
  const factory CheckoutResult({
    required String orderId,
    String? paymentUrl,
    @JsonKey(unknownEnumValue: CheckoutStatus.unknown) @Default(CheckoutStatus.pending3ds) CheckoutStatus status,

    /// Ödeme başlatılamadıysa sunucunun iş gerekçesi (canlıda yalnız `odeme/baslat` 200 gövdesinin `mesaj`'ı; hata
    /// yanıtının başlığı taşınmaz, ekran kendi metnini gösterir).
    String? message,

    /// Ödenecek tutar (canlıda sunucunun hizmet bedeli, indirimler uygulanmış).
    num? amount,

    /// Kayıtta bakiyeden karşılanan kısım (`bakiyeDusumu`); [amount]'tan zaten düşülmüştür, yalnız gösterilir.
    @Default(0) num balanceDeduction,

    /// Aynı onayda ödeme bekleyen öteki kayıtlar (veli eşliğinde çocuğun ya da velinin kaydı): [orderId]'den sonra
    /// sırayla ödenir; sonuç [CheckoutStatus.failed] ise bunlar da Başvurularım'da ödenmeyi bekler. Biri ödenmezse süre
    /// dolunca sunucu eşlik zincirini birlikte iptal eder.
    @Default(<String>[]) List<String> moreOrderIds,

    /// Kayıt istenen belgelerin personel incelemesinde (canlı `belgeIncelemede`, proje kararı 0013): ödemesi şimdi
    /// alınmaz. [moreOrderIds]'te ya da [orderId]'de ödeme bekleyen kayıt varsa o, incelemedeki değil öteki kayıttır.
    @Default(false) bool documentReview,

    /// İncelemedeki kayıt ücretli: belgeler uygun bulununca ödeme adımı Başvurularım'da açılır.
    @Default(false) bool paymentAfterReview,
  }) = _CheckoutResult;

  factory CheckoutResult.fromJson(Map<String, dynamic> json) => _$CheckoutResultFromJson(json);
}

/// Sepet + cihaz saatine çevrilmiş rezerv bitişi.
class CartSnapshot {
  const CartSnapshot({required this.cart, required this.deadline});

  final Cart cart;

  /// Sunucu/cihaz saat farkı düzeltilmiş bitiş anı. null → rezerv yok.
  final DateTime? deadline;
}
