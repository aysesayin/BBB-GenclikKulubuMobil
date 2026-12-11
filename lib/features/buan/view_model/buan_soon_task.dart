import '../../../core/router/routes.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/buan/buan_task.dart';
import '../../../data/services/live/mappers/buan_mappers.dart';
import '../tasks/detail/view_model/task_detail_view_model.dart';

/// Tasarımdaki (mock) Kazan görevlerinden canlıda karşılığı olmayanlar: İzle Kazan, Cevapla Kazan, Fikrin ile Kazan,
/// Çek Kazan. Sunucuda o türden görev yoksa tasarımdaki bölümünde, kendi görev kartıyla "Yakında" çizilir (puan ve
/// ilerleme yok); dokununca kendi sayfası açılır (o sayfa da tasarımını "Yakında" hâlinde çizer).
enum BuanSoonTask {
  watch(BuanTaskType.watch, BuanTaskSection.daily, 3),
  quiz(BuanTaskType.quiz, BuanTaskSection.weekly, 1),
  idea(BuanTaskType.idea, BuanTaskSection.weekly, 6),
  photo(BuanTaskType.photo, BuanTaskSection.campaign, 2);

  const BuanSoonTask(this.type, this.sectionId, this.tile);

  final BuanTaskType type;

  /// Tasarımda durduğu bölüm (Günlük / Haftalık / Özel Kampanyalar).
  final String sectionId;

  /// Tasarımdaki karo rengi (mock `tile`, 1–6).
  final int tile;

  /// Kartın açtığı sayfa. Fikrin ile Kazan, Çek Kazan sayfasının "Fikir" sekmesidir.
  String get route => switch (this) {
    watch => Routes.watchEarn,
    quiz => Routes.quiz,
    idea => TaskDetailViewModel.ideaRoute,
    photo => Routes.photoReport,
  };

  /// Sunucuda bu türden görev var mı? Tür ya da genel (beyan) görevin başlığı sayılır ([BuanMappers.homeLook]: "İzle
  /// Kazan" izle, "Cevapla Kazan" soru, "Fotoğraf…" çek); varsa aynı görev iki kez görünmesin diye "Yakında" kartı
  /// çizilmez.
  bool presentIn(Iterable<BuanTask> tasks) => tasks.any((t) {
    if (t.type == type) return true;
    if (t.type != BuanTaskType.declare && t.type != BuanTaskType.unknown) return false;
    final title = trLower(t.title);
    return switch (this) {
      watch => BuanMappers.homeLook(t).$1 == 'play',
      quiz => BuanMappers.homeLook(t).$1 == 'question',
      idea => title.contains('fikir') || title.contains('fikr'),
      photo => BuanMappers.homeLook(t).$1 == 'camera',
    };
  });

  /// Sunucu görevlerinde karşılığı olmayan tasarım görevleri (tasarımdaki sırayla).
  static List<BuanSoonTask> missingIn(Iterable<BuanTask> tasks) => [
    for (final k in values)
      if (!k.presentIn(tasks)) k,
  ];
}

/// Kazan listesindeki bölüm: önce sunucunun görevleri (değişmeden), ardından bu bölüme düşen "Yakında" görevleri.
/// Yalnız "Yakında" görevi olan bölümün sunucu karşılığı yoktur ([group] null): başlık tasarımdaki adla yerelleşir,
/// not ("Gece 00:00'da yenilenir") yazılmaz.
class BuanTaskSection {
  const BuanTaskSection({required this.id, this.group, this.soon = const []});

  static const daily = 'daily', weekly = 'weekly', once = 'once', campaign = 'campaign';

  /// Tasarımdaki bölüm sırası (mock ve canlı `buan/gorevler` gruplarıyla aynı).
  static const order = [daily, weekly, once, campaign];

  final String id;
  final BuanTaskGroup? group;
  final List<BuanSoonTask> soon;

  List<BuanTask> get tasks => group?.tasks ?? const [];

  /// Sunucu bölümleri + "Yakında" görevleri. "Yakında" görevi yoksa bölümler sunucudaki gibi kalır; varsa tasarım
  /// sırasına dizilir (tasarımda olmayan sunucu bölümleri sonda, kendi sıralarıyla).
  static List<BuanTaskSection> merge(List<BuanTaskGroup> groups, List<BuanSoonTask> soon) {
    if (soon.isEmpty) return [for (final g in groups) BuanTaskSection(id: g.id, group: g)];
    final byId = {for (final g in groups) g.id: g};
    final ids = [
      for (final id in order)
        if (byId.containsKey(id) || soon.any((k) => k.sectionId == id)) id,
      for (final g in groups)
        if (!order.contains(g.id)) g.id,
    ];
    return [
      for (final id in ids)
        BuanTaskSection(id: id, group: byId[id], soon: [for (final k in soon) if (k.sectionId == id) k]),
    ];
  }
}
