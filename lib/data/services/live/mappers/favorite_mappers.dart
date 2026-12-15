import '../../../models/home/app_link.dart';
import '../../../models/profile/favorite.dart';
import 'content_mappers.dart';
import 'place_mappers.dart';

/// `FavoriOzeti {id, hedefTipi, hedefId, olusturmaTarihi, hedefAdi, hedefYolu}` → [FavoriteItem].
abstract final class FavoriteMappers {
  static FavoriteItem item(Map<String, dynamic> j) {
    final name = ContentMappers.str(j['hedefAdi']).trim();
    return FavoriteItem(
      id: ContentMappers.str(j['id']),
      type: ContentMappers.str(j['hedefTipi']).toUpperCase(),
      targetId: ContentMappers.str(j['hedefId']),
      name: name.isEmpty ? null : name,
      createdAt: DateTime.tryParse(ContentMappers.str(j['olusturmaTarihi']))?.toLocal(),
      link: link(j['hedefYolu']),
    );
  }

  /// Sitedeki yol (`/tesisler/{slug}`, `/programlar/{slug}`, `/havuzlar/{tesis}/{program}`) → uygulama sayfası.
  /// Yol yoksa (yayında değil, sayfası olmayan tür) ya da uygulamada karşılığı yoksa null: satır açılmaz, tarayıcıya
  /// gidilmez.
  static AppLink? link(Object? path) {
    final raw = ContentMappers.str(path).trim();
    if (!raw.startsWith('/') || raw.startsWith('//')) return null;
    final link = HomeContentMappers.linkFor(raw);
    return const {'place', 'event', 'sessions'}.contains(link.type) && (link.id?.isNotEmpty ?? false) ? link : null;
  }
}
