import 'package:flutter/foundation.dart';

import 'registration_summary.dart';

export 'registration_summary.dart';

/// Aidat ödemesinin konusu: sporcu ve seçilen aylar (en eski ödenmemiş aydan kesintisiz, `2026-11-01` biçiminde).
@immutable
class DuesTarget {
  const DuesTarget({required this.athleteId, required this.months});

  final String athleteId;
  final List<String> months;
}

/// Ödeme ekranının girdisi: ödeme bekleyen kayıt ya da ([PaymentRequest.dues]) sporcu aidatı.
@immutable
class PaymentRequest {
  const PaymentRequest({
    required this.registrationId,
    this.amount,
    this.balanceDeduction = 0,
    this.title,
    this.step = 1,
    this.steps = 1,
    this.summary,
    this.programId,
  }) : dues = null;

  /// Aidat ödemesi: kayda bağlı değil, tutarı sunucu seçilen aylardan hesaplar; [amount] yalnız ekranda görünür.
  const PaymentRequest.dues(DuesTarget this.dues, {required this.amount, this.summary})
    : registrationId = '',
      programId = null,
      balanceDeduction = 0,
      title = null,
      step = 1,
      steps = 1;

  /// Aidat ödemesinde boş.
  final String registrationId;

  /// Kaydın programı: ödeme onay metinleri programın kurumuna göre gelir. Çağıran bilmiyorsa null (canlı servis
  /// kayıttan bulur); aidat ödemesinde hep null.
  final String? programId;

  /// Doluysa aidat ödemesi.
  final DuesTarget? dues;

  /// Çağıranın bildiği tutar (canlıda sunucunun hizmet bedeli, mock'ta sepet toplamı); null → ekran sunucuya sorar.
  final num? amount;

  /// Bakiyeden karşılanan kısım ([amount]'tan düşülmüş); [amount] null ise ekran ikisini birlikte sorar.
  final num balanceDeduction;

  /// Program / etkinlik adı (ekranda alt başlık).
  final String? title;

  /// Aynı başvuruda birden çok kayıt ayrı ayrı ödenir (veli eşliği: velinin kendi kaydı da ücretli): bu ödeme
  /// [steps] ödemenin [step]'incisi. Ekran sırayı ve öteki ödemeyi bildirir.
  final int step, steps;

  /// Ekranın üstündeki kayıt özeti (kimin için, dönem, seans, tesis); null → yalnız [title].
  final RegistrationSummary? summary;
}

/// Ödeme adımında onaylatılan hukuki metin (`OnayMetniGorunumu`; proje kararı 0016): ön bilgilendirme formu, mesafeli
/// satış sözleşmesi. Metni kurum panelden yayımlar; [id] `onayMetniIdler` ile geri gönderilir.
@immutable
class PaymentConsent {
  const PaymentConsent({required this.id, required this.title, required this.body});

  /// Metnin yürürlükteki sürümünün kimliği.
  final String id;
  final String title;

  /// Temizlenmiş HTML.
  final String body;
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

/// Ödeme ekranında verilen onaylar. Yalnız kişinin gördüğü ve işaretlediği kutular gönderilir.
@immutable
class PaymentApprovals {
  const PaymentApprovals({this.consentIds = const [], this.refundTerm = false});

  /// Onaylanan hukuki metinlerin kimlikleri (`onayMetniIdler`).
  final List<String> consentIds;

  /// İade koşulu kutusu işaretli (`iadeKosuluOnayi`).
  final bool refundTerm;
}

/// Para iadesi yerine verilen karşılık (`yontem`, `iadeYontemi`).
enum RefundCredit {
  balance('BAKIYE'),
  coupon('KUPON');

  const RefundCredit(this.wire);

  final String wire;

  static RefundCredit? parse(Object? v) => values.where((c) => c.wire == v).firstOrNull;
}

/// Ödemede onaylatılan iade koşulu (`iadeKosulu`, mobil-program-kayit.md §15): kurum para iadesi yapmıyor, iptalde
/// ücret bakiye ya da kupon olur. Cümle uygulamadadır ([credit]); sürümü değişirse önceki işaret düşer.
@immutable
class RefundTerm {
  const RefundTerm({required this.textCode, required this.textVersion, this.credit});

  final String textCode, textVersion;

  /// Bu sürümün bilmediği metinde null: cümle gösterilemez, onay da gönderilmez.
  final RefundCredit? credit;

  String get version => '$textCode:$textVersion';
}

/// Ödemenin ön bilgisi. [amount]: sunucudaki hizmet bedeli (indirimler uygulanmış); aidatta ve mock / yerel modda null.
@immutable
class PaymentSummary {
  const PaymentSummary({this.amount, this.balanceDeduction = 0, this.invoiceAddressRequired = false, this.refundTerm});

  /// `faturaAdresiGerekli`: fatura adresi girilmeden ödeme başlatılamaz (422 `odeme.fatura_adresi_gerekli`).
  final bool invoiceAddressRequired;

  /// Onaylatılacak iade koşulu; yoksa null.
  final RefundTerm? refundTerm;

  final num? amount;

  /// `bakiyeDusumu`: kayıtta bakiyeden karşılanan kısım; [amount]'tan zaten düşülmüştür (0 = bakiye kullanılmadı).
  final num balanceDeduction;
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
  /// Bankadan sonuç bekleniyor (mutabakat birkaç dakikada kapatır) ya da son deneme reddedildi ([PaymentState.rejection]).
  pending,
  completed,

  /// Kayıt kapandı (ödeme süresi doldu): yer bırakıldı, programa yeniden kaydolunur.
  failed,

  /// Ödeme rezervasyon süresi dolduktan sonra ulaştı ve iade edildi.
  refunded,
  unknown,
}

/// Banka reddinin vatandaşa gösterilen nedeni (`redTuru`; 3D'siz POS'ta `odeme.red_<tür>` kodu). Ham banka kodu ve
/// iletisi istemciye gelmez.
enum PaymentRejection {
  cancelled('VAZGECILDI'),
  cardNot3dEnrolled('KART_3D_KAYITLI_DEGIL'),
  notVerified('DOGRULANAMADI'),
  bankDeclined('BANKA_REDDETTI'),
  connection('BAGLANTI'),
  notCompleted('TAMAMLANMADI'),
  other('DIGER');

  const PaymentRejection(this.wire);

  /// Sunucudaki `OdemeRedTuru` adı.
  final String wire;

  /// Red kodlarının öneki (`odeme.red_banka_reddetti`).
  static const codePrefix = 'odeme.red_';

  /// `redTuru` ya da `odeme.red_*` kodu → neden; boş → null, bilinmeyen → [other].
  static PaymentRejection? parse(Object? v) {
    var s = '${v ?? ''}'.trim();
    if (s.startsWith(codePrefix)) s = s.substring(codePrefix.length);
    if (s.isEmpty) return null;
    final upper = s.toUpperCase();
    return values.where((r) => r.wire == upper).firstOrNull ?? other;
  }

  /// Başlatma hatası banka reddi mi (3D'siz POS, 422 `odeme.red_*`).
  static bool isCode(String? code) => code?.startsWith(codePrefix) ?? false;
}

/// `odeme/{id}/durum` yanıtı: durum + banka reddi bilgisi (2026-12-23). Banka reddi yalnız denemeyi kapatır: ödeme
/// `BEKLEMEDE` kalır, yer [holdUntil]'e kadar tutulur ve aynı kayıtla başka kartla yeniden denenir.
@immutable
class PaymentState {
  const PaymentState(this.status, {this.retryable = false, this.rejection, this.holdUntil});

  final PaymentStatus status;

  /// `yenidenDenenebilir`: son deneme reddedildi, yer hâlâ tutuluyor.
  final bool retryable;

  /// `redTuru`: son denemenin red nedeni; reddedilmediyse null.
  final PaymentRejection? rejection;

  /// `rezervasyonBitis`: yerin tutulduğu son an; yalnız [retryable] iken, süresi olmayan kayıtta (antrenman) null.
  final DateTime? holdUntil;

  static const pending = PaymentState(PaymentStatus.pending);
  static const completed = PaymentState(PaymentStatus.completed);

  /// Reddedildi, yeniden denenebilir.
  bool get isRejected => status == PaymentStatus.pending && retryable;

  /// Kayıt kapandı: `BASARISIZ` ya da reddedilip süresi doldu (`BEKLEMEDE` + `redTuru` + `yenidenDenenebilir: false`;
  /// temizlik işi çalışana kadar sunucu böyle döner).
  bool get isClosed => status == PaymentStatus.failed || (status == PaymentStatus.pending && !retryable && rejection != null);

  /// Bankanın sonucu henüz gelmedi (yoklama sürer).
  bool get isWaiting => (status == PaymentStatus.pending || status == PaymentStatus.unknown) && !isRejected && !isClosed;

  @override
  String toString() => 'PaymentState(${status.name}, $retryable, ${rejection?.name}, $holdUntil)';
}
