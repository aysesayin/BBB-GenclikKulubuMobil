import '../home/app_link.dart';
import '../services/registration_status.dart';

/// Favori hedef türleri (`FavoriHedefTipi`). Bilinmeyen tür sunucudaki koduyla gösterilir.
abstract final class FavoriteType {
  static const facility = 'TESIS';
  static const instructor = 'EGITMEN';
  static const program = 'PROGRAM';
  static const sportBranch = 'SPOR_DALI';
  static const opportunity = 'FIRSAT';

  /// Favorilerim'deki sıra (sekmeler ve "Tümü"ndeki bölümler; site `favoriGruplama.ts`).
  static const order = [facility, program, instructor, sportBranch, opportunity];

  /// Sitedeki sekme değeri (`/hesabim/favoriler?tur=`) → tür; bildirim bağlantısı bu sekmeyi açar.
  static const byTab = {'tesis': facility, 'program': program, 'egitmen': instructor, 'spor-dali': sportBranch, 'firsat': opportunity};
}

/// Favori kaydı (`GET favorilerim` → `FavoriOzeti`). Kaldırma aynı hedefle aç/kapa (`POST favori`), ayrı silme yok.
class FavoriteItem {
  const FavoriteItem({
    required this.id,
    required this.type,
    required this.targetId,
    this.name,
    this.createdAt,
    this.link,
    bool? published,
    this.imageUrl,
    this.subtitle,
    this.registration,
  }) : published = published ?? name != null;

  /// Mock sözleşmesi (`/users/me/favorites`): `{id, type, targetId, name, createdAt, link: {type, id}}`.
  factory FavoriteItem.fromJson(Map<String, dynamic> j) {
    final link = j['link'];
    return FavoriteItem(
      id: '${j['id'] ?? ''}',
      type: '${j['type'] ?? ''}'.toUpperCase(),
      targetId: '${j['targetId'] ?? ''}',
      name: switch (j['name']) {
        final String s when s.trim().isNotEmpty => s,
        _ => null,
      },
      createdAt: j['createdAt'] is String ? DateTime.tryParse(j['createdAt'] as String)?.toLocal() : null,
      link: link is Map ? AppLink.fromJson(link.cast<String, dynamic>()) : null,
      published: j['published'] is bool ? j['published'] as bool : null,
      imageUrl: j['imageUrl'] is String ? j['imageUrl'] as String : null,
      subtitle: j['subtitle'] is String ? j['subtitle'] as String : null,
    );
  }

  /// Favori kaydının kimliği.
  final String id;

  /// Hedef türü ([FavoriteType] kodu).
  final String type;

  /// Hedefin kimliği: aç/kapa bununla yapılır.
  final String targetId;

  /// Hedefin adı; hedef silinmişse null ("Artık yayında değil").
  final String? name;

  final DateTime? createdAt;

  /// Uygulamadaki sayfası. Hedef yayında değilse ya da uygulamada sayfası yoksa (eğitmen, branş) null: satır açılmaz.
  final AppLink? link;

  /// Hedef vatandaşa görünür mü (`yayindaMi`; eski sunucuda adın gelmesi). Değilse kart soluk, "Artık yayında değil".
  final bool published;

  /// Kartın küçük görseli (tesis ve programda; 400 px varyant), yoksa null → türün ikonu.
  final String? imageUrl;

  /// Alt bilgi: tesiste adres, programda "kategori · tesis", eğitmende branşlar (`altBilgi`).
  final String? subtitle;

  /// Yalnız program: kayıt durumu (kart rozeti; site `KayitDurumRozeti`).
  final RegistrationStatus? registration;
}
