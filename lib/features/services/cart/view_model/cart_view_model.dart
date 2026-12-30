import 'dart:math' as math;

import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/services/benefits.dart';
import '../../../../data/models/services/cart.dart';
import '../../../../data/models/services/payment.dart';
import '../../../../data/repositories/cart_repository.dart';
import '../../../../data/services/cart_payment_launcher.dart';
import 'cart_data.dart';

export 'cart_data.dart';

enum HoldPhase { none, active, low, expired }

/// H3 · Satın al (tek kayıt): 5 dk rezerv sayacı (sunucu saatine göre), indirim/kupon, toplamlar, ödeme.
class CartViewModel extends LoadableViewModel<CartData> {
  CartViewModel(
    this._repo, {
    required PaymentLauncher payment,
    Clock? now,
    this.lowThreshold = const Duration(seconds: 60),
    this.autoDiscounts = false,
  }) : _payment = payment,
       _now = now ?? DateTime.now;

  final CartRepository _repo;
  final PaymentLauncher _payment;
  final Clock _now;
  final Duration lowThreshold;

  /// Canlı sistem: onaylı indirim hakkı ödeme başlatılırken sunucuda otomatik uygulanır (web ile aynı). İndirim
  /// seçtirilmez, yerelde düşülmez (yanlış tutar gösterilmesin); hak sahibine yalnız bilgi notu çıkar.
  final bool autoDiscounts;

  String? _discountId;
  bool _discountTouched = false;

  /// "Bakiyemi kullan": işaretli gelir (site ile aynı), kişi kaldırabilir.
  bool _useBalance = true;
  bool _expired = false;
  bool _paying = false;

  /// Ödemeye bir kez geçildi: `onayla` hata dönse bile sunucuda geçmiş olabilir (sonraki adım düştüyse); ayrılan yer
  /// kayda dönmüş olabileceği için çıkışta bırakılmaz, bırakılmayan yer sunucuda süresi dolunca boşalır.
  bool _checkoutStarted = false;
  bool _released = false;
  String? _idempotencyKey;

  /// Önizlemesi geçerli kupon kodu ve indirimi (onaylamada `kuponKodu` olarak gider).
  String? _couponCode;
  num _couponCodeDiscount = 0;
  CouponCheck? _couponCheck;
  bool _checkingCoupon = false;

  /// Kendiliğinden uygulanacak indirimler (`indirim/onizleme`, kalem başına; personel indirimi dahil). Yalnız
  /// [autoDiscounts] açıkken istenir; alınamazsa (çocuk oturumunda 403) ya da boşsa satır çizilmez.
  List<DiscountLine> _previewLines = const [];
  int _previewSeq = 0;

  Cart? get cart => state.dataOrNull?.cart;
  List<EligibleDiscount> get discounts => state.dataOrNull?.discounts ?? const [];
  CouponWallet get wallet => state.dataOrNull?.wallet ?? const CouponWallet();
  DateTime? get deadline => state.dataOrNull?.snapshot.deadline;
  bool get expired => _expired;
  bool get paying => _paying;
  String? get discountId => _discountId;
  bool get useBalance => _useBalance;
  String? get couponCode => _couponCode;

  /// Uygulanan kuponun bu kayıtta kullanılmayan kısmı (yoksa 0) ve kurumdaki bakiyeye geçip geçmeyeceği.
  num get couponLeftover => _couponCheck?.leftover ?? 0;
  bool get couponLeftoverToBalance => _couponCheck?.leftoverToBalance ?? false;
  DateTime now() => _now();

  @override
  Future<ApiResult<CartData>> fetch() async {
    final results = await Future.wait<Object>([_repo.cart(), _repo.discounts(), _repo.coupons()]);
    final cart = results[0] as ApiResult<CartSnapshot>;
    final discounts = (results[1] as ApiResult<List<EligibleDiscount>>).dataOrNull ?? const <EligibleDiscount>[];
    final wallet = (results[2] as ApiResult<CouponWallet>).dataOrNull ?? const CouponWallet();
    return cart.map((s) => CartData(snapshot: s, discounts: discounts, wallet: wallet));
  }

  @override
  bool isEmpty(CartData data) => data.cart.items.isEmpty && !_expired;

  @override
  Future<void> load() async {
    await super.load();
    final data = state.dataOrNull;
    if (data == null || isDisposed) return;
    if (autoDiscounts) {
      _discountId = null;
    } else if (!_discountTouched || !data.discounts.any((d) => d.id == _discountId && d.usable)) {
      _discountId = data.discounts.where((d) => d.usable).firstOrNull?.id;
    }
    checkExpiry();
    notify();
    if (autoDiscounts) await _loadDiscountPreview(data.cart.items);
  }

  /// Ücretli, yeri tutulmuş her kalem için ayrı döküm (veli eşliğinde velinin kalemi velinin kendisi için); satırlar
  /// koda göre toplanır. Yanıt gelmeden ödeme engellenmez: kesin tutar ödeme başlatılırken sunucudan gelir.
  Future<void> _loadDiscountPreview(List<CartItem> items) async {
    final seq = ++_previewSeq;
    final paid = [for (final i in items) if (!i.waitlist && i.price > 0 && i.itemId.isNotEmpty) i];
    if (paid.isEmpty) {
      _previewLines = const [];
      return;
    }
    final results = await Future.wait([
      for (final i in paid) _repo.discountPreview(programId: i.itemId, amount: i.price, childId: i.childId),
    ]);
    if (isDisposed || seq != _previewSeq) return;
    // Bir kalemin dökümü alınamadıysa hiçbiri gösterilmez: eksik döküm toplamı yanlış gösterirdi.
    final lines = results.every((r) => r is Success)
        ? DiscountPreview.mergeLines([for (final r in results) r.dataOrNull ?? DiscountPreview.none])
        : const <DiscountLine>[];
    if (lines.isEmpty && _previewLines.isEmpty) return;
    _previewLines = lines;
    _idempotencyKey = null;
    notify();
  }

  List<DiscountLine> get discountLines => _expired ? const [] : _previewLines;

  /// [discountLines] toplamı: ödenecekten düşülür (sunucudaki sıra: indirim, kupon kodu, bakiye).
  num get previewDiscount => _round(discountLines.fold<num>(0, (t, l) => t + l.amount));

  // ---- Rezerv sayacı ----
  Duration get remaining {
    final d = deadline;
    if (d == null) return Duration.zero;
    final left = d.difference(_now());
    return left.isNegative ? Duration.zero : left;
  }

  HoldPhase get phase {
    if (_expired) return HoldPhase.expired;
    if (deadline == null) return HoldPhase.none;
    final left = remaining;
    if (left == Duration.zero) return _paying ? HoldPhase.low : HoldPhase.expired; // onay sürerken sunucu karar verir
    return left <= lowThreshold ? HoldPhase.low : HoldPhase.active;
  }

  /// Halka için 0–1 (tam süre = sunucunun bildirdiği rezerv dakikası).
  double get holdProgress {
    final total = Duration(minutes: cart?.holdMinutes ?? 5).inMilliseconds;
    return total == 0 ? 0 : (remaining.inMilliseconds / total).clamp(0.0, 1.0);
  }

  /// Sayaç tıklarında ve uygulama öne geldiğinde çağrılır; süre bittiyse yalnız ekran "süre doldu"ya geçer. Yeri sunucu
  /// dakikalık temizlikte bırakır (onay sürerken gelen silme kaydı bozar, yeri başkasına verirdi); ödemede dokunulmaz.
  void checkExpiry() {
    final d = deadline;
    if (_paying || _expired || d == null || _now().isBefore(d)) return;
    _expired = true;
    final data = state.dataOrNull;
    if (data != null) {
      state = ViewSuccess(data.withSnapshot(CartSnapshot(cart: data.cart.copyWith(items: const []), deadline: d)));
    } else {
      notify();
    }
  }

  /// Arka plandan dönüşte sunucu süresiyle yeniden eşitle.
  Future<void> resync() async {
    if (_expired || state.dataOrNull == null) return;
    checkExpiry();
    if (_expired) return;
    final r = await _repo.cart();
    final current = state.dataOrNull;
    if (isDisposed || _expired || current == null) return;
    if (r case Success(:final data) when data.cart.items.isNotEmpty) {
      state = ViewSuccess(current.withSnapshot(data));
    }
    checkExpiry();
  }

  // ---- İndirim / kupon ----
  void selectDiscount(String? id) {
    if (autoDiscounts) return;
    if (id != null && !discounts.any((d) => d.id == id && d.usable)) return;
    _discountTouched = true;
    _discountId = id;
    notify();
  }

  void setUseBalance({required bool value}) {
    if (_paying || value == _useBalance) return;
    _useBalance = value;
    _idempotencyKey = null; // gövde değişti (`bakiyeKullan`)
    notify();
  }

  /// Kupon kodunu önizler (`kupon/dogrula`; kupon harcanmaz). Geçerliyse kod onaylamada gönderilir ve indirim
  /// toplamda görünür. Geçersizse [CouponProblem.invalid] (sunucunun sebebiyle; yoksa ekranda kupon uyarısı); istek
  /// başka bir hatayla düştüyse (çocuk profili 403, ağ …) [CouponProblem.error]: ekran ortak hata metnini gösterir.
  /// Sunucunun kodu uyguladığı kalemle sorulur (eşlikte velininki): kategori/kurum kuponu programsız geçmez.
  Future<CouponProblem?> applyCouponCode(String code) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty || _checkingCoupon) return null;
    _checkingCoupon = true;
    notify();
    final item = cart?.couponItem;
    final program = item?.itemId ?? '';
    final r = await _repo.verifyCoupon(
      trimmed,
      amount: item?.price ?? subtotal,
      programId: program.isEmpty ? null : program,
      childId: item?.childId,
    );
    _checkingCoupon = false;
    if (isDisposed) return null;
    CouponProblem? problem;
    switch (r) {
      case Success(:final data) when data.valid:
        _couponCode = trimmed;
        _couponCodeDiscount = data.discount;
        _couponCheck = data;
        _idempotencyKey = null; // farklı gövdeyle aynı anahtar sunucuda `idempotency.farkli_istek` verir
      case Success(data: CouponCheck(:final message)):
        problem = CouponProblem.invalid(message);
      case Failure(:final error) when isInvalidCouponError(error):
        final m = error.serverMessage?.trim();
        problem = CouponProblem.invalid(m == null || m.isEmpty ? null : m);
      case Failure(:final error):
        problem = CouponProblem.error(error);
    }
    notify();
    return problem;
  }

  /// Sunucunun "kupon geçersiz" kodları (`BakiyeController`/`KuponYonetimController`: `kupon.gecersiz`,
  /// `kupon.kullanilmis`). `kupon/dogrula` geçersiz kuponu 200 `{gecerli:false, mesaj}` ile verir; 400 de gelirse
  /// (kodsuz gövde doğrulaması dahil) kupon metniyle gösterilir. Öteki hatalar ortak hata metnine gider.
  static const invalidCouponCodes = {'kupon.gecersiz', 'kupon.kullanilmis'};

  static bool isInvalidCouponError(AppException e) =>
      invalidCouponCodes.contains(e.code) || (e is ValidationException && (e.code?.startsWith('kupon.') ?? true));

  void removeCouponCode() {
    if (_couponCode == null) return;
    _couponCode = null;
    _couponCodeDiscount = 0;
    _couponCheck = null;
    _idempotencyKey = null;
    notify();
  }

  num get subtotal => cart?.subtotal ?? 0;

  int get discountRate => autoDiscounts ? 0 : discounts.where((d) => d.id == _discountId).firstOrNull?.rate ?? 0;

  /// [autoDiscounts] açıkken ödemede uygulanabilecek hakların adları (bilgi notu); hak yoksa null.
  String? get autoDiscountNames {
    if (!autoDiscounts) return null;
    final names = [for (final d in discounts) if (d.usable && d.name.isNotEmpty) d.name];
    return names.isEmpty ? null : names.join(', ');
  }

  num get discountAmount => _round(subtotal * discountRate / 100);

  /// Kupon kodu indirimi: önizlemedeki tutar, ödenecekten fazla olamaz (sunucu da tam fiyatı aşmaz).
  num get couponCodeAmount => _couponCode == null ? 0 : _round(math.max(0, math.min(_couponCodeDiscount, _afterDiscounts)));

  /// İndirim ve kupondan sonra kalan: bakiye bunu karşılar (sunucudaki sıra: indirim, kupon, bakiye).
  num get _beforeBalance => _round(math.max(0, _afterDiscounts - couponCodeAmount));

  /// "Bakiyemi kullan" çizilir mi: kullanılabilir bakiye ve ödenecek tutar varsa. Yedek listede ve belge incelemesinde
  /// kayıt anında ödeme yoktur, sunucu bakiyeyi kullanmaz: kutu çizilmez, `bakiyeKullan: false` gider.
  bool get balanceOffered =>
      wallet.balance > 0 && _beforeBalance > 0 && !hasWaitlist && !documentReview;

  /// Bu kayıtta bakiyeden karşılanacak tutar.
  num get balanceAmount => balanceOffered && _useBalance ? _round(math.min(wallet.balance, _beforeBalance)) : 0;

  /// Tutarın tamamı bakiyeden: kart ekranı açılmaz.
  bool get balanceCovers => balanceAmount > 0 && total == 0;

  /// Ödenecek tutar yok ve bakiye de kullanılmıyor (ücretsiz program ya da tamamı indirimle): ekran ödemeden söz etmez.
  bool get noPayment => (cart?.items.isNotEmpty ?? false) && total == 0 && balanceAmount == 0;

  num get total => _round(_beforeBalance - balanceAmount);

  num get _afterDiscounts => subtotal - discountAmount - previewDiscount;

  static num _round(num v) => (v * 100).round() / 100;

  // ---- Bekleme listesi (yer tutulamayan kalem) ----
  bool get hasWaitlist => cart?.items.any((i) => i.waitlist) ?? false;

  /// Sepetteki her kalem bekleme listesine gidecek: ödeme yok, sayaç yok.
  bool get allWaitlist => (cart?.items.isNotEmpty ?? false) && cart!.items.every((i) => i.waitlist);

  /// Belge yüklenen kayıt: ödeme şimdi alınmaz, düğme "Başvuruyu gönder" (site `belgeIncelenecek`). Sepet yanıtında belge
  /// bilgisi olmadığından yer tutmadaki yüklemeden bilinir; sonuç ekranı sunucunun onay yanıtına bakar.
  bool get documentReview => cart?.items.any((i) => i.documentReview) ?? false;

  /// Bekleme listesine yazılma onayı eksik: kullanıcı onaylayana kadar onay düğmesi kapalı.
  bool get needsWaitlistConsent => cart?.items.any((i) => i.waitlist && !i.waitlistConsent) ?? false;

  bool get waitlistConsent => !needsWaitlistConsent && hasWaitlist;

  void setWaitlistConsent({required bool value}) {
    final data = state.dataOrNull;
    if (data == null) return;
    for (final i in data.cart.items.where((i) => i.waitlist)) {
      _repo.setWaitlistConsent(i.id, value: value);
    }
    final items = [for (final i in data.cart.items) i.waitlist ? i.copyWith(waitlistConsent: value) : i];
    state = ViewSuccess(data.withSnapshot(CartSnapshot(cart: data.cart.copyWith(items: items), deadline: data.snapshot.deadline)));
  }

  bool get canPay => !_expired && !_paying && (cart?.items.isNotEmpty ?? false) && !needsWaitlistConsent;

  /// Ödemeye geçmeden ekrandan çıkılırsa ayrılan yer bırakılır: satın alma tek tek yapılır, yer boşta beklemez.
  /// Ödemeye geçildiyse (sürüyor ya da bitti) dokunulmaz; süre dolduysa da (süresi dolan yeri sunucu boşaltır).
  void releaseOnLeave() {
    if (_released || _paying || _checkoutStarted || _expired) return;
    if (cart?.items.isEmpty ?? true) return;
    _released = true;
    _repo.clear();
  }

  // ---- Ödeme ----
  Future<CheckoutOutcome> checkout() async {
    if (!canPay) return const CheckoutOutcome(PaymentOutcome.failed);
    _paying = true;
    _checkoutStarted = true;
    notify();
    final key = _idempotencyKey ??= 'chk-${_now().microsecondsSinceEpoch}';
    final r = await _repo.checkout(discountId: _discountId, useCoupon: balanceAmount > 0, idempotencyKey: key, couponCode: _couponCode);
    if (isDisposed) return const CheckoutOutcome(PaymentOutcome.failed);
    final outcome = switch (r) {
      Failure(:final error) => CheckoutOutcome(PaymentOutcome.failed, error: error),
      Success(:final data) when data.status == CheckoutStatus.paid => CheckoutOutcome.done(data),
      Success(:final data) when data.status == CheckoutStatus.pending3ds => await _pay(data),
      Success(:final data) => CheckoutOutcome.paymentNotStarted(data),
    };
    if (isDisposed) return outcome;
    if (outcome.kind != PaymentOutcome.failed || outcome.confirmed) _idempotencyKey = null;
    _paying = false;
    notify();
    return outcome;
  }

  /// Onay geçti, kart gerekli: ödeme ekranı (tutar sunucudan; mock'ta sepet toplamı). Birden çok kayıt kart bekliyorsa
  /// (veli eşliği: velinin kendi kaydı da ücretli) her biri sırayla ödenir; biri ödenmezse kalanı Başvurularım'dadır.
  Future<CheckoutOutcome> _pay(CheckoutResult data) async {
    final items = cart?.items ?? const <CartItem>[];
    final titles = {for (final i in items) i.title};
    // Tek programlı sepette bellidir; değilse ödeme servisi kayıttan bulur.
    final programs = {for (final i in items) i.itemId};
    final ids = [data.orderId, ...data.moreOrderIds];
    // Sepet toplamı yalnız tek ödemede tutardır; öteki kayıtların tutarını ödeme ekranı sunucudan okur.
    final fromCart = data.amount == null && ids.length == 1;
    final summary = paymentSummary(items, steps: ids.length);
    for (var i = 0; i < ids.length; i++) {
      final r = await _payment.pay(
        PaymentRequest(
          registrationId: ids[i],
          amount: i > 0 ? null : (fromCart ? total : data.amount),
          balanceDeduction: i > 0 ? 0 : (fromCart ? balanceAmount : data.balanceDeduction),
          title: titles.length == 1 ? titles.single : null,
          step: i + 1,
          steps: ids.length,
          summary: summary,
          programId: programs.length == 1 ? programs.single : null,
        ),
      );
      if (r.outcome != PaymentOutcome.success) {
        // Kardeş indiriminde sunucunun gerekçesi hangi kaydın önce ödeneceğini zaten yazar; veli eşliği uyarısı eklenmez.
        final unpaidLeft = ids.length > 1 && !r.closed && !r.siblingFirst;
        return CheckoutOutcome(r.outcome, message: r.message, confirmed: true, unpaidLeft: unpaidLeft);
      }
    }
    return CheckoutOutcome.done(data);
  }

  /// Ödeme ekranının üstündeki özet: ödenecek tek kalem belliyse o kalem (program, tesis, tarih, kimin için). Veli
  /// eşliğinde iki kayıt ayrı ödenirken hangisinin önce geldiği bilinmez: ortak özet (program, tesis, tarih), kişisiz.
  static RegistrationSummary? paymentSummary(List<CartItem> items, {required int steps}) {
    final paid = items.where((i) => i.price > 0).toList();
    final single = items.length == 1 ? items.single : steps == 1 && paid.length == 1 ? paid.single : null;
    if (single != null) {
      return _summaryOf(
        single,
        participant: single.participantName,
        forChild: !single.forSelf,
        forParent: single.escort == Escort.parent,
      );
    }
    final first = items.firstOrNull;
    if (first == null || items.any((i) => i.title != first.title)) return null;
    return _summaryOf(first);
  }

  /// Dönemlik kayıtta (bitiş başka gün) dönem tarihleri, tek günlük girişte seansın tarihi ve saati.
  static RegistrationSummary _summaryOf(CartItem i, {String participant = '', bool forChild = false, bool forParent = false}) {
    final start = i.start, end = i.end;
    final term = start != null && end != null && !_sameDay(start, end);
    return RegistrationSummary(
      title: i.title,
      place: i.facilityName,
      participant: participant,
      forChild: forChild,
      forParent: forParent,
      startsOn: term ? start : null,
      endsOn: term ? end : null,
      sessionName: i.groupName,
      slotStart: term ? null : start,
    );
  }

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
}
