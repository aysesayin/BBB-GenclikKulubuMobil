import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/services/application.dart';
import '../../../../data/models/services/application_details.dart';
import '../../../../data/repositories/application_repository.dart';

class ApplicationDetails {
  const ApplicationDetails({
    this.attendance = const [],
    this.makeUps = const [],
    this.refunds = const [],
    this.quotas = const [],
    this.consents = const [],
  });

  final List<AttendanceRecord> attendance;
  final List<MakeUpRequest> makeUps;
  final List<RefundRequest> refunds;
  final List<RemainingQuota> quotas;
  final List<AcceptedConsent> consents;

  bool get hasOpenRefund => refunds.any((r) => r.open);
}

/// Başvuru ayrıntısı: katılımlar (zorunlu), telafi/iade talepleri, kalan hak, onaylar (düşerse boş bölüm).
class ApplicationDetailViewModel extends BaseViewModel {
  ApplicationDetailViewModel(this._repo, this.app);

  final ApplicationRepository _repo;
  final Application app;

  ViewState<ApplicationDetails> _state = const ViewIdle();
  ViewState<ApplicationDetails> get state => _state;

  String? _busyId;
  bool isBusy(String id) => _busyId == id;

  Future<void> load() async {
    _state = ViewLoading(previous: _state.dataOrNull);
    notify();
    final results = await Future.wait([
      _repo.attendance(app.id),
      _repo.makeUpRequests(),
      _repo.refundRequests(),
      if (app.sourceId.isNotEmpty) _repo.remainingQuota(app.sourceId, childId: app.childId) else Future.value(const Success(<RemainingQuota>[])),
      _repo.consents(app.id),
    ]);
    if (isDisposed) return;
    if (results.first case Failure(:final error)) {
      _state = ViewError(error, cached: _state.dataOrPrevious);
    } else {
      List<T> ok<T>(int i) => (results[i].dataOrNull as List?)?.cast<T>() ?? <T>[];
      _state = ViewSuccess(
        ApplicationDetails(
          attendance: ok<AttendanceRecord>(0),
          makeUps: ok<MakeUpRequest>(1).where((m) => m.registrationId == app.id).toList(),
          refunds: ok<RefundRequest>(2).where((r) => r.registrationId == app.id).toList(),
          quotas: ok<RemainingQuota>(3),
          consents: ok<AcceptedConsent>(4),
        ),
      );
    }
    notify();
  }

  Future<AppException?> _run(String key, Future<ApiResult<Object?>> Function() call) async {
    _busyId = key;
    notify();
    final r = await call();
    if (isDisposed) return null;
    _busyId = null;
    if (r case Failure(:final error)) {
      notify();
      return error;
    }
    await load();
    return null;
  }

  Future<AppException?> requestMakeUp(String lessonId, MakeUpReason reason, String? note) =>
      _run(lessonId, () => _repo.requestMakeUp(app.id, lessonId: lessonId, reason: reason, note: note));

  Future<AppException?> cancelMakeUp(String requestId) => _run(requestId, () => _repo.cancelMakeUp(requestId));

  Future<ApiResult<RefundQuote>> refundQuote() => _repo.refundQuote(app.id);

  RefundResult? _lastRefund;
  RefundResult? get lastRefund => _lastRefund;

  Future<AppException?> requestRefund(String? note) => _run('refund', () async {
    final r = await _repo.requestRefund(app.id, note: note);
    if (r case Success(:final data)) _lastRefund = data;
    return r;
  });
}
