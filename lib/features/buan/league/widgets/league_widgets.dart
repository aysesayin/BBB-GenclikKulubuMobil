import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_league.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/buan_icons.dart';
import '../../widgets/buan_ui.dart';
import '../view_model/league_view_model.dart';
import 'league_tiers.dart';

/// "Sıralama" başlığı ve sağında Genel / İlçem sekmeleri; büyük yazıda sekmeler alt satıra iner.
class LeagueListHeader extends StatelessWidget {
  const LeagueListHeader({super.key, required this.title, this.scope, this.onScope});

  final String title;

  /// null → sekme yok (katılmayan ya da başka ligi izleyen).
  final BuanLeagueScope? scope;
  final ValueChanged<BuanLeagueScope>? onScope;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Padding(
      // Sağda sekmenin kendi boşluğu (9) düşülür: yazısı listenin kenarıyla hizalı.
      padding: const EdgeInsetsDirectional.fromSTEB(20, 14, 11, 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Semantics(
              header: true,
              child: Text(title, style: AppTypography.sectionTitle.copyWith(color: context.palette.ink)),
            ),
          ),
          if (scope != null)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final s in BuanLeagueScope.values)
                  _ScopeTab(
                    label: s == BuanLeagueScope.global ? l.buanLeagueScopeGlobal : l.buanLeagueScopeDistrict,
                    selected: s == scope,
                    onTap: () => onScope?.call(s),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Altı çizili sekme: seçili olan renk, kalınlık ve çizgiyle belli.
class _ScopeTab extends StatelessWidget {
  const _ScopeTab({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Pressable(
      onTap: onTap,
      haptic: PressHaptic.selection,
      scale: PressScale.small,
      selected: selected,
      borderRadius: BorderRadius.circular(AppRadii.sm),
      child: Container(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
        padding: const EdgeInsets.symmetric(horizontal: 9),
        alignment: Alignment.center,
        // Sekme içeriği kadar geniş (Container hizalaması satırı doldurmasın).
        child: IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                label,
                textAlign: TextAlign.center,
                style: AppTypography.body(15, weight: selected ? FontWeight.w900 : FontWeight.w800, color: selected ? p.purT : p.mut),
              ),
              const SizedBox(height: 4),
              Container(
                height: 3,
                decoration: BoxDecoration(color: selected ? p.purT : Colors.transparent, borderRadius: BorderRadius.circular(2)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sıralama kartı: bütün satırlar tek zeminde; yükselme ve düşme sınırı tam yerinde tek satır.
class LeagueRanking extends StatelessWidget {
  const LeagueRanking({super.key, required this.vm, required this.league});

  final LeagueViewModel vm;
  final BuanLeague league;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final rows = league.entries;
    final children = <Widget>[];
    var divide = false;
    void add(Widget child, {required bool plain}) {
      if (divide && plain) {
        children.add(Divider(height: 1, thickness: 1, indent: 14, endIndent: 14, color: p.line.withValues(alpha: .6)));
      }
      children.add(child);
      divide = plain;
    }

    for (var i = 0; i < rows.length; i++) {
      final down = league.relegateTo;
      final up = league.promoteTo;
      if (down != null && vm.relegationStartsAt(i)) {
        add(LeagueZoneLine(text: l.ligDown(league.relegateCount, down), up: false), plain: false);
      }
      add(LeagueRow(entry: rows[i]), plain: !rows[i].isMe);
      if (up != null && vm.promotionEndsAt(i)) {
        add(LeagueZoneLine(text: l.ligUp(league.promoteCount, up), up: true), plain: false);
      }
    }
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.tile)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

/// Lig sınırı: "↑ İlk 10 Altın Lig'e çıkar" / "↓ Son 3 Bronz Lig'e düşer".
class LeagueZoneLine extends StatelessWidget {
  const LeagueZoneLine({super.key, required this.text, required this.up});

  final String text;
  final bool up;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = up ? p.grnT : p.pinkT;
    return Semantics(
      container: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 32),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        color: up ? p.grnS : p.pinkS,
        child: Row(
          children: [
            AppIcon(up ? BuanIcons.arrowUp : BuanIcons.arrowDown, size: 14, color: c, strokeWidth: 3),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: AppTypography.body(13, weight: FontWeight.w800, color: c),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sıralama satırı: sıra (ilk üçte madalya), baş harfler, ad, bu haftaki puan. Kişinin satırı mor zeminli.
class LeagueRow extends StatelessWidget {
  const LeagueRow({super.key, required this.entry});

  final BuanLeagueEntry entry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final me = entry.isMe;
    final name = me ? l.buanLeagueMeName(kvkkShortName(entry.name)) : kvkkShortName(entry.name);
    final pts = Fmt.number(entry.points);
    // Kendi düğümü: yoksa ekran okuyucu bütün sıralamayı tek parça okur.
    return Semantics(
      container: true,
      label: l.buanLeagueRowSemantics(entry.rank, name, pts),
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        color: me ? p.purS : null,
        child: Row(
          children: [
            _Rank(rank: entry.rank, color: me ? p.ink : p.mut),
            const SizedBox(width: 12),
            _Avatar(initials: entry.initials, url: entry.avatarUrl, color: me ? p.sf : p.purS),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body(15, weight: me ? FontWeight.w900 : FontWeight.w800, color: p.ink),
              ),
            ),
            const SizedBox(width: 8),
            Text(pts, style: AppTypography.number(15, color: me ? p.purT : p.ink)),
          ],
        ),
      ),
    );
  }
}

/// Sıra numarası: ilk üçte madalya. Büyük yazıda iki basamak kırılmasın diye tek satır, sığmazsa küçülür.
class _Rank extends StatelessWidget {
  const _Rank({required this.rank, required this.color});

  final int rank;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final medal = LeagueColors.ofRank(rank);
    return Container(
      width: 28,
      height: 28,
      padding: EdgeInsets.all(medal == null ? 0 : 4),
      alignment: Alignment.center,
      decoration: medal == null ? null : BoxDecoration(color: medal, shape: BoxShape.circle),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '$rank',
          maxLines: 1,
          style: AppTypography.number(medal == null ? 15 : 14, color: medal == null ? color : context.palette.onTile),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.initials, required this.color, this.url});

  static const double _size = 34;

  final String initials;
  final Color color;

  /// Profil görseli; yoksa, yüklenirken ve yüklenemezse baş harfler.
  final String? url;

  @override
  Widget build(BuildContext context) {
    final Widget fallback = Padding(
      padding: const EdgeInsets.all(4),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          initials,
          maxLines: 1,
          style: AppTypography.body(13, weight: FontWeight.w900, color: context.palette.purT),
        ),
      ),
    );
    return Container(
      width: _size,
      height: _size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: switch (url) {
        final url? when url.isNotEmpty => ClipOval(
          child: CachedNetworkImage(
            imageUrl: url,
            width: _size,
            height: _size,
            fit: BoxFit.cover,
            memCacheWidth: (2 * _size * MediaQuery.devicePixelRatioOf(context)).round(),
            placeholder: (_, _) => Center(child: fallback),
            errorWidget: (_, _, _) => Center(child: fallback),
          ),
        ),
        _ => fallback,
      },
    );
  }
}
