import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/services/invoice.dart';
import '../../../../data/models/training/athlete_dues.dart';
import '../../../../data/models/training/training_approval.dart';
import '../../../../data/repositories/invoice_repository.dart';
import '../../../../data/repositories/training_repository.dart';
import '../../../../data/services/cart_payment_launcher.dart';
import '../../../services/payment/view_model/payment_view_model.dart';
import '../widgets/training_approval_texts.dart';

class DuesOverview {
  const DuesOverview({required this.athletes, this.payments, this.approvals = const [], this.invoices = const []});

  final List<AthleteDues> athletes;

  /// Ödeme geçmişi; okunamadıysa null (bölüm çizilmez, aidatlar yine görünür).
  final List<DuesPayment>? payments;

  /// Onayınızı bekleyen kayıtlar (GK-038); okunamazsa boş (site gibi aidat listesini düşürmez).
  final List<TrainingApproval> approvals;

  /// Kişinin faturaları; okunamazsa boş.
  final List<Invoice> invoices;

  List<Invoice> invoicesOf(DuesPayment p) => [for (final i in invoices) if (i.duesPaymentId == p.id) i];
}

enum TrainingApprovalAction { accepted, rejected }

/// Son kabul/ret sonucu: listenin üstündeki "… kaydı kabul edildi." iletisi (site `antrenman-onay-sonuc`).
typedef TrainingApprovalOutcome = ({TrainingApprovalAction action, String name});

/// Profil › Aidatlarım (web `hesabim/aidatlar`): onay bekleyen kayıtlar, sporcu kayıtları, ay ay aidat ve ödeme geçmişi.
///
/// Üye onayı (site `AntrenmanOnayKarti`): kabul/ret sonrası iki liste birlikte yenilenir. Hukuki onay eksikse
/// (`eksikOnaylar` dolu ya da kabul 422 `sepet.onay_eksik`) kart Onaylarım'ı kurumun setiyle açar; dönünce liste yeniden
/// okunur ve kabul yeniden denenir. [approvalsEnabled] false (çocuk oturumu: uç 403 `cocuk.veli_gerekli`) → istenmez.
class DuesViewModel extends LoadableViewModel<DuesOverview> {
  DuesViewModel(this._repo, {this.approvalsEnabled = true, InvoiceRepository? invoices}) : _invoices = invoices;

  final TrainingRepository _repo;

  /// Çocuk oturumunda null (uç yetişkine ait).
  final InvoiceRepository? _invoices;
  final bool approvalsEnabled;

  String? _busyId;

  /// İşlemi süren kaydın kimliği; sürerken öbür kartlar da beklemeye geçmez ama yeni işlem başlamaz.
  String? get busyId => _busyId;

  final _errors = <String, AppException>{};

  /// Kartın son işleminin hatası (site `antrenman-onay-hata`).
  AppException? errorFor(String athleteId) => _errors[athleteId];

  TrainingApprovalOutcome? _outcome;
  TrainingApprovalOutcome? get outcome => _outcome;

  /// Sunucu ödeme isteğini `aidat.odeme_kapali` ile çevirdi: kartlarda "Öde" yerine kapalı olduğu yazar.
  bool _paymentClosed = false;
  bool canPay(AthleteDues a) => a.canPay && !_paymentClosed;

  /// Kart ekranı kapandı: aylar ve geçmiş yeniden okunur (sonuç gecikmiş ya da başka yerden ödenmiş olabilir).
  Future<void> paid(PaymentResult r) async {
    if (r.code == PaymentViewModel.duesClosedCode) {
      _paymentClosed = true;
      notify();
    }
    await refresh();
  }

  @override
  Future<ApiResult<DuesOverview>> fetch() async {
    final paymentsFuture = _repo.duesPayments();
    final approvalsFuture = approvalsEnabled ? _repo.approvals() : null;
    final invoicesFuture = _invoices?.invoices();
    final athletes = await _repo.dues();
    final payments = await paymentsFuture;
    final approvals = (await approvalsFuture)?.dataOrNull ?? const <TrainingApproval>[];
    final invoices = (await invoicesFuture)?.dataOrNull ?? const <Invoice>[];
    _errors.removeWhere((id, _) => !approvals.any((a) => a.athleteId == id));
    return athletes.map((a) => DuesOverview(athletes: a, payments: payments.dataOrNull, approvals: approvals, invoices: invoices));
  }

  @override
  bool isEmpty(DuesOverview data) => data.athletes.isEmpty && (data.payments?.isEmpty ?? true) && data.approvals.isEmpty;

  /// "Kaydı kabul et": sporcu aktifleşir, aidat bu aydan başlar. Başarıda true.
  Future<bool> accept(TrainingApproval approval) =>
      _run(approval, TrainingApprovalAction.accepted, () => _repo.acceptApproval(approval.athleteId));

  /// "Evet, reddet": kayıt kapanır, eğitmene bildirilir. Başarıda true.
  Future<bool> reject(TrainingApproval approval) =>
      _run(approval, TrainingApprovalAction.rejected, () => _repo.rejectApproval(approval.athleteId));

  Future<bool> _run(TrainingApproval approval, TrainingApprovalAction action, Future<ApiResult<void>> Function() call) async {
    if (_busyId != null) return false;
    final id = approval.athleteId;
    _busyId = id;
    _errors.remove(id);
    _outcome = null;
    notify();
    final r = await call();
    if (isDisposed) return false;
    _busyId = null;
    switch (r) {
      case Success():
        _outcome = (action: action, name: approval.name);
        await load();
        return true;
      case Failure(:final error):
        _errors[id] = error;
        notify();
        // Liste eskiyse (metin bu arada değişti ya da yayından kalktı) kart güncel durumla çizilsin.
        if (TrainingApprovalCodes.needsReload(error)) await load();
        return false;
    }
  }
}
