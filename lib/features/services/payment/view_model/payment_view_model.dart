import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/services/payment.dart';
import '../../../../data/repositories/cart_repository.dart' show Clock;
import '../../../../data/repositories/payment_repository.dart';
import '../../../../data/services/cart_payment_launcher.dart';
import '../card_rules.dart';
import 'payment_consents.dart';

enum PaymentPhase {
  /// Kart formu.
  form,

  /// Fatura adresi eksik: kart alanlarından önce adres formu (proje kararı 0018). Kayıt ve yer değişmez.
  address,

  /// `odeme/baslat` sürüyor.
  starting,

  /// Bankanın 3D Secure sayfası açık.
  bank,

  /// Sonuç sunucuya soruluyor.
  verifying,

  /// Banka reddetti, yer hâlâ tutuluyor: neden, son an ve kalan süre + "Başka kartla dene" ([PaymentViewModel.retry]).
  rejected,
}

enum CardField { number, expiry, cvv, holder }

/// Formun üstündeki bilgi notu.
enum PaymentNotice {
  /// 3D Secure tamamlanmadan çıkıldı; tahsilat yok, yeniden denenebilir.
  bankIncomplete,

  /// Banka sayfası açılamadı.
  bankPageFailed,

  /// Sunucu onay istedi (`odeme.onay_eksik`): metinler ödeme ekranı açıldıktan sonra yayımlandı ya da alınamamıştı.
  consentMissing,

  /// Onaylanan metin bu arada yenilendi (`onay.gecersiz_metin`).
  consentRenewed,

  /// Sunucu onay istiyor ama metinler alınamadı ([PaymentViewModel.reloadConsents]).
  consentLoadFailed,

  /// İade koşulu onaylanmadı (`odeme.iade_kosulu_onayi_eksik`).
  refundTermMissing,

  /// Sunucu bu sürümün bilmediği bir iade koşulunu onaylatmak istiyor: uygulama güncellenmeli.
  refundTermUnsupported;

  /// Onay notu, kart alanları yeniden doldurulurken de görünür kalır.
  bool get isConsent => this != bankIncomplete && this != bankPageFailed;
}

/// Ödemenin ekrandan çıkış nedeni (metni görünüm seçer).
enum PaymentEndReason {
  paid,

  /// Banka yanıtı gecikti; mutabakat kapatır.
  pending,

  /// Kayıt kapandı: ödeme süresi doldu (reddedilen ödeme süre içinde yeniden denenmedi); yer bırakıldı, programa
  /// yeniden kaydolunur. Banka reddi tek başına buraya düşmez ([PaymentPhase.rejected]).
  expired,

  /// Ödeme rezervasyon süresinden sonra ulaştı, iade edildi.
  refunded,

  /// Kayıt artık ödeme beklemiyor (süre doldu, iptal edildi); gerekçe [PaymentEnd.serverMessage].
  closed,

  /// Kardeş indirimi aynı sepetteki öteki kayda bağlı ([PaymentResult.siblingFirstCode]): önce o ödenir. Bu kayıt
  /// ödeme beklemeye devam eder; gerekçe (hangi kayıt) [PaymentEnd.serverMessage].
  siblingFirst,
}

class PaymentEnd {
  const PaymentEnd(this.reason, {this.serverMessage, this.code});

  final PaymentEndReason reason;
  final String? serverMessage;

  /// Kapatan sunucu hatasının kodu (ör. `aidat.odeme_kapali`).
  final String? code;

  PaymentOutcome get outcome => switch (reason) {
    PaymentEndReason.paid => PaymentOutcome.success,
    PaymentEndReason.pending => PaymentOutcome.pending,
    _ => PaymentOutcome.failed,
  };
}

/// Formdaki değerler. Yalnız görünümün alanlarında yaşar; buraya yalnız doğrulama ve gönderim anında gelir.
class CardDraft {
  const CardDraft({this.number = '', this.expiry = '', this.cvv = '', this.holder = ''});

  final String number, expiry, cvv, holder;

  String get digits => CardRules.digits(number);

  /// "AA/YY" → (ay, yıl).
  (String, String) get expiryParts {
    final d = CardRules.digits(expiry);
    return (d.length >= 2 ? d.substring(0, 2) : d, d.length > 2 ? d.substring(2) : '');
  }

  @override
  String toString() => 'CardDraft(gizli)';
}

/// Bankaya açılacak sayfa: `GET` ([body] yok) ya da sitenin 3D ara sayfasına form `POST`'u.
class BankPage {
  const BankPage(this.uri, {this.body});

  final Uri uri;

  /// `application/x-www-form-urlencoded` alanları (tek kullanımlık `anahtar`).
  final Map<String, String>? body;

  /// Bankadan dönüşün son adımı: site `/odeme/donus/{no}` sonucu işleyip buraya yönlendirir. Daha önceki adımlar
  /// (ara sayfa, banka, dönüş rotası) web görünümünde yürür; buraya gelince görünüm kapanır.
  static bool isReturn(Uri uri) {
    final site = Uri.parse(ApiConfig.liveSiteUrl);
    final path = uri.path.endsWith('/') && uri.path.length > 1 ? uri.path.substring(0, uri.path.length - 1) : uri.path;
    return uri.scheme == site.scheme && uri.host == site.host && uri.port == site.port && path == LiveEndpoints.paymentResultPath;
  }

  /// Banka 3D doğrulamasını bitirip sitenin dönüş rotasına (`/odeme/donus/{no}`) geldi: site sonucu API'ye iletir,
  /// tahsilat bu adımda yapılır. Buradan sonra çıkılsa da kart çekilmiş olabilir.
  static bool isCallback(Uri uri) {
    final callback = Uri.parse(ApiConfig.paymentReturnUrl);
    return uri.scheme == callback.scheme &&
        uri.host == callback.host &&
        uri.port == callback.port &&
        (uri.path == callback.path || uri.path.startsWith('${callback.path}/'));
  }

  @override
  String toString() => 'BankPage(${uri.path})';
}

/// Kart bilgileri + 3D Secure (sitenin `OdemeKartFormu` + `/odeme` dönüş yoklamasıyla aynı akış; taksit yok).
///
/// Kart verisi VM'de durmaz: [submit] taslağı alır, isteği kurar, bırakır. Başarısız başlatmada kayıt hâlâ ödeme
/// bekliyorsa form kalır. Banka reddi yalnız denemeyi kapatır (2026-12-23): yer süre dolana kadar tutulur, aynı kayıtla
/// başka kartla yeniden denenir; süre dolunca kayıt kapanır ([PaymentEndReason.expired]).
class PaymentViewModel extends BaseViewModel {
  PaymentViewModel(this._repo, {required this.request, Clock? now, Future<void> Function(Duration)? wait})
    : _now = now ?? DateTime.now,
      _wait = wait ?? Future<void>.delayed,
      _amount = request.amount,
      _balanceDeduction = request.balanceDeduction;

  final PaymentRepository _repo;
  final PaymentRequest request;
  final Clock _now;
  final Future<void> Function(Duration) _wait;

  /// Online aidat ödemesi kapalı (gelir sahibi kurum ayarlı değil).
  static const duesClosedCode = 'aidat.odeme_kapali';

  /// Web ile aynı: sonuç gecikirse artan aralıkla en çok 6 kez sorulur (1+2+3+4+5 sn).
  static const maxPolls = 6;

  /// 3D'den banka siteye dönmeden çıkıldıysa kısa yoklama (tahsilat yalnız dönüşte yapılır; önceki deneme kaçmasın).
  static const closedPolls = 2;

  /// Banka sitenin dönüş rotasına geldi ([BankPage.isCallback]): tahsilat sürüyor olabilir.
  bool _bankReplied = false;

  PaymentPhase _phase = PaymentPhase.form;
  PaymentPhase get phase => _phase;

  num? _amount;
  num? get amount => _amount;

  /// Kayıtta bakiyeden karşılanan kısım; [amount]'tan zaten düşülmüştür, yalnız gösterilir.
  num _balanceDeduction;
  num get balanceDeduction => _balanceDeduction;

  /// Ön bilgi (tutar, iade koşulu, fatura adresi) sorulurken.
  bool _loadingInfo = false;
  bool get loadingInfo => _loadingInfo;
  bool get loadingAmount => _loadingInfo && _amount == null && request.dues == null;

  /// Kişi adresini kaydettikten sonra da eksik göründü.
  bool _addressStillMissing = false;
  bool get addressStillMissing => _addressStillMissing;

  bool _tried = false;
  bool get tried => _tried;

  Map<CardField, String> _errors = const {};

  /// Sunucunun alan hatası (`kart.*`; değer taşımaz). Alan değişene kadar görünür.
  (CardField, String)? _serverField;

  /// Alan hataları: istemci kuralı (ilk denemeden sonra) ve sunucunun `kart.*` kodu.
  Map<CardField, String> get errors => {
    if (_tried) ..._errors,
    if (_serverField case (final field, final code)) field: code,
  };

  /// Formun üstündeki genel hata (sunucu iletisi ya da tipli hata).
  AppException? _error;
  AppException? get error => _error;

  PaymentNotice? _notice;
  PaymentNotice? get notice => _notice;

  BankPage? _bankPage;
  BankPage? get bankPage => _bankPage;

  /// Ödeme öncesi onaylar (hukuki metinler, iade koşulu); kutu yoksa ekranda bölüm çizilmez.
  final consents = PaymentConsents();

  /// "Öde" basılabilir: form açık, ön bilgi ve metinler yüklendi, kutuların hepsi işaretli.
  bool get canPay => _phase == PaymentPhase.form && !_loadingInfo && consents.complete;

  String? _paymentId;

  /// Son denemenin red nedeni: [PaymentPhase.rejected]'te ekranın, formda (3D'siz POS reddi) satır içi notun konusu.
  PaymentRejection? _rejection;
  PaymentRejection? get rejection => _rejection;

  /// Yerin tutulduğu son an (son durum yanıtının `rezervasyonBitis`'i); bilinmiyorsa ya da süresizse null (sayaç yok).
  DateTime? _holdUntil;
  DateTime? get holdUntil => _holdUntil;

  /// Kalan tutma süresi (sayaç); [holdUntil] yoksa null.
  Duration? get holdLeft {
    final until = _holdUntil;
    if (until == null) return null;
    final left = until.difference(_now());
    return left.isNegative ? Duration.zero : left;
  }

  bool get busy => _phase == PaymentPhase.starting || _phase == PaymentPhase.verifying;

  /// Ekran açılışı: onay metinleri ve ödemenin ön bilgisi birlikte sorulur.
  Future<PaymentEnd?> init() => _loadAll();

  Future<PaymentEnd?> _loadAll() async {
    final loadingConsents = _loadConsents();
    final end = await _loadInfo();
    if (end != null) return end;
    await loadingConsents;
    return null;
  }

  /// Metinleri getirir, işaretleri sıfırlar. Alınamazsa (eski sunucuda 404, ağ hatası) ödeme engellenmez: metin
  /// gerekliyse sunucu `baslat`'ta söyler (site ile aynı).
  Future<void> _loadConsents() async {
    consents.begin();
    notify();
    final r = await _repo.consents(request);
    if (isDisposed) return;
    consents.finish(r.dataOrNull);
    notify();
  }

  void acceptConsent(String id, {required bool value}) {
    if (_phase != PaymentPhase.form) return;
    consents.accept(id, value: value);
    notify();
  }

  void acceptRefundTerm({required bool value}) {
    if (_phase != PaymentPhase.form) return;
    consents.acceptRefundTerm(value: value);
    notify();
  }

  /// [PaymentNotice.consentLoadFailed] notundaki "Tekrar dene".
  Future<PaymentEnd?> reloadConsents() async {
    if (_phase != PaymentPhase.form || consents.loading || _loadingInfo) return null;
    final end = await _loadAll();
    if (end != null) return end;
    if (isDisposed || _notice != PaymentNotice.consentLoadFailed || consents.boxCount == 0) return null;
    _notice = consents.items.isEmpty ? PaymentNotice.refundTermMissing : PaymentNotice.consentMissing;
    notify();
    return null;
  }

  /// Ödemenin ön bilgisi: iade koşulu, fatura adresi gerekli mi ve (çağıran vermediyse) tutar. Kayıt artık ödeme
  /// beklemiyorsa ekran kapanır; başka hata ödemeyi engellemez, başlatmada sunucu denetler (site ile aynı).
  Future<PaymentEnd?> _loadInfo() async {
    _loadingInfo = true;
    notify();
    final r = request.dues == null ? await _repo.summary(request.registrationId) : await _repo.duesInfo();
    if (isDisposed) return null;
    _loadingInfo = false;
    final info = r.dataOrNull;
    consents.refundTerm = info?.refundTerm;
    if (r case Failure(error: final NotFoundException e) when request.dues == null) {
      notify();
      return PaymentEnd(PaymentEndReason.closed, serverMessage: e.serverMessage);
    }
    if (info != null && _amount == null) {
      _amount = info.amount;
      _balanceDeduction = info.balanceDeduction;
    }
    // Adres formu, yanıt gelene kadar yerinde kalır (kişinin yazdıkları silinmesin).
    if (_phase == PaymentPhase.form || _phase == PaymentPhase.address) {
      _phase = (info?.invoiceAddressRequired ?? false) ? PaymentPhase.address : PaymentPhase.form;
    }
    notify();
    return null;
  }

  /// Fatura adresi kaydedildi (ya da kişi başka yerden eklediğini söyledi): ön bilgi yeniden okunur, eksik değilse
  /// kart formu açılır.
  Future<PaymentEnd?> addressAdded() async {
    if (_phase != PaymentPhase.address || _loadingInfo) return null;
    _addressStillMissing = false;
    final end = await _loadInfo();
    if (isDisposed || end != null) return end;
    _addressStillMissing = _phase == PaymentPhase.address;
    notify();
    return null;
  }

  /// Hata kodları: `number`, `expiry`, `cvv:{hane}`, `holder`. Görünüm metne çevirir.
  Map<CardField, String> validate(CardDraft d) {
    final (month, year) = d.expiryParts;
    return {
      if (!CardRules.luhn(d.digits)) CardField.number: 'number',
      if (!CardRules.expiryValid(month, year, _now())) CardField.expiry: 'expiry',
      if (!CardRules.cvvValid(d.cvv, d.digits)) CardField.cvv: 'cvv:${CardRules.cvvLength(d.digits)}',
      if (d.holder.trim().length > CardRules.maxHolder) CardField.holder: 'holder',
    };
  }

  /// Alan değişince: ilk denemeden sonra hatalar canlı güncellenir; sunucu hatası ve not silinir.
  void edited(CardDraft d) {
    final notice = (_notice?.isConsent ?? false) ? _notice : null;
    if (!_tried && _error == null && _notice == notice && _serverField == null) return;
    if (_tried) _errors = validate(d);
    _serverField = null;
    _error = null;
    _notice = notice;
    notify();
  }

  static const _serverFields = {
    'kart.numara_gecersiz': CardField.number,
    'kart.son_kullanma_gecersiz': CardField.expiry,
    'kart.cvv_gecersiz': CardField.cvv,
    'kart.sahibi_gecersiz': CardField.holder,
  };

  /// Ödemeyi başlatır. Ekran kapanacaksa sonucu döner; bankaya gidilecekse [bankPage] dolar (null döner).
  /// [onSent]: istek yanıtlandı (başarılı ya da değil): görünüm kart alanlarını hemen siler (web ile aynı).
  Future<PaymentEnd?> submit(CardDraft d, {void Function()? onSent}) async {
    if (!canPay) return null;
    _tried = true;
    _errors = validate(d);
    _serverField = null;
    _error = null;
    _notice = null;
    _rejection = null;
    if (_errors.isNotEmpty) {
      notify();
      return null;
    }
    _phase = PaymentPhase.starting;
    notify();
    final (month, year) = d.expiryParts;
    final holder = d.holder.trim();
    final card = CardInput(
      number: d.digits,
      expiryMonth: int.parse(month),
      expiryYear: CardRules.fullYear(year)!,
      cvv: d.cvv,
      holder: holder.isEmpty ? null : holder,
    );
    final cvvLength = CardRules.cvvLength(card.number);
    final dues = request.dues;
    final approvals = consents.approvals;
    final r = dues == null
        ? await _repo.start(request.registrationId, card, approvals: approvals)
        : await _repo.startDues(dues, card, approvals: approvals);
    if (isDisposed) return null;
    onSent?.call();
    _tried = false;
    _errors = const {};
    switch (r) {
      case Success(:final data):
        return _started(data);
      case Failure(:final error):
        return _startFailed(error, cvvLength);
    }
  }

  Future<PaymentEnd?> _started(PaymentStart s) async {
    _paymentId = s.paymentId ?? _paymentId;
    switch (s.kind) {
      case PaymentStartKind.free:
        return const PaymentEnd(PaymentEndReason.paid);
      case PaymentStartKind.completed:
        return _verify(maxPolls);
      case PaymentStartKind.redirect:
        final uri = Uri.tryParse(s.redirectUrl ?? '');
        if (uri == null || !uri.hasScheme) return _backToForm(PaymentNotice.bankPageFailed);
        _openBank(BankPage(uri));
      case PaymentStartKind.bankForm:
        _openBank(BankPage(Uri.parse(LiveEndpoints.paymentBankPage(s.attemptNo!)), body: {'anahtar': s.pageKey!}));
    }
    return null;
  }

  void _openBank(BankPage page) {
    _bankPage = page;
    _bankReplied = false;
    _phase = PaymentPhase.bank;
    notify();
  }

  /// Ödeme metni onaylanmamış / onaylanan sürüm yenilenmiş (422): bankaya gidilmedi, kayıt ve yer durur.
  static const consentMissingCode = 'odeme.onay_eksik';
  static const consentRenewedCode = 'onay.gecersiz_metin';

  /// Fatura adresi girilmeden / iade koşulu onaylanmadan ödeme başlatılmaz (422): bankaya gidilmedi, kayıt ve yer durur.
  static const addressRequiredCode = 'odeme.fatura_adresi_gerekli';
  static const refundTermMissingCode = 'odeme.iade_kosulu_onayi_eksik';

  Future<PaymentEnd?> _startFailed(AppException e, int cvvLength) async {
    if (e.code == addressRequiredCode) {
      _phase = PaymentPhase.address;
      notify();
      return null;
    }
    if (e.code == refundTermMissingCode) {
      consents.clearRefundTerm();
      final end = await _loadInfo();
      if (isDisposed || end != null) return end;
      return _backToForm(
        consents.refundTermUnsupported
            ? PaymentNotice.refundTermUnsupported
            : consents.refundTerm == null
            ? PaymentNotice.consentLoadFailed
            : PaymentNotice.refundTermMissing,
      );
    }
    if (e.code == consentMissingCode || e.code == consentRenewedCode) {
      await _loadConsents();
      if (isDisposed) return null;
      final missing = consents.failed || (consents.items.isEmpty && e.code == consentMissingCode);
      return _backToForm(
        missing
            ? PaymentNotice.consentLoadFailed
            : e.code == consentRenewedCode
            ? PaymentNotice.consentRenewed
            : PaymentNotice.consentMissing,
      );
    }
    // 3D'siz POS reddi: yalnız deneme kapandı, form açık kalır (neden satır içinde; bilinen son an varsa sayaçla).
    if (PaymentRejection.isCode(e.code)) {
      _rejection = PaymentRejection.parse(e.code);
      _phase = PaymentPhase.form;
      notify();
      return null;
    }
    // Ödeme süresi doldu: kayıt kapandı (önceki deneme bu arada tamamlandıysa ödeme alınmıştır).
    if (e.code == expiredCode) {
      if (_paymentId != null && (await _status())?.status == PaymentStatus.completed) return const PaymentEnd(PaymentEndReason.paid);
      if (isDisposed) return null;
      return const PaymentEnd(PaymentEndReason.expired);
    }
    // Kardeş indirimi: önce aynı sepetteki öteki kayıt ödenir. Form açık kalsaydı her deneme aynı hatayı alırdı.
    if (e.code == PaymentResult.siblingFirstCode) {
      return PaymentEnd(PaymentEndReason.siblingFirst, serverMessage: e.serverMessage, code: e.code);
    }
    if (_serverFields[e.code] case final field?) {
      _serverField = (field, switch (field) {
        CardField.cvv => 'cvv:$cvvLength',
        CardField.number => 'number',
        CardField.expiry => 'expiry',
        CardField.holder => 'holder',
      });
      _phase = PaymentPhase.form;
      notify();
      return null;
    }
    if (request.dues != null) return _duesStartFailed(e);
    // Kayıt hâlâ ödeme bekliyor mu (3D'siz banka reddi kaydı iptal eder; süre dolmuş olabilir)?
    final still = await _repo.summary(request.registrationId);
    if (isDisposed) return null;
    if (still case Failure(error: NotFoundException())) {
      // Önceki deneme bu arada tamamlandıysa (ör. 3D'den erken çıkıldı) ödeme alınmıştır.
      if (_paymentId != null && (await _status())?.status == PaymentStatus.completed) return const PaymentEnd(PaymentEndReason.paid);
      return PaymentEnd(PaymentEndReason.closed, serverMessage: e.serverMessage);
    }
    _error = e;
    _phase = PaymentPhase.form;
    notify();
    return null;
  }

  /// Aidatta sorulacak kayıt yok: ödeme kapandıysa ya da aidat bulunamadıysa ekran kapanır, aksi halde form hatayla
  /// kalır. Önceki deneme bu arada tamamlandıysa ödeme alınmıştır.
  Future<PaymentEnd?> _duesStartFailed(AppException e) async {
    if (_paymentId != null && (await _status())?.status == PaymentStatus.completed) return const PaymentEnd(PaymentEndReason.paid);
    if (isDisposed) return null;
    if (e.code == duesClosedCode || e is NotFoundException) {
      return PaymentEnd(PaymentEndReason.closed, serverMessage: e.serverMessage, code: e.code);
    }
    _error = e;
    _phase = PaymentPhase.form;
    notify();
    return null;
  }

  /// Web görünümü site dönüşüne ulaştı ([BankPage.isReturn]).
  Future<PaymentEnd?> bankReturned() async {
    if (_phase != PaymentPhase.bank) return null;
    return _verify(maxPolls);
  }

  /// Web görünümü sitenin dönüş rotasına geçti ([BankPage.isCallback]): 3D doğrulaması bitti, site tahsilatı yapıyor.
  void bankReplied() {
    if (_phase == PaymentPhase.bank) _bankReplied = true;
  }

  /// Kullanıcı 3D sayfasından çıktı. Banka siteye dönmediyse tahsilat yapılamaz: kısa yoklama, sonuç yoksa form
  /// "tahsilat yapılmadı" notuyla yeniden açılır. Döndüyse kart çekilmiş olabilir: dönüşteki gibi tam yoklama, sonuç
  /// gelmezse "kontrol ediliyor" (ikinci deneme açılmaz; mükerrer çekim olmasın).
  Future<PaymentEnd?> bankClosed() async {
    if (_phase != PaymentPhase.bank) return null;
    if (_bankReplied) return _verify(maxPolls);
    return _verify(closedPolls, onPending: PaymentNotice.bankIncomplete);
  }

  /// Banka / ara sayfa açılamadı (ağ hatası, süresi dolmuş anahtar). Deneme sunucuda mutabakatla kapanır. Hata banka
  /// siteye döndükten sonraysa tahsilat sürüyor olabilir: [bankClosed] gibi tam yoklama.
  Future<PaymentEnd?> bankFailed() async {
    if (_phase != PaymentPhase.bank) return null;
    if (_bankReplied) return _verify(maxPolls);
    return _verify(1, onPending: PaymentNotice.bankPageFailed);
  }

  /// Durum yoklaması: reddedildiyse (yeniden denenebilir) yoklama durur, [PaymentPhase.rejected] açılır; süresi
  /// dolmuş red `BASARISIZ` gibi kapanır.
  Future<PaymentEnd?> _verify(int polls, {PaymentNotice? onPending}) async {
    _bankPage = null;
    _phase = PaymentPhase.verifying;
    notify();
    var state = PaymentState.pending;
    for (var i = 1; i <= polls; i++) {
      state = await _status() ?? PaymentState.pending;
      if (isDisposed) return null;
      if (!state.isWaiting) break;
      if (i < polls) await _wait(Duration(seconds: i));
      if (isDisposed) return null;
    }
    if (state.isRejected) return _rejected(state);
    if (state.isClosed) return const PaymentEnd(PaymentEndReason.expired);
    return switch (state.status) {
      PaymentStatus.completed => const PaymentEnd(PaymentEndReason.paid),
      PaymentStatus.refunded => const PaymentEnd(PaymentEndReason.refunded),
      _ => onPending == null ? const PaymentEnd(PaymentEndReason.pending) : _backToForm(onPending),
    };
  }

  PaymentEnd? _rejected(PaymentState s) {
    _rejection = s.rejection ?? PaymentRejection.other;
    _holdUntil = s.holdUntil;
    _phase = PaymentPhase.rejected;
    notify();
    return null;
  }

  /// "Başka kartla dene": form aynı kayıt için yeniden açılır (süre redle uzamaz; son an aynı kalır).
  void retry() {
    if (_phase != PaymentPhase.rejected) return;
    _rejection = null;
    _notice = null;
    _error = null;
    _phase = PaymentPhase.form;
    notify();
  }

  /// Sayaç sıfırlandı (redden sonra ekranda ya da formda beklenirken süre doldu): kayıt kapandı, yeniden kaydolunur.
  /// Ödeme sürerken (başlatma, banka, doğrulama) yok sayılır; sonucu sunucu verir.
  PaymentEnd? holdExpired() {
    if (_phase != PaymentPhase.rejected && _phase != PaymentPhase.form) return null;
    final left = holdLeft;
    if (left == null || left > Duration.zero) return null;
    return const PaymentEnd(PaymentEndReason.expired);
  }

  /// Ödeme süresi doldu (`baslat` 422): kayıt kapandı.
  static const expiredCode = 'kayit.rezervasyon_doldu';

  PaymentEnd? _backToForm(PaymentNotice notice) {
    _bankPage = null;
    _notice = notice;
    _phase = PaymentPhase.form;
    notify();
    return null;
  }

  /// Son `baslat` yanıtının `odemeId`'siyle sorulur (yeniden denemede yeni olabilir).
  Future<PaymentState?> _status() async {
    final id = _paymentId;
    if (id == null) return null;
    return (await _repo.status(id)).dataOrNull;
  }
}
