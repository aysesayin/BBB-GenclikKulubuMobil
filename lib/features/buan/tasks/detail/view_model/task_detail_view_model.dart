import '../../../../../core/base/base_view_model.dart';
import '../../../../../core/base/view_state.dart';
import '../../../../../core/network/api_endpoints.dart';
import '../../../../../core/network/api_result.dart';
import '../../../../../core/network/app_exception.dart';
import '../../../../../core/router/routes.dart';
import '../../../../../data/models/buan/buan_task.dart';
import '../../../../../data/repositories/buan_repository.dart';
import '../../buan_task_events.dart';

/// Genel görev detayındaki ana eylem türü.
enum TaskPrimaryAction {
  /// "Takip ettim, beyan et" → `POST complete {declared: true}` → panel onayı bekler.
  declare,

  /// "Başvur" → `POST complete` → panel onayı bekler.
  apply,

  /// Canlı beyan görevi: "Yaptım, bildir" (`metinGerekir` ise metinle). Onay gerekmiyorsa puan hemen yüklenir,
  /// gerekiyorsa panel onayı bekler.
  report,

  /// Dış BİKO sitesi (url_launcher).
  openBiko,

  /// Çek Kazan ekranının "Fikir" sekmesi (canlıda o fikir görevinin sekmesi; bkz. [TaskDetailViewModel.primaryRoute]).
  openIdea,

  /// Otomatik anket görevi: "Anketlere git" (puan anket yanıtlanınca kendiliğinden gelir). Görev bir anket şablonuna
  /// bağlıysa doğrudan o anket açılır ([TaskDetailViewModel.primaryRoute]).
  openSurveys,

  /// Otomatik merkeze geliş: QR okutma ekranı.
  openQrScan,

  /// Otomatik davet: Davet Et ekranı.
  openInvite,

  /// Eylem yok (bilinmeyen tür / kilitli / tamamlanmış).
  none,
}

/// Genel görev detayı (Takip Et, Gönül Dostu, BİKO, Fikrin ile Kazan ve bilinmeyen
/// türler). Görev `/buan/tasks` listesinden id ile bulunur; ayrı uç nokta yok.
class TaskDetailViewModel extends LoadableViewModel<BuanTask> {
  TaskDetailViewModel(this._repo, {required this.taskId});

  /// Çek Kazan ekranını "Fikir" sekmesinde açan sorgu (`/buan/cek?tur=idea`; mock tür kimliği, canlıda ilk fikir
  /// sekmesi).
  static const ideaTypeId = 'idea';
  static const ideaRoute = '${Routes.photoReport}?tur=$ideaTypeId';

  /// O fikir görevinin sekmesi (`?gorev=<kod>`; kod tür kimliğiyle eşleşmezse `tur=idea` ilk fikir sekmesini açar).
  static String ideaRouteFor(String taskId) => '$ideaRoute&gorev=${Uri.encodeQueryComponent(taskId)}';

  /// Anket şablonuna bağlı görevin anketi (genel anket kimliği `genel-<şablon>`); bağlı değilse anket listesi.
  static String surveyRouteFor(BuanTask t) => switch (t.surveyTemplateId) {
    final id? when id.isNotEmpty => Routes.survey('genel-$id'),
    _ => Routes.surveys,
  };

  /// Beyan metni sınırları (sunucu: `GorevTamamlama.BeyanMetniEnAz` / `BeyanMetniAzami`).
  static const minTextLength = 10;
  static const maxTextLength = 1000;

  final BuanRepository _repo;
  final String taskId;

  bool _submitting = false;
  AppException? _error;
  String _text = '';
  int? _awarded;

  bool get submitting => _submitting;
  AppException? get error => _error;

  /// Son tamamlamada anında yüklenen puan (onay bekleyen beyanda null).
  int? get awarded => _awarded;

  /// Beyan metni zorunluysa en az [minTextLength] karakter girilmeden gönderilmez.
  bool get canSubmit => !(task?.requiresText ?? false) || _text.trim().length >= minTextLength;

  /// Görevin dış bağlantısı ("Bağlantıyı aç").
  Uri? get linkUri => switch (task?.link) {
    final s? => Uri.tryParse(s),
    null => null,
  };

  void setText(String value) {
    final was = canSubmit;
    _text = value;
    if (was != canSubmit) notify();
  }

  BuanTask? get task => state.dataOrNull;

  /// Dış bağlantı: yalnız api_endpoints'ten.
  Uri get bikoUri => Uri.parse(ApiEndpoints.bikoUrl);

  /// Ana eylemin açtığı ekran (yalnız yönlendiren eylemlerde; BİKO dış bağlantı, öteki eylemler istek gönderir).
  String? get primaryRoute {
    final t = task;
    if (t == null) return null;
    return switch (primaryAction) {
      TaskPrimaryAction.openIdea => ideaRouteFor(t.id),
      TaskPrimaryAction.openSurveys => surveyRouteFor(t),
      TaskPrimaryAction.openQrScan => Routes.qrScan,
      TaskPrimaryAction.openInvite => Routes.invite,
      _ => null,
    };
  }

  /// Açılan ekrandan dönüldü (anket yanıtlandı, fikir gönderildi): görev iskelet göstermeden yeniden okunur.
  Future<void> reloadAfterReturn() => _reloadSilently();

  TaskPrimaryAction get primaryAction {
    final t = task;
    if (t == null || t.isLocked || t.isDone || t.status == BuanTaskStatus.pending) return TaskPrimaryAction.none;
    if (t.automatic) {
      return switch (t.type) {
        BuanTaskType.survey => TaskPrimaryAction.openSurveys,
        BuanTaskType.qr => TaskPrimaryAction.openQrScan,
        BuanTaskType.invite => TaskPrimaryAction.openInvite,
        _ => TaskPrimaryAction.none,
      };
    }
    return switch (t.type) {
      BuanTaskType.follow => TaskPrimaryAction.declare,
      BuanTaskType.declare => TaskPrimaryAction.report,
      BuanTaskType.volunteer => TaskPrimaryAction.apply,
      BuanTaskType.biko => TaskPrimaryAction.openBiko,
      BuanTaskType.idea => TaskPrimaryAction.openIdea,
      _ => TaskPrimaryAction.none,
    };
  }

  @override
  Future<ApiResult<BuanTask>> fetch() async {
    final r = await _repo.tasks();
    return switch (r) {
      Failure(:final error) => Failure(error),
      Success(:final data, :final fromCache) => () {
        for (final g in data) {
          for (final t in g.tasks) {
            if (t.id == taskId) return Success(t, fromCache: fromCache);
          }
        }
        return const Failure<BuanTask>(NotFoundException());
      }(),
    };
  }

  /// Beyan (Takip Et, canlı beyan görevi) ya da başvuru (Gönül Dostu). Başarılıysa görev sunucudan yeniden okunur:
  /// "Haftada 3" gibi tekrarlı görev bir tamamlamadan sonra da yapılabilir kalır (1/3), yerelde "bitti" sayılmaz.
  /// İş kuralı reddinde (422/409: dönem hakkı doldu, onay bekleyen beyan var) de yeniden okunur; buton aynı reddedilen
  /// isteği tekrar göndermesin. Yeniden okuma sürerken buton meşgul kalır.
  Future<bool> complete() async {
    final t = task;
    if (t == null || _submitting || !canSubmit) return false;
    _submitting = true;
    _error = null;
    notify();
    final text = _text.trim();
    final r = await _repo.completeTask(
      t.id,
      declared: t.type == BuanTaskType.follow || t.type == BuanTaskType.declare,
      text: t.type == BuanTaskType.declare && text.isNotEmpty ? text : null,
    );
    if (isDisposed) return false;
    switch (r) {
      case Success(:final data):
        _awarded = data.awarded;
        _text = '';
        // Liste ve bakiye ekranları sessizce yenilenir.
        BuanTaskEvents.changed();
        // Yeniden okunamazsa tamamlama yanıtındaki durum gösterilir (önceki davranış).
        await _reloadSilently(fallback: t.copyWith(status: data.status));
        if (isDisposed) return false;
        _submitting = false;
        notify();
        return true;
      case Failure(:final error):
        // Hata hemen bildirilir (snackbar); durum değiştiren redde görev arka planda yeniden okunur.
        _error = error;
        notify();
        if (error is ValidationException || error is ConflictException) {
          await _reloadSilently();
          if (isDisposed) return false;
        }
        _submitting = false;
        notify();
        return false;
    }
  }

  /// Görevi iskelet göstermeden sunucudan yeniden okur. Okunamazsa (ağ hatası, önbellekten dönüş, görev listeden
  /// düştü) [fallback] verilmişse o, verilmemişse mevcut içerik kalır.
  Future<void> _reloadSilently({BuanTask? fallback}) async {
    final r = await fetch();
    if (isDisposed) return;
    switch (r) {
      case Success(:final data, fromCache: false):
        state = ViewSuccess(data);
      case _ when fallback != null:
        state = ViewSuccess(fallback);
      case _:
        break;
    }
  }

  void clearError() {
    _error = null;
    notify();
  }
}
