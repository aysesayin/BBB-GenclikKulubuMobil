import 'package:freezed_annotation/freezed_annotation.dart';

part 'buan_task.freezed.dart';
part 'buan_task.g.dart';

/// Görev türü — kartın hangi ekrana gideceğini belirler.
/// `declare`: canlıdaki genel beyan görevi (`BEYAN`; "Yaptım, bildir", gerekirse metinle). Canlıda olayla tamamlanan
/// türler: `survey` (ANKET), `qr` (TESIS_GELIS), `attend` (ETKINLIK_KATILIM), `invite` (DAVET), `steps` (ADIM),
/// `appLogin` (UYGULAMA_GIRIS). `games`: bütün oyun (OYUN) görevlerinin tek satırı ("Oyna Kazan").
enum BuanTaskType { watch, steps, spin, quiz, idea, invite, volunteer, biko, follow, qr, photo, declare, survey, attend, appLogin, games, unknown }

enum BuanTaskStatus { available, pending, done, locked }

/// Kilit nedeni: yaş sınırı ya da sıklık limiti (ör. "12 haftada 1").
enum BuanTaskLock { none, age, limit }

/// `GET /buan/tasks` — değer, sıklık, yaş sınırı ve kurallar panelden gelir.
@freezed
abstract class BuanTask with _$BuanTask {
  const BuanTask._();

  const factory BuanTask({
    required String id,
    @JsonKey(unknownEnumValue: BuanTaskType.unknown) required BuanTaskType type,
    required String title,
    @Default('') String subtitle,
    required int points,

    /// Aralıklı ödül (Günlük Şans "+10–200") için üst değer.
    int? pointsMax,
    @JsonKey(unknownEnumValue: BuanTaskStatus.available) @Default(BuanTaskStatus.available) BuanTaskStatus status,
    @JsonKey(unknownEnumValue: BuanTaskLock.none) @Default(BuanTaskLock.none) BuanTaskLock lock,

    /// Sunucu hazır kilit metni verirse doğrudan gösterilir.
    String? lockLabel,

    /// Sıklık limiti dolduğunda tekrar yapılabileceği an.
    DateTime? availableAt,
    int? minAge,
    int? maxAge,

    /// 0–1 ilerleme (adım, haftada 2 quiz …). null → çubuk yok.
    double? progress,

    /// Pastel karo rengi 1–6 (palette.tile1…tile6).
    int? tile,

    /// "12 haftada 1" gibi sıklık açıklaması.
    String? frequency,
    @Default(<String>[]) List<String> rules,

    /// "Nasıl yapılır" adımları (genel görev detayı) — panelden.
    @Default(<String>[]) List<String> steps,

    /// Beyan metni zorunlu mu (canlı `metinGerekir`).
    @Default(false) bool requiresText,

    /// Görevin dış bağlantısı (yalnız https) → detayda "Bağlantıyı aç".
    String? link,

    /// Beyan panel onayı bekler mi (canlı `onayGerekir`); false → puan hemen yüklenir.
    @Default(true) bool needsApproval,

    /// Olayla tamamlanır (canlı `otomatik`: anket, merkeze geliş, ders, davet, adım, uygulama girişi); "Yaptım" yok.
    @Default(false) bool automatic,

    /// Kart görseli (canlı `gorselUrl`); kurum girmediyse null → renkli karo ve ikon.
    String? imageUrl,

    /// Sıklığın üstüne günde / haftada / ayda en çok kaç kez (canlı `gunlukTavan` …).
    int? dailyCap,
    int? weeklyCap,
    int? monthlyCap,

    /// ADIM görevinde günlük adım eşiği (canlı `adimEsigi`).
    int? stepGoal,

    /// Bu dönemin hakkı (canlı `donemHakki`, ör. "Haftada 2" → 2) ve dönemde tamamlanan (canlı `donemdeTamamlanan`;
    /// oturumsuz istekte yok). Kalan hak [remainingInPeriod].
    int? periodQuota,
    int? periodUsed,

    /// Bilgi yarışması (`BILGI_YARISMASI`, canlı `turVerisi`): soru sayısı, geçme eşiği, soru başına süre ve isteğe
    /// bağlı kategori (`BURSA`, `SPOR` …; boşsa bütün kategoriler).
    int? quizQuestionCount,
    int? quizPassThreshold,
    int? quizQuestionSeconds,
    String? quizCategory,

    /// Fikir / fotoğraf görevinin konuları (canlı `turVerisi.konular`: `ULASIM`, `PARK_BAHCE` …). Tek elemanlıysa görev
    /// o konuya özeldir (vatandaş seçmez).
    @Default(<String>[]) List<String> topics,

    /// Fotoğraf görevinin teması (canlı `turVerisi.tema`: `GUZELLIK` | `SORUN`).
    String? photoTheme,

    /// Anket görevinin bağlı olduğu genel anket şablonu (canlı `turVerisi.anketSablonuId`); boşsa herhangi bir anket.
    String? surveyTemplateId,
  }) = _BuanTask;

  factory BuanTask.fromJson(Map<String, dynamic> json) => _$BuanTaskFromJson(json);

  bool get isLocked => status == BuanTaskStatus.locked;
  bool get isDone => status == BuanTaskStatus.done;

  /// Bu dönemde kalan hak: `donemHakki − donemdeTamamlanan`. Yapılabilir görevde en az 1 (sunucunun kişi durumu
  /// esastır); kilitli, onay bekleyen ya da biten görevde 0.
  int get remainingInPeriod {
    if (status != BuanTaskStatus.available) return 0;
    final quota = periodQuota ?? 1;
    final left = quota - (periodUsed ?? 0);
    return left < 1 ? 1 : left;
  }
}

/// Görev bölümü (Günlük / Haftalık / Tek Seferlik / Özel Kampanyalar) — başlık ve not panelden.
@freezed
abstract class BuanTaskGroup with _$BuanTaskGroup {
  const factory BuanTaskGroup({
    required String id,
    required String title,
    @Default('') String note,
    @Default(<BuanTask>[]) List<BuanTask> tasks,
  }) = _BuanTaskGroup;

  factory BuanTaskGroup.fromJson(Map<String, dynamic> json) => _$BuanTaskGroupFromJson(json);
}

/// `POST /buan/tasks/{id}/complete` yanıtı: beyan/başvuru sonrası yeni durum.
/// Puan sunucuda yüklenir; `awarded` yalnız anında onaylanan görevlerde dolu.
@freezed
abstract class TaskCompleteResult with _$TaskCompleteResult {
  const factory TaskCompleteResult({
    @JsonKey(unknownEnumValue: BuanTaskStatus.pending) @Default(BuanTaskStatus.pending) BuanTaskStatus status,
    int? awarded,
  }) = _TaskCompleteResult;

  factory TaskCompleteResult.fromJson(Map<String, dynamic> json) => _$TaskCompleteResultFromJson(json);
}
