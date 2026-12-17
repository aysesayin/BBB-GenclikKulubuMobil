import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../l10n/l10n.dart';
import '../data/hunt_themes.dart';

/// Temanın ekrandaki adı.
String huntThemeName(AppLocalizations l, HuntTheme t) => switch (t) {
  HuntTheme.sport => l.gameHuntThemeSport,
  HuntTheme.music => l.gameHuntThemeMusic,
  HuntTheme.science => l.gameHuntThemeScience,
  HuntTheme.tech => l.gameHuntThemeTech,
  HuntTheme.nature => l.gameHuntThemeNature,
  HuntTheme.bursa => l.gameHuntThemeBursa,
  HuntTheme.kitchen => l.gameHuntThemeKitchen,
  HuntTheme.screen => l.gameHuntThemeScreen,
  HuntTheme.career => l.gameHuntThemeCareer,
  HuntTheme.travel => l.gameHuntThemeTravel,
  HuntTheme.gaming => l.gameHuntThemeGaming,
  HuntTheme.social => l.gameHuntThemeSocial,
  HuntTheme.animals => l.gameHuntThemeAnimals,
  HuntTheme.jobs => l.gameHuntThemeJobs,
  HuntTheme.transport => l.gameHuntThemeTransport,
  HuntTheme.school => l.gameHuntThemeSchool,
  HuntTheme.art => l.gameHuntThemeArt,
  HuntTheme.feelings => l.gameHuntThemeFeelings,
  HuntTheme.weather => l.gameHuntThemeWeather,
  HuntTheme.space => l.gameHuntThemeSpace,
  HuntTheme.produce => l.gameHuntThemeProduce,
  HuntTheme.home => l.gameHuntThemeHome,
  HuntTheme.fashion => l.gameHuntThemeFashion,
  HuntTheme.party => l.gameHuntThemeParty,
};

/// Bulunan kelimenin rengi: kapsül dolgusu ([fill], harfin altında; yazı `ink` ile okunur) ve kenarı ([edge]).
typedef HuntColor = ({Color fill, Color edge});

/// Kelime renkleri: paletteki turkuazın ([AppPalette.tealB]) aynı doygunluk ve açıklıkta yedi tonu (çember üzerinde
/// eşit aralıklı, art arda gelenler birbirinden uzak). Dolgu tonun yüzey ([AppPalette.sf]) üstüne karışmış opak
/// hâlidir: kesişen kapsüller renk yığmaz, harf karşıtlığı (açıkta koyu, koyuda açık `ink`) her hücrede aynı kalır.
/// Koyu temada koyu temanın turkuazından türer.
List<HuntColor> huntColors(AppPalette p) {
  final base = HSLColor.fromColor(p.tealB);
  const order = [0, 3, 6, 2, 5, 1, 4];
  final alpha = p.isDark ? .40 : .30;
  return [
    for (final s in order)
      () {
        final hue = base.withHue((base.hue + s * 360 / 7) % 360).toColor();
        return (fill: Color.alphaBlend(hue.withValues(alpha: alpha), p.sf), edge: hue);
      }(),
  ];
}

/// Seçim (sürüklerken ya da ilk harfe dokununca) ve ipucu renkleri.
({Color fill, Color edge}) huntSelectColor(AppPalette p) =>
    (fill: Color.alphaBlend(p.teal.withValues(alpha: .16), p.sf), edge: p.teal);

({Color fill, Color edge}) huntHintColor(AppPalette p) =>
    (fill: Color.alphaBlend(p.yel.withValues(alpha: .28), p.sf), edge: p.yel);

/// Tanıtım ikonu: ilk harften son harfe çekilen çapraz ok (24×24).
const huntDragIcon = 'M5 19L19 5M10 5h9v9M4 14h.01M9 19h.01';
