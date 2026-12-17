import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/game_cards.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/hub/game_category.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/hub/game_cover_art.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

/// Kart kapakları: her oyunun çizimi flutter_svg ile hatasız çözülür (iki temada); her oyunun kendi motifi var;
/// aynı kategorideki iki oyun aynı rengi almaz.
void main() {
  final playable = [
    for (final k in GameKind.values)
      if (k != GameKind.other && k != GameKind.quiz) k,
  ];

  for (final (name, p) in [('açık', AppPalette.light), ('koyu', AppPalette.dark)]) {
    test('$name tema: her kapak çözülür', () async {
      for (final kind in GameKind.values) {
        final info = await vg.loadPicture(SvgStringLoader(gameCoverSvg(p, kind)), null);
        expect(info.size.width, 160, reason: '$kind');
        expect(info.size.height, 100, reason: '$kind');
        info.picture.dispose();
      }
    });
  }

  test('her oyunun kendi motifi var', () {
    final svgs = {for (final k in playable) gameCoverSvg(AppPalette.light, k)};
    expect(svgs, hasLength(playable.length));
  });

  test('aynı kategoride renkler farklı; tüm oyunlar arasında da tekrar yok', () {
    for (final p in [AppPalette.light, AppPalette.dark]) {
      final colors = {for (final k in playable) k: gameTileOf(p, k)};
      expect(colors.values.toSet(), hasLength(playable.length));
      for (final c in GameCategory.values) {
        final inCategory = [
          for (final e in colors.entries)
            if (GameCategory.of(e.key) == c) e.value,
        ];
        expect(inCategory.toSet(), hasLength(inCategory.length), reason: '$c');
      }
    }
  });
}
