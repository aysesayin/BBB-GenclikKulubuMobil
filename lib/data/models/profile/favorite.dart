import '../home/app_link.dart';

/// Favori hedef türleri (`FavoriHedefTipi`). Bilinmeyen tür sunucudaki koduyla gösterilir.
abstract final class FavoriteType {
  static const facility = 'TESIS';
  static const instructor = 'EGITMEN';
  static const program = 'PROGRAM';
  static const sportBranch = 'SPOR_DALI';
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
  });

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
}
