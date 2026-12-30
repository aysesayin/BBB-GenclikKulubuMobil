import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import 'game_card_info.dart';

/// Kart çipinin görünümü.
enum GameChipTone { neutral, success, record }

/// Küçük bilgi çipi: ikon + metin ("Günlük", "✓ Bugün oynandı", "🏆 En iyi 18,42 sn"). Dar yerde metin satır kırar.
class GameMetaChip extends StatelessWidget {
  const GameMetaChip({super.key, required this.label, required this.icon, this.tone = GameChipTone.neutral});

  final String label;
  final String icon;
  final GameChipTone tone;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (Color bg, Color fg) = switch (tone) {
      GameChipTone.neutral => (p.sf2, p.mut),
      GameChipTone.success => (p.successSoft, p.successText),
      GameChipTone.record => (p.yelS, p.ink),
    };
    return Container(
      constraints: const BoxConstraints(minHeight: 24),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadii.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 13, color: fg, strokeWidth: tone == GameChipTone.success ? 3 : 2.4),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: AppTypography.body(11.5, weight: FontWeight.w800, color: fg, height: 1.25),
            ),
          ),
        ],
      ),
    );
  }
}

/// "YENİ" rozeti (vurgu zemin: koyu temada kart yüzeyiyle karışmaz, iki temada da okunur).
class GameNewBadge extends StatelessWidget {
  const GameNewBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return TagBadge(
      label: context.upper(context.l10n.gameHubNew),
      background: p.cta,
      foreground: p.onCta,
      fontSize: 10.5,
      radius: 8,
    );
  }
}

/// Kartın çipleri: tempo (Günlük / Sınırsız), bugünün puanı alındı / bugün oynandı, rekor; yatay kartta "Yeni" de burada.
class GameMetaChips extends StatelessWidget {
  const GameMetaChips({super.key, required this.info, this.withNew = false});

  final GameCardInfo info;

  /// "Yeni" rozeti çiplerin başında (kapak küçükken).
  final bool withNew;

  bool get isEmpty => info.cadence == null && !info.earnedToday && !info.playedToday && info.best == null && !(withNew && info.isNew);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (withNew && info.isNew) const GameNewBadge(),
        if (info.cadence case final c?) GameMetaChip(label: c, icon: info.daily ? AppIcons.calendar : AppIcons.refresh),
        if (info.earnedToday) GameMetaChip(label: l.gameEarnedToday, icon: AppIcons.check, tone: GameChipTone.success),
        if (info.playedToday) GameMetaChip(label: l.gamePlayedToday, icon: AppIcons.check, tone: GameChipTone.success),
        if (info.best case final b?) GameMetaChip(label: b, icon: AppIcons.trophy, tone: GameChipTone.record),
      ],
    );
  }
}

/// Puanlı oyunun satırı: BU'AN rozeti, hak ve (bittiyse) yenilenme anı. Puansız oyunda çizilmez.
class GameRewardLine extends StatelessWidget {
  const GameRewardLine({super.key, required this.info});

  final GameCardInfo info;

  bool get isEmpty => info.reward == null && info.plays == null && info.next == null;

  @override
  Widget build(BuildContext context) {
    final meta = AppTypography.body(12, weight: FontWeight.w800, color: context.palette.mut);
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // Wrap çocuğa tüm genişliği verir: rozet içeriği kadar kalsın diye satırda.
        if (info.reward case final r?)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [BuanPointsBadge(points: r, minWidth: 48, height: 22, fontSize: 12)],
          ),
        if (info.plays case final s?) UnbrokenText(s, style: meta),
        if (info.next case final s?) UnbrokenText(s, style: meta),
      ],
    );
  }
}
