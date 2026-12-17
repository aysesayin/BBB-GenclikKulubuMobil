import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../where_scoring.dart';

/// Tur puanının görünümdeki derecesi (yalnız renk, ikon ve kısa söz; puan hesabı [WhereScoring]'de). Eşikler paylaşım
/// ızgarasıyla aynı: en az 750 yeşil, puanlı sarı, puansız gri.
enum WhereTier {
  /// Tam puan (250 m içinde).
  perfect,

  /// En az 750 puan.
  close,

  /// Puan aldı.
  near,

  /// Puan yok (5 km ve ötesi).
  far;

  static WhereTier of(int score) {
    if (score >= WhereScoring.maxPerRound) return perfect;
    if (score * 4 >= WhereScoring.maxPerRound * 3) return close;
    return score > 0 ? near : far;
  }

  /// Kısa söz ("Tam isabet!", "Çok yakın!" …).
  String label(AppLocalizations l) => switch (this) {
    perfect => l.gameWhereBullseye,
    close => l.gameWhereTierClose,
    near => l.gameWhereTierNear,
    far => l.gameWhereTierFar,
  };

  /// Derecenin ikonu (renk tek başına anlatmasın).
  String get icon => switch (this) {
    perfect => AppIcons.trophy,
    close => AppIcons.flame,
    near => AppIcons.pin,
    far => AppIcons.compass,
  };

  /// Yazı rengi (zeminde ≥ 4.5:1).
  Color text(AppPalette p) => switch (this) {
    perfect || close => p.successText,
    near => p.accentText,
    far => p.mut,
  };

  /// Rozet zemini.
  Color soft(AppPalette p) => switch (this) {
    perfect || close => p.successSoft,
    near => p.yelS,
    far => p.sf2,
  };

  /// Çubuk / çerçeve rengi.
  Color bar(AppPalette p) => switch (this) {
    perfect || close => p.success,
    near => p.yel,
    far => p.borderStrong,
  };
}
