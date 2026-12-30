import 'package:flutter/foundation.dart';

import '../../../../data/models/games/game.dart';
import '../../data/game_records.dart';
import 'game_category.dart';

/// Oyunlar sayfasının ızgara bölümü: kategoriler ve süzgeçten geçen oyunlar.
///
/// Kurallar: oynanamayan oyun hiç çizilmez; süzgeçte yalnız katalogda oynanabilir oyunu olan kategoriler çıkar, ikiden
/// azsa süzgeç gösterilmez.
@immutable
class GameHubSections {
  const GameHubSections({
    required this.games,
    required this.categories,
    required this.category,
  });

  factory GameHubSections.of(
    List<Game> catalog, {
    required bool Function(Game game) playable,
    GameCategory? category,
  }) {
    final all = [
      for (final g in catalog)
        if (playable(g)) g,
    ];
    final categories = [
      for (final c in GameCategory.values)
        if (all.any((g) => GameCategory.of(g.kind) == c)) c,
    ];
    // Katalog yenilenip seçili kategori kalmadıysa "Tümü".
    final selected = categories.contains(category) ? category : null;
    final shown = [
      for (final g in all)
        if (selected == null || GameCategory.of(g.kind) == selected) g,
    ];
    return GameHubSections(
      games: List.unmodifiable(shown),
      categories: List.unmodifiable(categories),
      category: selected,
    );
  }

  /// Izgarada çizilecek oyunlar (katalog sırasıyla).
  final List<Game> games;

  /// Süzgeçteki kategoriler ("Tümü" hariç).
  final List<GameCategory> categories;

  /// Geçerli seçim (null = Tümü).
  final GameCategory? category;

  bool get showFilter => categories.length >= 2;
}

/// Kişisel özet şeridinin sayıları (yalnız cihazdaki kayıtlardan; veri yoksa 0 → şeritte gösterilmez).
@immutable
class GameHubStats {
  const GameHubStats({required this.playedToday, required this.records});

  factory GameHubStats.of(
    Iterable<Game> catalog, {
    required bool Function(String gameId) playedToday,
    required GameRecord? Function(String gameId) recordOf,
    required DateTime now,
  }) {
    final ids = {for (final g in catalog) g.id};
    var today = 0, records = 0;
    for (final id in ids) {
      final r = recordOf(id);
      // Kazanılmamış satrancın kaydı (0 galibiyet) rekor değil.
      if (r != null && (r.best > 0 || id != GameIds.chess)) records++;
      if (playedToday(id) || (r?.playedOn(now) ?? false)) today++;
    }
    return GameHubStats(playedToday: today, records: records);
  }

  /// Bugün bitirilen farklı oyun sayısı (günlük bulmacalar günün kaydından, sınırsız oyunlar rekor kaydından).
  final int playedToday;

  /// Kişisel rekoru olan oyun sayısı.
  final int records;
}
