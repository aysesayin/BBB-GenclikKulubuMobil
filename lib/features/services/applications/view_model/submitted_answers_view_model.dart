import '../../../../core/base/base_view_model.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../data/models/services/program_application.dart';
import '../../../../data/models/services/program_extras.dart';
import '../../../../data/repositories/application_repository.dart';

/// Başvuru ayrıntısında gönderilen başvuru yanıtları (`GET kayitlarim/{id}/basvuru`) ve düzeltme
/// (`PUT …/basvuru`, tam değiştirme). Düzeltme programın güncel formuyla yapılır (sunucu ona göre doğrular);
/// sağlık notu formda `SAGLIK_NOTU` alanıdır, okumada ayrı döner.
typedef ProgramFormLoader = Future<ApiResult<ProgramApplication>> Function(String programId);

class SubmittedAnswersViewModel extends LoadableViewModel<SubmittedApplication> {
  SubmittedAnswersViewModel(this._apps, this._loadForm, {required this.registrationId, required this.programId, this.editable = true});

  final ApplicationRepository _apps;

  /// Programın güncel formu; yalnız düzenlemede çağrılır (ör. `FacilityRepository.programApplication`).
  final ProgramFormLoader _loadForm;
  final String registrationId, programId;

  /// Kayıt sürüyor (sonuçlanmamış): düzenleme düğmesi gösterilir; program başladıysa sunucu 422 döner.
  final bool editable;

  static const healthKey = 'SAGLIK_NOTU';

  bool _saving = false;
  bool get saving => _saving;
  bool get canEdit => editable && programId.isNotEmpty;

  @override
  Future<ApiResult<SubmittedApplication>> fetch() async =>
      (await _apps.submittedApplication(registrationId)).map((s) => s ?? const SubmittedApplication());

  @override
  bool isEmpty(SubmittedApplication data) => data.isEmpty;

  /// Düzenleme formunun alanları (programın güncel formu).
  Future<ApiResult<List<ApplicationField>>> editFields() async =>
      (await _loadForm(programId)).map((p) => p.fields);

  /// Formun başlangıç değerleri: gönderilen yanıtlar + sağlık notu.
  Map<String, String> initialValues() {
    final s = state.dataOrNull ?? const SubmittedApplication();
    return {...s.values, if ((s.healthNote ?? '').isNotEmpty) healthKey: s.healthNote!};
  }

  /// Boş değerler gönderilmez (sunucuda isteğe bağlı alan silinir). Başarıda yeniden yüklenir; hata döner.
  Future<AppException?> save(Map<String, String> answers) async {
    if (_saving) return null;
    _saving = true;
    notify();
    final body = {
      for (final e in answers.entries)
        if (e.value.trim().isNotEmpty) e.key: e.value.trim(),
    };
    final r = await _apps.updateApplication(registrationId, body);
    if (isDisposed) return null;
    _saving = false;
    if (r case Failure(:final error)) {
      notify();
      return error;
    }
    await load();
    return null;
  }
}
