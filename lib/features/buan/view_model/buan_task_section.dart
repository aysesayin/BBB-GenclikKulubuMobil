import '../../../data/models/buan/buan_task.dart';

/// Kazan listesindeki bölüm: sunucunun görev grubu (`buan/gorevler`), sunucudaki sırayla. Kimlik tasarımdaki bölüm
/// adlarıyla eşleşir (Günlük / Haftalık / Tek Seferlik / Özel Kampanyalar); grup başlığı yoksa ad yerelleşir.
class BuanTaskSection {
  const BuanTaskSection({required this.id, this.group});

  static const daily = 'daily', weekly = 'weekly', once = 'once', campaign = 'campaign';

  final String id;
  final BuanTaskGroup? group;

  List<BuanTask> get tasks => group?.tasks ?? const [];

  static List<BuanTaskSection> of(List<BuanTaskGroup> groups) => [for (final g in groups) BuanTaskSection(id: g.id, group: g)];
}
