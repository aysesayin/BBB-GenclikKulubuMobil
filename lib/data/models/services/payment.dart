import 'package:flutter/foundation.dart';

/// Ödeme ekranının girdisi: ödeme bekleyen kayıt.
@immutable
class PaymentRequest {
  const PaymentRequest({required this.registrationId, this.amount, this.title, this.step = 1, this.steps = 1});

  final String registrationId;

  /// Çağıranın bildiği tutar (canlıda sunucunun hizmet bedeli, mock'ta sepet toplamı); null → ekran sunucuya sorar.
  final num? amount;

  /// Program / etkinlik adı (ekranda alt başlık).
  final String? title;

  /// Aynı başvuruda birden çok kayıt ayrı ayrı ödenir (veli eşliği: velinin kendi kaydı da ücretli): bu ödeme
  /// [steps] ödemenin [step]'incisi. Ekran sırayı ve öteki ödemeyi bildirir.
  final int step, steps;
}

/// Kart formu girdisi. Yalnız ödeme isteği kurulurken bellekte durur: saklanmaz, loglanmaz ([toString] gizli).
/// Sunucu aynı kuralları yeniden uygular (`kart.*` hata kodları).
@immutable
class CardInput {
  const CardInput({required this.number, required this.expiryMonth, required this.expiryYear, required this.cvv, this.holder});

  /// Yalnız rakamlar.
  final String number;
  final int expiryMonth;

  /// Dört haneli yıl.
  final int expiryYear;
  final String cvv;
  final String? holder;

  @override
  String toString() => 'CardInput(gizli)';
}

/// Ödenecek tutar: sunucudaki hizmet bedeli (indirimler uygulanmış). Mock / yerel modda bilinmeyebilir.
@immutable
class PaymentSummary {
  const PaymentSummary({this.amount});

  final num? amount;
}

/// Ödeme başlatmanın sonraki adımı.
enum PaymentStartKind {
  /// İndirimler tutarı sıfırladı; kayıt ödeme alınmadan onaylandı.
  free,

  /// 3D'siz: provizyon başlatmada alındı; sonuç durum yoklamasıyla kesinleşir.
  completed,

  /// Banka sayfasına doğrudan gidilir ([PaymentStart.redirectUrl]).
  redirect,

  /// Sitenin 3D ara sayfası bankaya otomatik form gönderir ([PaymentStart.attemptNo] + [PaymentStart.pageKey]).
  bankForm,
}

@immutable
class PaymentStart {
  const PaymentStart({required this.kind, this.paymentId, this.redirectUrl, this.attemptNo, this.pageKey});

  final PaymentStartKind kind;

  /// Durum yoklamasının kimliği (`odemeId`).
  final String? paymentId;
  final String? redirectUrl;

  /// Banka dönüşünün ve ara sayfanın taşıdığı deneme numarası.
  final String? attemptNo;

  /// Ara sayfayı oturumsuz açan tek kullanımlık anahtar (5 dk).
  final String? pageKey;

  @override
  String toString() => 'PaymentStart(${kind.name}, $paymentId)';
}

/// Ödemenin sunucudaki durumu.
enum PaymentStatus {
  /// Bankadan sonuç bekleniyor (mutabakat birkaç dakikada kapatır).
  pending,
  completed,

  /// Banka reddetti: kayıt iptal edildi, yer bırakıldı.
  failed,

  /// Ödeme rezervasyon süresi dolduktan sonra ulaştı ve iade edildi.
  refunded,
  unknown,
}
