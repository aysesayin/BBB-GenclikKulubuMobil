import 'dart:async';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/services/application.dart';
import '../../../../data/models/services/program_extras.dart';
import '../../../../data/repositories/application_repository.dart';
import '../../../../data/repositories/cart_repository.dart';
import '../../../../data/services/cart_payment_launcher.dart';
import '../../payment/registration_payment.dart';

enum ApplicationsTab {
  active,
  past;

  /// Sitedeki Başvurularım sekmesi (`/hesabim/basvurular?durum=`): `gecmis` ve `iptal-iade` (iptal ve iade bildirimleri)
  /// Geçmiş'tir; `aktif`, `yedek` ve bilinmeyen değer Aktif'e düşer (site de geçersiz değerde Devam eden'i açar).
  static ApplicationsTab fromQuery(String? durum) => switch (durum) {
    'gecmis' || 'iptal-iade' => past,
    _ => active,
  };
}

/// H5 · Başvurularım: Aktif / Geçmiş filtresi, QR bilet aç-kapa, ödeme bekleyen kaydın ödemesi, onaylı iptal.
class ApplicationsViewModel extends LoadableViewModel<List<Application>> {
  /// [initialTab]: bağlantının açtığı sekme (iptal / iade bildirimi Geçmiş'i açar; bkz. [ApplicationsTab.fromQuery]).
  ApplicationsViewModel(this._repo, {required PaymentLauncher payment, Clock? now, ApplicationsTab initialTab = ApplicationsTab.active})
    : _payment = payment,
      _now = now ?? DateTime.now,
      _tab = initialTab;

  final ApplicationRepository _repo;
  final PaymentLauncher _payment;
  final Clock _now;

  ApplicationsTab _tab;
  String? _openTicketId;
  bool _ticketTouched = false;
  final Set<String> _busy = {};
  final Set<String> _paying = {};
  int? _activeCount;
  List<WaitlistOffer> _offers = const [];

  /// Açılınca üretilen (süreli) biletler; listede gelen bilet ([Application.ticket]) önceliklidir.
  final Map<String, ApplicationTicket> _tickets = {};
  final Set<String> _ticketLoading = {};

  ApplicationsTab get tab => _tab;
  DateTime now() => _now();
  String? get openTicketId => _openTicketId;
  bool isBusy(String id) => _busy.contains(id);
  bool isPaying(String id) => _paying.contains(id);

  /// Kartta "Bileti göster" düğmesi: bilet listede geldi ya da açılınca üretilecek.
  bool hasTicket(Application a) => a.ticket != null || a.ticketOnDemand;

  ApplicationTicket? ticketOf(Application a) => a.ticket ?? _tickets[a.id];

  bool isTicketLoading(String id) => _ticketLoading.contains(id);

  /// Bekleme listesinden açılan yer teklifleri: yalnız "Aktif" sekmesinde, süresi geçenler gösterilmez.
  List<WaitlistOffer> get offers =>
      _tab != ApplicationsTab.active ? const [] : [for (final o in _offers) if (o.deadline.isAfter(_now())) o];

  /// "Aktif · 3" — geçmiş sekmesindeyken son bilinen değer.
  int get activeCount => _activeCount ?? 0;

  List<Application> get visible {
    final all = state.dataOrNull ?? const <Application>[];
    return [for (final a in all) if (a.isActive == (_tab == ApplicationsTab.active)) a];
  }

  @override
  Future<ApiResult<List<Application>>> fetch() => _repo.list(status: _tab.name);

  @override
  bool isEmpty(List<Application> data) => !data.any((a) => a.isActive == (_tab == ApplicationsTab.active));

  @override
  Future<void> load() async {
    final offers = _tab == ApplicationsTab.active ? _repo.offers() : null;
    await super.load();
    if (isDisposed) return;
    if (offers != null) _offers = (await offers).dataOrNull ?? const [];
    if (isDisposed) return;
    final all = state.dataOrNull;
    if (all != null && _tab == ApplicationsTab.active) _activeCount = all.where((a) => a.isActive).length;
    if (_tab == ApplicationsTab.active && state is ViewEmpty) _activeCount = 0;
    // Geçmiş sekmesiyle açıldıysa "Aktif · N" sayısı ayrıca okunur (liste sekmeye göre süzülerek gelir).
    if (_activeCount == null && _tab != ApplicationsTab.active) unawaited(_countActive());
    if (!_ticketTouched) _openTicketId = visible.where((a) => a.ticket != null).firstOrNull?.id;
    notify();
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

  Future<void> _countActive() async {
    final r = await _repo.list(status: ApplicationsTab.active.name);
    if (isDisposed || _activeCount != null) return;
    final all = r.dataOrNull;
    if (all == null) return;
    _activeCount = all.where((a) => a.isActive).length;
    notify();
  }

  Future<void> setTab(ApplicationsTab t) async {
    if (t == _tab) return;
    _tab = t;
    await load();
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
  /// sonucu bekleniyor ya da banka reddiyle iptal edildi). Aynı kayıt için ikinci dokunuş yok sayılır (null).
  Future<PaymentAttempt?> pay(String id, {String? title}) async {
    if (_paying.contains(id) || _busy.contains(id)) return null;
    _paying.add(id);
    notify();
    final attempt = await payRegistration(_repo, _payment, id, title: title);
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

  /// Ödeme son tarihine kalan saat (yukarı yuvarlanır); geçtiyse 0.
  int? hoursLeft(Application a) {
    final due = a.paymentDueAt;
    if (due == null) return null;
    final m = due.difference(_now()).inMinutes;
    return m <= 0 ? 0 : (m / 60).ceil();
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
        _activeCount = updated.where((a) => a.isActive).length;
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
