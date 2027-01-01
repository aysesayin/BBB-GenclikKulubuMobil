import '../../../../core/network/api_endpoints.dart';
import '../../../../core/utils/server_time.dart';
import '../../../models/projects/project.dart';
import 'services_mappers.dart';

/// Canlı proje DTO'ları (`ProjeOzetDto`, `ProjeDetayDto`, `ProgramOzetDto` + `projeSlug`) → proje modelleri. Sayılar
/// sunucuda `number | string` (int32) gelebilir.
abstract final class ProjectMappers {
  static ProjectSummary summary(Map<String, dynamic> j) => ProjectSummary(
    id: LiveJson.str(j, 'id'),
    name: LiveJson.str(j, 'ad'),
    slug: LiveJson.str(j, 'slug'),
    summary: _text(j['kisaAciklama']),
    icon: _text(j['ikon']),
    coverUrl: _cover(j['kapakMedyaId']),
    showInMenu: LiveJson.flag(j, 'menudeGoster', true),
    programCount: _count(j['programSayisi']),
    facilityCount: _count(j['tesisSayisi']),
  );

  /// Adresi (slug) olmayan proje açılamaz: listeden atılır.
  static List<ProjectSummary> summaries(Object? d) =>
      [for (final j in LiveJson.maps(d)) summary(j)].where((p) => p.slug.isNotEmpty && p.name.isNotEmpty).toList();

  static ProjectDetail detail(Map<String, dynamic> j) => ProjectDetail(
    id: LiveJson.str(j, 'id'),
    name: LiveJson.str(j, 'ad'),
    slug: LiveJson.str(j, 'slug'),
    summary: _text(j['kisaAciklama']),
    icon: _text(j['ikon']),
    coverUrl: _cover(j['kapakMedyaId']),
    intro: _text(j['tanitim']),
    startDate: parseGun(j['baslangicTarihi']),
    endDate: parseGun(j['bitisTarihi']),
    programCount: _count(j['programSayisi']),
    facilities: [
      for (final t in LiveJson.maps(j['tesisler']))
        ProjectFacility(
          id: LiveJson.str(t, 'id'),
          name: LiveJson.str(t, 'ad'),
          slug: LiveJson.str(t, 'slug'),
          programCount: _count(t['programSayisi']),
        ),
    ],
  );

  /// Programın liste satırı; satıra basınca havuz programı gibi açılır (seansla satılan → seans ekranı, diğerleri
  /// program sayfası).
  static ProjectProgram program(Map<String, dynamic> j) {
    final facilityId = LiveJson.str(j, 'tesisId');
    return ProjectProgram(
      item: FacilityMappers.serviceItem(j, facilityId: facilityId),
      facilityId: facilityId,
      facilityName: LiveJson.place(j),
      termName: LiveJson.str(j, 'donemAdi'),
    );
  }

  /// Bir branştaki proje programlarının özeti (Havuzlar'daki şerit); program yoksa null.
  static ProjectHighlight? highlight(ProjectSummary project, List<Map<String, dynamic>> programlar) {
    if (programlar.isEmpty) return null;
    final facilities = {for (final j in programlar) LiveJson.str(j, 'tesisId')}..remove('');
    final free = programlar.every((j) => !LiveJson.flag(j, 'ucretliMi', true) || LiveJson.number(j, 'ucret') <= 0);
    return ProjectHighlight(project: project, programCount: programlar.length, facilityCount: facilities.length, free: free);
  }

  static int _count(Object? v) => switch (v) {
    final num n => n.toInt(),
    final String s => int.tryParse(s) ?? 0,
    _ => 0,
  };

  static String _text(Object? v) => v is String ? v.trim() : '';

  /// Canlı medya yalnız 800 ve 1600 px boyutlarında verilir.
  static String? _cover(Object? v) => v is String && v.isNotEmpty ? '${LiveEndpoints.mediaUrl(v)}?boy=800' : null;
}
