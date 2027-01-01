import '../../../../core/utils/server_time.dart';
import '../../../models/home/app_link.dart';
import '../../../models/profile/favorite.dart';
import 'content_mappers.dart';
import 'opportunity_mappers.dart';
import 'place_mappers.dart';
import 'registration_mappers.dart';

/// `FavoriOzeti {id, hedefTipi, hedefId, olusturmaTarihi, hedefAdi, hedefYolu, yayindaMi, gorselUrl, altBilgi, ikon,
/// kayitAlinabilirMi, kayitModeli, kayitDurumu, doluluk}` → [FavoriteItem]. Kart alanları geriye uyumlu eklendi
/// (web 4d7cfa53): eski sunucuda yoksa yayında sayılması addan, görsel ve rozet yok. Görünmeyen hedefte kart alanları
/// null gelir.
abstract final class FavoriteMappers {
  static FavoriteItem item(Map<String, dynamic> j, {DateTime? now}) {
    final name = ContentMappers.str(j['hedefAdi']).trim();
    final published = name.isNotEmpty && (j['yayindaMi'] is bool ? j['yayindaMi'] as bool : true);
    final subtitle = ContentMappers.str(j['altBilgi']).trim();
    final isProgram = ContentMappers.str(j['hedefTipi']).toUpperCase() == FavoriteType.program;
    return FavoriteItem(
      id: ContentMappers.str(j['id']),
      type: ContentMappers.str(j['hedefTipi']).toUpperCase(),
      targetId: ContentMappers.str(j['hedefId']),
      name: name.isEmpty ? null : name,
      createdAt: parseAn(j['olusturmaTarihi']),
      link: published ? link(j['hedefYolu']) : null,
      published: published,
      imageUrl: published ? OpportunityMappers.mediaUrl(j['gorselUrl']) : null,
      subtitle: published && subtitle.isNotEmpty ? subtitle : null,
      registration: published && isProgram && (j['kayitAlinabilirMi'] != null || j['kayitDurumu'] is Map)
          ? RegistrationMappers.status(j, now: now)
          : null,
    );
  }

  /// Sitedeki yol (`/tesisler/{slug}`, `/programlar/{slug}`, `/havuzlar/{tesis}/{program-slug}`, `/firsatlar/{slug}`)
  /// → uygulama sayfası.
  /// Havuz programının adı (slug) seans ekranında kimliğe çevrilir.
  /// Yol yoksa (yayında değil, sayfası olmayan tür) ya da uygulamada karşılığı yoksa null: satır açılmaz, tarayıcıya
  /// gidilmez.
  static AppLink? link(Object? path) {
    final raw = ContentMappers.str(path).trim();
    if (!raw.startsWith('/') || raw.startsWith('//')) return null;
    final link = HomeContentMappers.linkFor(raw);
    return const {'place', 'event', 'sessions', 'opportunitySlug'}.contains(link.type) && (link.id?.isNotEmpty ?? false) ? link : null;
  }
}
