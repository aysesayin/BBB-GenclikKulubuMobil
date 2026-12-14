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
    this.documents = const [],
  });

  final List<AttendanceRecord> attendance;
  final List<MakeUpRequest> makeUps;
  final List<RefundRequest> refunds;
  final List<RemainingQuota> quotas;
  final List<AcceptedConsent> consents;

  /// İstenen belgeler ve kararları (belge istemeyen başvuruda boş).
  final List<RegistrationDocument> documents;
}

/// Başvuru ayrıntısı: katılımlar (zorunlu), telafi talepleri, iade sonuçları, istenen belgeler, kalan hak, onaylar
/// (düşerse boş bölüm). Ayrı iade talebi yok (proje kararı 0014): iade iptal talebinin onayıyla gelir.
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
      if (app.documentReview != null) _repo.documents(app.id) else Future.value(const Success(<RegistrationDocument>[])),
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
          documents: ok<RegistrationDocument>(5),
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

  /// Geri çevrilen belgeyi yeni dosyayla değiştirir; başarıda belgeler yeniden okunur (karar "inceleniyor" olur).
  Future<AppException?> reuploadDocument(RegistrationDocument doc, {required String path, required String name}) =>
      _run(doc.id, () => _repo.reuploadDocument(app.id, doc.id, path: path, name: name, childId: app.childId));
}
