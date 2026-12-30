import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/router/routes.dart';
import '../../../../data/models/services/application.dart';
import '../../../../data/models/services/registration_summary.dart';
import '../../../../data/repositories/application_repository.dart';
import '../../../../data/repositories/cart_repository.dart' show Clock;
import '../../../../data/services/cart_payment_launcher.dart';
import '../../applications/view_model/applications_view_model.dart' show ApplicationsTab;
import '../../payment/registration_payment.dart';

/// Şeritteki süreli iş: ödeme bekleyen başvuru ya da bekleme listesinden yer teklifi (web `SureliIs`).
@immutable
class PendingTask {
  const PendingTask.payment(Application this.application) : offer = null;

  const PendingTask.offer(WaitlistOffer this.offer) : application = null;

  final Application? application;
  final WaitlistOffer? offer;

  bool get isPayment => application != null;

  /// Ödeme ve teklif kimlikleri çakışmasın diye türle birlikte.
  String get key => isPayment ? 'odeme:${application!.id}' : 'teklif:${offer!.id}';

  String get title => application?.title ?? offer!.title;

  /// Ödemede ayrılan yerin düşeceği an, teklifte son yanıt zamanı.
  DateTime get deadline => application?.paymentDueAt ?? offer!.deadline;
}

/// Süreli işler şeridi (web `YapilacakSeridi`): ödemesi alınmamış başvurular (ayrılan yerin süresi sürüyor) ve
/// bekleme listesinden açılan yer teklifleri. Kabuk ([PendingPaymentHost]) her sekmenin üstünde gösterir.
///
/// - Ödeme: `pendingPayment` + [Application.paymentDueAt] gelecekte (web `odemeBekleyenler`). Teklif: son yanıt
///   zamanı gelecekte. İkisi tek listede, bitişi en yakın önce (web `sureliler`).
/// - Süre saniyede bir akar; dolan iş şeritten kendiliğinden düşer. Kapatma yok. Kırmızı uyarı yalnız ödemede.
/// - Yenileme: oturum açılınca; sayfa değişince en sık 30 sn'de bir, ödeme / başvuru akışından ve Başvurularım'dan
///   dönüşte hemen ([onLocation]); uygulama öne gelince ([onResume]).
class PendingPaymentsViewModel extends BaseViewModel {
  PendingPaymentsViewModel(
    this._repo, {
    required PaymentLauncher payment,
    required Listenable session,
    required bool Function() signedIn,
    Clock? now,
    bool ticking = true,
  }) : _payment = payment,
       _session = session,
       _signedIn = signedIn,
       _now = now ?? DateTime.now,
       _ticking = ticking;

  final ApplicationRepository _repo;
  final PaymentLauncher _payment;
  final Listenable _session;
  final bool Function() _signedIn;
  final Clock _now;
  final bool _ticking;

  /// Bitişe bu kadar kala şerit kırmızıya döner (web `ACIL_ESIGI_SANIYE`).
  static const urgentThreshold = Duration(minutes: 2);

  /// Sayfa değişiminde en sık yenileme aralığı (web `YENILEME_ARALIGI_MS`).
  static const refreshInterval = Duration(seconds: 30);

  /// Ayrılan yerin varsayılan süresi (panel › Kayıt ayarları, sepet rezervasyonu 15 dk). Süre çizgisinin tamamı bu ya
  /// da kaydın ilk görüldüğü andaki kalan süre, hangisi uzunsa.
  static const defaultWindow = Duration(minutes: 15);

  /// Şeridin çizilmediği yerler: Başvurularım (kayıtlar zaten orada). Ödeme ve başvuru akışları kabuğun üstünde tam
  /// ekran açılır, şerit görünmez.
  static bool hiddenOn(String? location) => location != null && location.startsWith(Routes.applications);

  /// Buradan dönünce veri beklemeden yenilenir: ödeme / başvuru akışları ve Başvurularım (iptal, ödeme).
  static const _flowPrefixes = [Routes.applications, Routes.payment, Routes.purchase, '/basvuru/', '/seans/', '/etkinlik/'];

  List<Application> _all = const [];
  List<WaitlistOffer> _offers = const [];
  final Map<String, Duration> _windows = {};
  final Set<String> _paying = {};
  DateTime? _loadedAt;
  Future<void>? _loading;
  Timer? _ticker;
  bool _started = false;

  /// Süresi süren işler (ödeme bekleyen kayıtlar ve yer teklifleri); bitişi en yakın önce.
  List<PendingTask> get tasks {
    final now = _now();
    return [
      for (final a in _all)
        if (a.status == ApplicationStatus.pendingPayment && a.paymentDueAt != null && a.paymentDueAt!.isAfter(now))
          PendingTask.payment(a),
      for (final o in _offers)
        if (o.deadline.isAfter(now)) PendingTask.offer(o),
    ]..sort((a, b) => a.deadline.compareTo(b.deadline));
  }

  /// Şeritte öne çıkan iş (bitişi en yakın); yoksa null (şerit yok).
  PendingTask? get first => tasks.firstOrNull;

  int get count => tasks.length;

  /// Hepsi ödeme mi ("2 ÖDEME BEKLİYOR"); değilse "2 SÜRELİ İŞİN VAR".
  bool get onlyPayments => tasks.every((t) => t.isPayment);

  /// [key]'li iş hâlâ sürüyorsa o; ödendi, yanıtlandı ya da süresi dolduysa null.
  PendingTask? task(String key) => tasks.where((t) => t.key == key).firstOrNull;

  bool isPaying(String applicationId) => _paying.contains(applicationId);

  Duration remaining(PendingTask t) {
    final left = t.deadline.difference(_now());
    return left.isNegative ? Duration.zero : left;
  }

  /// Son 2 dakikası kalan ödeme (teklifte kırmızı uyarı yok, web gibi).
  bool isUrgent(PendingTask t) => t.isPayment && remaining(t) <= urgentThreshold;

  /// Kalan sürenin payı (1 → dolu, 0 → bitti): süre çizgisi.
  double progress(PendingTask t) {
    final window = _windows[t.key] ?? defaultWindow;
    if (window.inMilliseconds <= 0) return 0;
    return (remaining(t).inMilliseconds / window.inMilliseconds).clamp(0.0, 1.0);
  }

  /// Kabuk açılınca bir kez: oturum değişimini dinler, oturum açıksa yükler.
  void start() {
    if (_started) return;
    _started = true;
    _session.addListener(_onSession);
    _onSession();
  }

  void _onSession() {
    if (!_signedIn()) {
      _all = const [];
      _offers = const [];
      _windows.clear();
      _loadedAt = null;
      _syncTicker();
      notify();
      return;
    }
    if (_loadedAt == null) unawaited(refresh(force: true));
  }

  /// Ödeme bekleyen kayıtları ve yer tekliflerini okur. [force] yoksa son okumadan [refreshInterval] geçmediyse
  /// istek atılmaz. Biri okunamazsa onun eldeki listesi kalır (şerit hata göstermez).
  Future<void> refresh({bool force = false}) {
    if (!_signedIn()) return Future.value();
    final last = _loadedAt;
    if (!force && last != null && _now().difference(last) < refreshInterval) return Future.value();
    return _loading ??= _load().whenComplete(() => _loading = null);
  }

  Future<void> _load() async {
    final list = _repo.list(status: ApplicationsTab.active.name);
    final offers = _repo.offers();
    final r = await list;
    final o = await offers;
    if (isDisposed || !_signedIn()) return;
    _loadedAt = _now();
    if (r case Success(:final data)) _all = data;
    if (o case Success(:final data)) _offers = data;
    // Süre çizgisinin tamamı: ödemede en az 15 dk, teklifte ilk görüldüğü andaki kalan süre.
    final now = _now();
    final keys = <String>{};
    for (final t in tasks) {
      keys.add(t.key);
      final left = t.deadline.difference(now);
      _windows[t.key] ??= t.isPayment && left < defaultWindow ? defaultWindow : left;
    }
    _windows.removeWhere((key, _) => !keys.contains(key));
    _syncTicker();
    notify();
  }

  /// Ekrandaki sayfa değişti ([previous] → [location]). Akıştan ya da Başvurularım'dan dönüşte hemen, aksi hâlde
  /// [refreshInterval]'de bir yenilenir.
  void onLocation(String? previous, String location) {
    if (previous == location) return;
    final fromFlow = previous != null && _flowPrefixes.any(previous.startsWith) && !_flowPrefixes.any(location.startsWith);
    unawaited(refresh(force: fromFlow));
  }

  /// Uygulama öne geldi: süre arkada akmış, kayıt başka cihazda ödenmiş olabilir.
  void onResume() => unawaited(refresh());

  /// Ödeme bekleyen kaydı öder (Başvurularım'daki "Ödemeyi tamamla" ile aynı akış); sonra liste yenilenir.
  /// Aynı kayıt için ikinci dokunuş yok sayılır (null).
  Future<PaymentAttempt?> pay(Application a) async {
    if (_paying.contains(a.id)) return null;
    _paying.add(a.id);
    notify();
    // Ödeme ekranının üstünde kaydın ayrıntısı (tesis · tarih · saat · seans).
    final summary = RegistrationSummary(title: a.title, details: a.subtitle);
    final attempt = await payRegistration(
      _repo,
      _payment,
      a.id,
      title: a.title,
      summary: summary,
      programId: a.sourceId,
    );
    if (isDisposed) return attempt;
    _paying.remove(a.id);
    await refresh(force: true);
    notify();
    return attempt;
  }

  /// Saniyelik akış: yalnız şeritte kayıt varken.
  void _syncTicker() {
    final need = _ticking && tasks.isNotEmpty;
    if (need && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    } else if (!need) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  /// Saniye geçti: kalan süreler yeniden çizilir, dolan iş düşer.
  @visibleForTesting
  void tick() {
    _syncTicker();
    notify();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    if (_started) _session.removeListener(_onSession);
    super.dispose();
  }
}

/// Kalan süre: 1 saatten azsa `12:34`, fazlaysa `2:05:09` (saniye görünür kalsın diye; web `formatCountdown` yalnız
/// dakika:saniye yazar, süre ancak dakikalar mertebesinde).
String formatPendingCountdown(Duration d) {
  final s = math.max(0, d.inSeconds);
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '$m:${two(sec)}';
}
