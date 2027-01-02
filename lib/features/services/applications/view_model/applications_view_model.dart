import 'dart:async';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/utils/formatters.dart' show trLower;
import '../../../../data/models/services/application.dart';
import '../../../../data/models/services/application_details.dart' show RefundRequest;
import '../../../../data/models/services/invoice.dart';
import '../../../../data/models/services/program_extras.dart';
import '../../../../data/models/services/registration_summary.dart';
import '../../../../data/repositories/application_repository.dart';
import '../../../../data/repositories/cart_repository.dart';
import '../../../../data/repositories/invoice_repository.dart';
import '../../../../data/services/cart_payment_launcher.dart';
import '../../payment/registration_payment.dart';

/// Başvurularım sekmeleri (site Başvurularım ve `utils/basvuru.ts` ile aynı). Her kayıt tek sekmede görünür:
/// - [active] Devam eden: kapanmamış ve yedekte olmayan kayıtlar.
/// - [reserve] Yedekte: bekleme listesindeki kayıtlar.
/// - [past] Geçmiş: tamamlanan ya da bırakılan kayıtlar.
/// - [incomplete] Tamamlanmayanlar: ödemesi tamamlanmayan başvurular (kayıt oluşmadı, ücret çekilmedi; iptal sayılmaz).
///   Yalnız böyle kayıt varken ya da bağlantıyla açılınca çizilir ([ApplicationsViewModel.tabs]).
/// - [cancelRefund] İptal ve iadeler: iptal edilen kayıtlar ve para iadesi açılan kayıtlar (ör. yönetim iadesi).
/// İptal talebi bekleyen kayıt geçerli ve yer tutar: kendi sekmesinde kalır, talep onaylanınca kayıt iptal olur ve
/// İptal ve iadeler'e düşer (proje kararı 0014).
enum ApplicationsTab {
  active('aktif'),
  reserve('yedek'),
  past('gecmis'),
  incomplete('tamamlanmayan'),
  cancelRefund('iptal-iade');

  const ApplicationsTab(this.query);

  /// Sitedeki sekme değeri (`/hesabim/basvurular?durum=`).
  final String query;

  /// Bağlantının açtığı sekme; bilinmeyen değer Devam eden'e düşer (site de öyle).
  static ApplicationsTab fromQuery(String? durum) => values.firstWhere((t) => t.query == durum, orElse: () => active);

  /// Kaydın sekmesi. [refunded]: kayda para iadesi açılmış; bekleyen iptal talebi kaydı yerinden oynatmaz.
  static ApplicationsTab of(Application a, {bool refunded = false}) {
    if (a.status == ApplicationStatus.cancelled || a.status == ApplicationStatus.rejected) return cancelRefund;
    if (refunded && !a.cancelRequestPending) return cancelRefund;
    return switch (a.status) {
      ApplicationStatus.waitlist => reserve,
      ApplicationStatus.attended || ApplicationStatus.left => past,
      ApplicationStatus.paymentIncomplete => incomplete,
      _ => active,
    };
  }
}

/// Kişi süzgeci (site gibi): herkes, kişinin kendisi ya da çocukları.
enum ApplicationsPerson { all, me, children }

/// H5 · Başvurularım: site gibi sekmeler (Devam eden · Yedekte · Geçmiş · varsa Tamamlanmayanlar · İptal ve iadeler),
/// hizmet türü ve kişi süzgeci, QR bilet aç-kapa, ödeme bekleyen kaydın ödemesi, onaylı iptal. Liste bir kez okunur, sekmeler istemcide
/// ayrılır; sekme sayıları süzgeçten sonradır.
class ApplicationsViewModel extends LoadableViewModel<List<Application>> {
  /// [initialTab]: bağlantının açtığı sekme (iptal / iade bildirimi İptal ve iadeler'i açar; bkz. [ApplicationsTab.fromQuery]).
  /// [readOnly] (çocuk oturumu): `kayitlarim` yalnız çocuğun kendi kayıtları, salt okunur; iptal, ödeme, teklif ve
  /// iade işlemleri veliye ait (teklif ve iade listeleri istenmez, kartlarda yalnız bilet QR'ı).
  ApplicationsViewModel(
    this._repo, {
    required PaymentLauncher payment,
    InvoiceRepository? invoices,
    Clock? now,
    ApplicationsTab initialTab = ApplicationsTab.active,
    this.readOnly = false,
  }) : _payment = payment,
       _invoiceRepo = invoices,
       _now = now ?? DateTime.now,
       _tab = initialTab;

  final bool readOnly;

  final ApplicationRepository _repo;
  final PaymentLauncher _payment;
  final InvoiceRepository? _invoiceRepo;
  final Clock _now;

  ApplicationsTab _tab;
  ApplicationsPerson _person = ApplicationsPerson.all;
  String? _category;
  String? _openTicketId;
  bool _ticketTouched = false;
  final Set<String> _busy = {};
  final Set<String> _paying = {};
  List<WaitlistOffer> _offers = const [];

  /// Kayda açılmış para iadeleri (`iade/taleplerim`), kayıt kimliğiyle.
  Map<String, RefundRequest> _refunds = const {};

  List<Invoice> _invoices = const [];

  /// Kaydın faturaları; kartın altında durumu ve PDF'i.
  List<Invoice> invoicesOf(Application a) => [for (final i in _invoices) if (i.registrationId == a.id) i];

  /// Açılınca üretilen (süreli) biletler; listede gelen bilet ([Application.ticket]) önceliklidir.
  final Map<String, ApplicationTicket> _tickets = {};
  final Set<String> _ticketLoading = {};

  ApplicationsTab get tab => _tab;
  ApplicationsPerson get person => _person;

  /// Seçili hizmet türü; null → tüm hizmetler.
  String? get category => _category;
  DateTime now() => _now();
  String? get openTicketId => _openTicketId;
  bool isBusy(String id) => _busy.contains(id);
  bool isPaying(String id) => _paying.contains(id);

  /// Kartta "Bileti göster" düğmesi: bilet listede geldi ya da açılınca üretilecek.
  bool hasTicket(Application a) => a.ticket != null || a.ticketOnDemand;

  ApplicationTicket? ticketOf(Application a) => a.ticket ?? _tickets[a.id];

  bool isTicketLoading(String id) => _ticketLoading.contains(id);

  /// Kayda açılmış para iadesi; yoksa null.
  RefundRequest? refundOf(Application a) => _refunds[a.id];

  ApplicationsTab tabOf(Application a) => ApplicationsTab.of(a, refunded: _refunds.containsKey(a.id));

  /// Bekleme listesinden açılan yer teklifleri: Devam eden ve Yedekte sekmelerinde (site gibi), süresi geçenler
  /// gösterilmez.
  List<WaitlistOffer> get offers => _tab != ApplicationsTab.active && _tab != ApplicationsTab.reserve
      ? const []
      : [for (final o in _offers) if (o.deadline.isAfter(_now())) o];

  List<Application> get _all => state.dataOrNull ?? const <Application>[];

  /// Kişi ve hizmet türü süzgecinden geçen kayıtlar (sekme sayıları bunlardan).
  List<Application> get _filtered => [
    for (final a in _all)
      if (_matchesPerson(a) && (_category == null || a.category == _category)) a,
  ];

  bool _matchesPerson(Application a) => switch (_person) {
    ApplicationsPerson.all => true,
    ApplicationsPerson.me => !a.forChild,
    ApplicationsPerson.children => a.forChild,
  };

  /// Çizilen sekmeler: Tamamlanmayanlar yalnız böyle başvuru varken ya da seçiliyken (bağlantı açtıysa).
  List<ApplicationsTab> get tabs => [
    for (final t in ApplicationsTab.values)
      if (t != ApplicationsTab.incomplete || _tab == t || _all.any((a) => tabOf(a) == t)) t,
  ];

  /// Sekme başına kayıt sayısı ("Devam eden · 3").
  Map<ApplicationsTab, int> get counts {
    final c = {for (final t in ApplicationsTab.values) t: 0};
    for (final a in _filtered) {
      final t = tabOf(a);
      c[t] = c[t]! + 1;
    }
    return c;
  }

  List<Application> get visible => [for (final a in _filtered) if (tabOf(a) == _tab) a];

  /// Hizmet türü seçenekleri: kayıtlardaki kategoriler, Türkçe alfabe sırasıyla.
  List<String> get categories => {for (final a in _all) ?a.category}.toList()..sort(_trCompare);

  /// Süzgeçler site gibi yalnız işe yarayınca görünür: en az iki hizmet türü / çocuk adına kayıt varsa.
  bool get showCategoryFilter => categories.length > 1;
  bool get showPersonFilter => _all.any((a) => a.forChild);

  @override
  Future<ApiResult<List<Application>>> fetch() => _repo.list();

  @override
  bool isEmpty(List<Application> data) => data.isEmpty;

  @override
  Future<void> load() async {
    if (readOnly) {
      await super.load();
      if (isDisposed) return;
      if (_category != null && !categories.contains(_category)) _category = null;
      _openFirstTicket();
      notify();
      return;
    }
    final offers = _repo.offers();
    final refunds = _repo.refundRequests();
    final invoices = _invoiceRepo?.invoices();
    await super.load();
    if (isDisposed) return;
    // Yan listeler (teklif, iade, fatura) alınamazsa ana liste yine görünür.
    _offers = (await offers).dataOrNull ?? const [];
    final r = (await refunds).dataOrNull;
    _invoices = (await invoices)?.dataOrNull ?? const [];
    if (isDisposed) return;
    if (r != null) _refunds = {for (final x in r) x.registrationId: x};
    if (_category != null && !categories.contains(_category)) _category = null;
    _openFirstTicket();
    notify();
  }

  void _openFirstTicket() {
    if (!_ticketTouched) _openTicketId = visible.where((a) => a.ticket != null).firstOrNull?.id;
  }

  /// Teklife yanıt ([accept] → kabul, değilse ret); ardından liste ve teklifler yenilenir. Hata döner (ör. süre
  /// doldu → `teklif.yanitlanamaz`).
  Future<AppException?> respondOffer(WaitlistOffer offer, {required bool accept}) async {
    if (_busy.contains(offer.id)) return null;
    _busy.add(offer.id);
    notify();
    final r = await _repo.respondOffer(offer.id, accept: accept);
    _busy.remove(offer.id);
    if (isDisposed) return null;
    await load();
    return switch (r) {
      Failure(:final error) => error,
      Success() => null,
    };
  }

  /// Sekme değişir; liste yeniden okunmaz (sekmeler aynı listeden ayrılır).
  void setTab(ApplicationsTab t) {
    if (t == _tab) return;
    _tab = t;
    _openFirstTicket();
    notify();
  }

  void setPerson(ApplicationsPerson p) {
    if (p == _person) return;
    _person = p;
    _openFirstTicket();
    notify();
  }

  /// [c]: hizmet türü; null → tüm hizmetler.
  void setCategory(String? c) {
    if (c == _category) return;
    _category = c;
    _openFirstTicket();
    notify();
  }

  /// Bileti aç/kapa. Bilet listede gelmiyorsa ([Application.ticketOnDemand]) ilk açılışta, süresi geçtiyse yeniden
  /// üretilir. Üretilemezse (ör. ödeme kesinleşmedi) hata döner, bilet kapalı kalır.
  Future<AppException?> toggleTicket(String id) async {
    _ticketTouched = true;
    if (_openTicketId == id) {
      _openTicketId = null;
      notify();
      return null;
    }
    final app = (state.dataOrNull ?? const <Application>[]).where((a) => a.id == id).firstOrNull;
    if (app != null && app.ticket == null && app.ticketOnDemand && !_isFresh(_tickets[id])) {
      if (_ticketLoading.contains(id)) return null;
      _ticketLoading.add(id);
      notify();
      final r = await _repo.ticket(id);
      if (isDisposed) return null;
      _ticketLoading.remove(id);
      switch (r) {
        case Failure(:final error):
          notify();
          return error;
        case Success(:final data):
          _tickets[id] = data;
      }
    }
    _openTicketId = id;
    notify();
    return null;
  }

  bool _isFresh(ApplicationTicket? t) => t != null && (t.validUntil == null || t.validUntil!.isAfter(_now()));

  /// Ödeme bekleyen kaydı öder (kart + 3D Secure ekranı). Kaydın durumu değiştiyse liste yenilenir (onaylandı,
  /// sonucu bekleniyor ya da ödeme süresi dolup iptal edildi). Aynı kayıt için ikinci dokunuş yok sayılır (null).
  /// [summary]: ödeme ekranının üstündeki kayıt özeti. [programId]: ödeme onay metinlerinin programı.
  Future<PaymentAttempt?> pay(String id, {String? title, RegistrationSummary? summary, String? programId}) async {
    if (_paying.contains(id) || _busy.contains(id)) return null;
    _paying.add(id);
    notify();
    final attempt = await payRegistration(_repo, _payment, id, title: title, summary: summary, programId: programId);
    if (isDisposed) return attempt;
    _paying.remove(id);
    final changed = switch (attempt.kind) {
      PaymentOutcome.success || PaymentOutcome.pending => true,
      PaymentOutcome.failed => attempt.closed,
      PaymentOutcome.cancelled => false,
    };
    if (changed) {
      await load();
    } else {
      notify();
    }
    return attempt;
  }

  /// İptalin sonuçları (`iptal-onizleme`); alınamazsa null (ekran düz onayı gösterir).
  Future<CancelPreview?> cancelPreview(String id) async => (await _repo.cancelPreview(id)).dataOrNull;

  /// POST /applications/{id}/cancel. null → başarılı, aksi halde hata.
  Future<AppException?> cancel(String id) async {
    if (_busy.contains(id) || _paying.contains(id)) return null;
    _busy.add(id);
    notify();
    final r = await _repo.cancel(id);
    if (isDisposed) return null;
    _busy.remove(id);
    switch (r) {
      case Failure(:final error):
        notify();
        return error;
      case Success(:final data):
        final all = state.dataOrNull ?? const <Application>[];
        final updated = [
          for (final a in all)
            a.id == id ? a.copyWith(status: data.status, couponAmount: data.couponAmount ?? a.couponAmount, canCancel: false, ticket: null) : a,
        ];
        if (_openTicketId == id) _openTicketId = null;
        _tickets.remove(id);
        state = isEmpty(updated) ? const ViewEmpty() : ViewSuccess(updated);
        return null;
    }
  }

  /// Ödemeli kaydın iptal talebi (proje kararı 0014): açıklama ve isteğe bağlı belge; kayıt onaya kadar geçerli kalır.
  /// Başarıda liste yenilenir (kartta "inceleniyor" notu ve "Talebi geri çek").
  Future<AppException?> requestCancel(Application app, {String? note, ({String path, String name})? document}) =>
      _busyCall(app.id, () => _repo.requestCancel(app.id, note: note, document: document, childId: app.childId));

  /// Bekleyen iptal talebini geri çeker; kayıt değişmez.
  Future<AppException?> withdrawCancelRequest(String id) => _busyCall(id, () => _repo.withdrawCancelRequest(id));

  Future<AppException?> _busyCall(String id, Future<ApiResult<Object?>> Function() call) async {
    if (_busy.contains(id) || _paying.contains(id)) return null;
    _busy.add(id);
    notify();
    final r = await call();
    if (isDisposed) return null;
    _busy.remove(id);
    if (r case Failure(:final error)) {
      notify();
      return error;
    }
    await load();
    return null;
  }
}

/// Türkçe alfabe sırası (ç ğ ı ö ş ü yerinde; site `localeCompare('tr-TR')` gibi).
int _trCompare(String a, String b) {
  const alphabet = 'abcçdefgğhıijklmnoöprsştuüvyz';
  final x = trLower(a), y = trLower(b);
  for (var i = 0; i < x.length && i < y.length; i++) {
    final cx = alphabet.indexOf(x[i]), cy = alphabet.indexOf(y[i]);
    final c = cx < 0 || cy < 0 ? x.codeUnitAt(i).compareTo(y.codeUnitAt(i)) : cx.compareTo(cy);
    if (c != 0) return c;
  }
  return x.length.compareTo(y.length);
}
