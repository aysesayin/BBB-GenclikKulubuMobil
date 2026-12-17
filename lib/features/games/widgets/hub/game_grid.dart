import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../data/models/games/game.dart';

/// Kartı kuran işlev: [wide] tek sütunluk yatay kart, değilse ızgara kartı ([coverHeight] kapak yüksekliği).
typedef GameCardBuilder = Widget Function(Game game, {required bool wide, required double coverHeight});

/// Oyun ızgarası: telefonda 2, geniş ekranda (yatay telefon, tablet) 3 sütun; aynı satırdaki kartlar eşit boyda.
/// Kolay Modda, büyük yazıda (≥ 1.3) ya da çok dar alanda tek sütun yatay kartlar.
class GameGrid extends StatelessWidget {
  const GameGrid({super.key, required this.games, required this.cardOf});

  final List<Game> games;
  final GameCardBuilder cardOf;

  static const gap = 12.0;

  /// Tek sütun mu (Kolay Mod ya da büyük yazı)? Sağlayıcısız testte yalnız yazı ölçeğine bakılır.
  static bool singleColumn(BuildContext context) =>
      (Provider.of<UiPrefsController?>(context)?.easyMode ?? false) || MediaQuery.textScalerOf(context).scale(10) >= 13;

  /// Genişliğe göre sütun sayısı.
  static int columnsFor(double width) => width >= 560 ? 3 : 2;

  @override
  Widget build(BuildContext context) {
    final single = singleColumn(context);
    return LayoutBuilder(
      builder: (context, c) {
        if (single || c.maxWidth < 280) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < games.length; i++)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
                  child: cardOf(games[i], wide: true, coverHeight: 0),
                ),
            ],
          );
        }
        final cols = columnsFor(c.maxWidth);
        final colWidth = (c.maxWidth - gap * (cols - 1)) / cols;
        final cover = (colWidth * .6).clamp(84.0, 132.0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var start = 0; start < games.length; start += cols)
              Padding(
                padding: EdgeInsets.only(top: start == 0 ? 0 : gap),
                // Satırdaki kartlar en uzununun boyunda (içerik üstte, altta boşluk).
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var j = 0; j < cols; j++) ...[
                        if (j > 0) const SizedBox(width: gap),
                        Expanded(
                          child: start + j < games.length
                              ? cardOf(games[start + j], wide: false, coverHeight: cover)
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
