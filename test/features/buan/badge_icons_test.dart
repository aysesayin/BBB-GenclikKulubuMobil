import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_badge.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/buan_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/widgets/buan_icons.dart';
import 'package:flutter_test/flutter_test.dart';

/// Rozet ikonları: sitenin rozetlerde kullandığı katalog adlarının her biri kendi çizimine gider (28 Ara 2026: profil
/// vitrininde hepsi aynı parıltı, Rozetler sayfasında yarısı yıldız görünüyordu).
void main() {
  // Canlıdaki başlangıç rozetlerinin ikonları (web migration'ları BuanBaslangicRozetleri + BuanRozetSeviyeLigGenisletme).
  const siteBadgeIcons = [
    'star', 'clipboard', 'calendar', 'clock', 'users', 'pin', 'shield', 'tower', 'mic', 'heart', 'building',
    'compass', 'route', 'globe', 'camera', 'chat', 'ticket', 'steps', 'mountain', 'book', 'gamepad', 'coin',
  ];

  test('her site ikonu ayrı bir çizime gider; yıldız yalnız star, hediye hiçbirinde', () {
    final paths = {for (final k in siteBadgeIcons) k: BuanIcons.byKey(BuanMappers.badgeIcon(k))};
    for (final MapEntry(:key, :value) in paths.entries) {
      expect(value, isNot(BuanIcons.giftOpen), reason: key);
      if (key != 'star') expect(value, isNot(BuanIcons.star), reason: key);
    }
    expect(paths.values.toSet(), hasLength(siteBadgeIcons.length), reason: 'iki ikon aynı çizime düştü');
  });

  test('profil vitrini Rozetler sayfasıyla aynı ikon anahtarını taşır', () {
    for (final k in siteBadgeIcons) {
      final badge = BuanBadge(id: k, title: k, icon: BuanMappers.badgeIcon(k), tile: 1);
      expect(BuanMappers.featuredBadge(badge).icon, badge.icon, reason: k);
    }
  });
}
