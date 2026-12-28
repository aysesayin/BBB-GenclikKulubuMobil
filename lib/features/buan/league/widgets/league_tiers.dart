import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_league.dart';
import '../../../../l10n/l10n.dart';

/// Lig ve madalya renkleri: iki temada aynı, üzerlerindeki yazı `onTile` (≥ 4,5:1).
abstract final class LeagueColors {
  static const gold = Color(0xFFF5A800), silver = Color(0xFFA9B7C2), bronze = Color(0xFFCF8E5B);

  /// Merdivendeki sırayla (alttan üste) kademe renkleri; fazlası son rengi alır.
  static const _tiers = [bronze, silver, gold, Color(0xFF2BB3C0), Color(0xFFE0609A)];

  static Color ofTier(List<BuanLeagueTier> tiers, int? order) {
    final i = tiers.indexWhere((t) => t.order == order);
    return i < 0 ? gold : _tiers[i.clamp(0, _tiers.length - 1)];
  }

  /// İlk üçün madalyası; diğer sıralarda null.
  static Color? ofRank(int rank) => switch (rank) {
    1 => gold,
    2 => silver,
    3 => bronze,
    _ => null,
  };
}

/// Ligin amblemi: kendi renginde yıldızlı kalkan (süs, okunmaz).
class LeagueEmblem extends StatelessWidget {
  const LeagueEmblem({super.key, required this.color, this.size = 32});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final rim = Color.lerp(color, Colors.black, .22)!.hex;
    return SvgArt(
      '<svg viewBox="0 0 40 40"><path d="M20 2.5 35 8v12.5c0 8.6-6.2 14.4-15 17-8.8-2.6-15-8.4-15-17V8z" fill="$rim"/>'
      '<path d="M20 6 32 10.4v10c0 6.7-4.8 11.3-12 13.6-7.2-2.3-12-6.9-12-13.6v-10z" fill="${color.hex}"/>'
      '<path d="M20 12.2l2.5 5.1 5.6.8-4.1 3.9 1 5.6-5-2.7-5 2.7 1-5.6-4.1-3.9 5.6-.8z" fill="#FFFFFF"/></svg>',
      width: size,
      height: size,
    );
  }
}

/// Ligler penceresi (alttan): bütün kademeler en üstten aşağı, kuralları ve kişinin ligi. Seçilen kademenin
/// [BuanLeagueTier.order] değeri, vazgeçilirse null.
Future<int?> pickLeagueTier(BuildContext context, List<BuanLeagueTier> tiers, int? selected) => AppSheet.show<int>(
  context,
  builder: (ctx) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        child: Text(ctx.l10n.ligTiersLabel, style: AppTypography.display(24, color: ctx.palette.ink)),
      ),
      const SizedBox(height: 8),
      for (var i = tiers.length - 1; i >= 0; i--)
        _TierRow(
          tier: tiers[i],
          color: LeagueColors.ofTier(tiers, tiers[i].order),
          rules: [
            if (tiers[i].promoteCount > 0 && i < tiers.length - 1) ctx.l10n.ligUp(tiers[i].promoteCount, tiers[i + 1].name),
            if (tiers[i].relegateCount > 0 && i > 0) ctx.l10n.ligDown(tiers[i].relegateCount, tiers[i - 1].name),
          ],
          selected: tiers[i].order == selected,
        ),
    ],
  ),
);

class _TierRow extends StatelessWidget {
  const _TierRow({required this.tier, required this.color, required this.rules, required this.selected});

  final BuanLeagueTier tier;
  final Color color;
  final List<String> rules;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minTileHeight: 64,
      leading: LeagueEmblem(color: color, size: 40),
      title: Wrap(
        spacing: 8,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            l.buanLeagueTierOnly(tier.name),
            style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink),
          ),
          if (tier.mine) TagBadge(label: l.ligYours, background: p.purS, foreground: p.purT, fontSize: 12),
        ],
      ),
      subtitle: rules.isEmpty ? null : Text(rules.join('\n'), style: AppTypography.body(13, color: p.mut)),
      trailing: selected ? AppIcon(AppIcons.check, size: 20, color: p.teal, strokeWidth: 2.6) : null,
      selected: selected,
      onTap: () {
        Haptics.selection();
        Navigator.of(context).pop(tier.order);
      },
    );
  }
}
