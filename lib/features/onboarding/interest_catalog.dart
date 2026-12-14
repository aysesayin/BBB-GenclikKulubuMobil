import '../../data/models/auth/interest_option.dart';
import '../../l10n/l10n.dart';

/// İlgi alanı adları: canlı katalogda (`LiveInterestsService.catalog`) ad boş gelir, dildeki adı buradan yazılır.
/// Sunucudan (mock `/interests`) gelen seçenekte ad doluysa o gösterilir.
abstract final class InterestCatalog {
  /// Adı boş seçeneklere dildeki adı yazar; dolu ad olduğu gibi kalır.
  static List<InterestOption> localized(AppLocalizations l, List<InterestOption> options) => [
    for (final o in options) o.label.isNotEmpty ? o : o.copyWith(label: label(l, o.id)),
  ];

  static String label(AppLocalizations l, String id) => switch (id) {
    'int-spor' => l.onbInterestSport,
    'int-muzik' => l.onbInterestMusic,
    'int-teknoloji' => l.onbInterestTech,
    'int-doga' => l.onbInterestNature,
    'int-sanat' => l.onbInterestArt,
    'int-kariyer' => l.onbInterestCareer,
    'int-oyun' => l.onbInterestGames,
    'int-yemek' => l.onbInterestFood,
    'int-gezi' => l.onbInterestTravel,
    'int-gonullu' => l.onbInterestVolunteer,
    _ => id,
  };
}
