import '../../../../../core/network/app_exception.dart';
import '../../../../../core/utils/formatters.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../../../../data/models/buan/buan_task.dart';
import '../../../../../data/models/buan_tasks/photo_report.dart';
import '../../../../../l10n/l10n.dart';
import '../view_model/photo_bytes.dart';

/// Konu kodu (`ULASIM`, `PARK_BAHCE` …; sözleşme §6.3) → yerel ad. Mock konusunun kendi etiketi varsa o; tanınmayan
/// kod okunur biçimde ("YENI_KONU" → "Yeni konu").
String reportTopicLabel(AppLocalizations l, String code, {String label = ''}) {
  if (label.isNotEmpty) return label;
  return switch (code.toUpperCase()) {
    'ULASIM' => l.taskTopicUlasim,
    'PARK_BAHCE' => l.taskTopicParkBahce,
    'GENCLIK_MERKEZI' => l.taskTopicGenclikMerkezi,
    'ETKINLIK' => l.taskTopicEtkinlik,
    'CEVRE' => l.taskTopicCevre,
    'DIGER' => l.taskTopicDiger,
    final c => c.isEmpty ? c : '${c.substring(0, 1)}${c.substring(1).replaceAll('_', ' ').toLowerCase()}',
  };
}

/// Sekmenin türü: tema (Güzellik / Sorun) ya da fikir; temasız fotoğraf türünde (mock) null.
String? _kindLabel(AppLocalizations l, PhotoReportType t) {
  if (!t.requiresPhoto) return l.taskIdeaTab;
  return switch (t.theme) {
    'GUZELLIK' => l.taskPhotoThemeBeauty,
    'SORUN' => l.taskPhotoThemeIssue,
    _ => null,
  };
}

/// Sekme etiketi: kısa tür adı (Güzellik / Sorun / Fikir); aynı türden birden çok görev varsa ya da tema yoksa görevin
/// kendi adı.
String reportTabLabel(AppLocalizations l, PhotoReportType t, List<PhotoReportType> all) {
  final kind = _kindLabel(l, t);
  if (kind == null) return t.label;
  final same = all.where((x) => _kindLabel(l, x) == kind).length;
  return same > 1 && t.label.isNotEmpty ? t.label : kind;
}

/// Sorun teması (görünüm buna göre, sekme sırasına göre değil). Mock türünde kimlik `issue`.
bool isIssueType(PhotoReportType t) => t.theme == 'SORUN' || t.id == 'issue';

/// Sekme gönderime kapalıysa nedeni: onay bekleyen gönderi, dönem hakkı doldu (yeni hakkın anı), yaş, bitti.
String? reportClosedText(AppLocalizations l, PhotoReportType t, {required String locale}) {
  if (t.open) return null;
  if (t.status == BuanTaskStatus.pending) return l.taskReportPendingNote;
  if (t.lock == BuanTaskLock.age) return l.taskReportAgeNote;
  if (t.availableAt case final at?) {
    final d = at.toLocal();
    return l.taskReportNextNote('${Fmt.dayMonth(d, locale)} ${Fmt.time(d, locale)}');
  }
  if (t.lock == BuanTaskLock.limit || t.status == BuanTaskStatus.done) return l.taskReportDoneNote;
  return l.buanEarnStatusLocked;
}

/// Gönderim / yükleme hata kodu → metin (sözleşme §6.7, §6.9). Tanınmayan hata genel metne düşer.
String reportErrorMessage(AppLocalizations l, AppException e) => switch (e.code) {
  'buan.beyan_metni_gerekli' => l.taskReportErrText,
  'buan.konu_gecersiz' => l.taskReportErrTopic,
  'buan.konum_gecersiz' => l.taskReportErrLocation,
  'buan.belge_gerekli' => l.taskReportErrPhotoRequired,
  'buan.belge_gecersiz' || 'dosya.gecersiz' || 'dosya.icerik_gecersiz' || 'dosya.yuklenmedi' || 'dosya.bulunamadi' => l.taskReportErrPhotoInvalid,
  'dosya.boyut_asildi' => l.taskReportErrTooLarge,
  'buan.belge_kullanilmis' => l.taskReportErrPhotoUsed,
  'buan.onay_bekliyor' => l.taskReportErrPending,
  'buan.yas_uygun_degil' => l.taskReportAgeNote,
  _ => errorMessageFor(l, e),
};

/// Seçilen fotoğraf kullanılamadı.
String photoProblemText(AppLocalizations l, PhotoProblem p) => switch (p) {
  PhotoProblem.format => l.taskReportErrFormat,
  PhotoProblem.tooLarge => l.taskReportErrTooLarge,
};

