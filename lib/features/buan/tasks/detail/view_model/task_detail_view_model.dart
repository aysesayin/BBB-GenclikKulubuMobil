import '../../../../../core/base/base_view_model.dart';
import '../../../../../core/base/view_state.dart';
import '../../../../../core/network/api_endpoints.dart';
import '../../../../../core/network/api_result.dart';
import '../../../../../core/network/app_exception.dart';
import '../../../../../core/router/routes.dart';
import '../../../../../data/models/buan/buan_task.dart';
import '../../../../../data/repositories/buan_repository.dart';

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

  /// Çek Kazan ekranının "Fikir" sekmesi.
  openIdea,

  /// Otomatik anket görevi: "Anketlere git" (puan anket yanıtlanınca kendiliğinden gelir).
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

  /// Çek Kazan ekranını "Fikir" sekmesinde açan sorgu (`/buan/cek?tur=idea`).
  // TODO(varsayım): Fikir türünün API id'si `idea` (photo-reports.types.json ile aynı).
  static const ideaTypeId = 'idea';
  static const ideaRoute = '${Routes.photoReport}?tur=$ideaTypeId';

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

  /// Beyan (Takip Et, canlı beyan görevi) ya da başvuru (Gönül Dostu). Başarılıysa görev durumu
  /// sunucunun döndürdüğü duruma (genelde `pending`) geçer; puan panel onayıyla yüklenir.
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
    _submitting = false;
    switch (r) {
      case Success(:final data):
        _awarded = data.awarded;
        state = ViewSuccess(t.copyWith(status: data.status));
        return true;
      case Failure(:final error):
        _error = error;
        notify();
        return false;
    }
  }

  void clearError() {
    _error = null;
    notify();
  }
}
