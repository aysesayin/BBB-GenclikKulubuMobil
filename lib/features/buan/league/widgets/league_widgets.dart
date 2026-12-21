import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_league.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/buan_icons.dart';
import '../../widgets/buan_ui.dart';
import '../view_model/league_view_model.dart';

/// Kural kartı: kupa karosu + lig kuralı ("Gümüş Lig · ilk 10 Altın Lig'e yükselir…"); lig ucu yokken tek satır açıklama.
class LeagueRulesCard extends StatelessWidget {
  const LeagueRulesCard({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.md)),
      child: Row(
        children: [
          IconTile(icon: BuanIcons.trophy, color: p.tile3, size: 34, radius: 12, iconSize: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// İlk üç: 2 · 1 · 3 sıralı podyum.
class LeaguePodium extends StatelessWidget {
  const LeaguePodium({super.key, required this.top});

  final List<BuanLeagueEntry> top;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ring = [p.cta, p.tile3, p.tile6];
    final avatar = [p.tile6, p.tile2, p.tile1];
    final order = [1, 0, 2].where((i) => i < top.length).toList();
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var k = 0; k < order.length; k++) ...[
          if (k > 0) const SizedBox(width: 10),
          Expanded(
            child: _Step(
              entry: top[order[k]],
              first: order[k] == 0,
              height: const [96.0, 70.0, 52.0][order[k]],
              ring: ring[order[k]],
              avatar: avatar[order[k]],
            ),
          ),
        ],
      ],
    );
    return Semantics(container: true, label: context.l10n.buanLeaguePodium, child: row);
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.entry, required this.first, required this.height, required this.ring, required this.avatar});

  /// null → boş koltuk.
  final BuanLeagueEntry entry;
  final bool first;
  final double height;
  final Color ring, avatar;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final size = first ? 76.0 : 62.0;
    final pts = Fmt.number(entry.points);
    final name = kvkkShortName(entry.name);
    return Semantics(
      label: context.l10n.buanLeagueRowSemantics(entry.rank, name, pts),
      excludeSemantics: true,
      child: Column(
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: avatar,
              shape: BoxShape.circle,
              border: Border.all(color: ring, width: 3),
            ),
            alignment: Alignment.center,
            child: Text(entry.initials, style: AppTypography.display(20, color: p.onTile)),
          ),
          const SizedBox(height: 6),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink),
          ),
          const SizedBox(height: 6),
          Text(
            pts,
            style: AppTypography.number(12, weight: FontWeight.w800, color: p.purT),
          ),
          // Sıralama haftalık puanla: sayı diğer ekranlardaki toplam bakiye değil.
          Text(
            context.l10n.ligThisWeek,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.body(11, weight: FontWeight.w800, color: p.mut),
          ),
          const SizedBox(height: 6),
          Container(
            height: height,
            padding: const EdgeInsets.only(top: 8),
            alignment: Alignment.topCenter,
            decoration: BoxDecoration(
              color: ring,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            ),
            // Kolay Modda (1.5) basamak yüksekliğine sığmayan sıra numarası küçülür, kırpılmaz.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('${entry.rank}', style: AppTypography.display(28, color: p.onTile)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bölge ayırıcısı: çizgi · ok · etiket · çizgi.
class LeagueZoneHeader extends StatelessWidget {
  const LeagueZoneHeader({super.key, required this.zone});

  final LeagueZone zone;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final (String label, Color c, String icon) = switch (zone) {
      LeagueZone.promotion => (l.buanLeagueZoneUp, p.grnT, BuanIcons.arrowUp),
      LeagueZone.safe => (l.buanLeagueZoneSafe, p.mut, BuanIcons.flat),
      LeagueZone.relegation => (l.buanLeagueZoneDown, p.pinkT, BuanIcons.arrowDown),
    };
    Widget line() => Expanded(child: Container(height: 2, color: c.withValues(alpha: .5)));
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            line(),
            const SizedBox(width: 8),
            AppIcon(icon, size: 14, color: c, strokeWidth: 3),
            const SizedBox(width: 8),
            Text(
              label,
              style: AppTypography.body(12, weight: FontWeight.w900, color: c),
            ),
            const SizedBox(width: 8),
            line(),
          ],
        ),
      ),
    );
  }
}

/// Liste satırı (4. sıradan itibaren).
class LeagueRow extends StatelessWidget {
  const LeagueRow({super.key, required this.entry});

  final BuanLeagueEntry entry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final av = [p.tile6, p.tile2, p.tile1, p.tile3, p.tile4, p.tile5][entry.rank % 6];
    final name = entry.isMe ? l.buanLeagueMeName(kvkkShortName(entry.name)) : kvkkShortName(entry.name);
    final pts = Fmt.number(entry.points);
    return Semantics(
      label: l.buanLeagueRowSemantics(entry.rank, name, pts),
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: entry.isMe ? p.purS : Colors.transparent, borderRadius: BorderRadius.circular(AppRadii.md)),
        child: Row(
          children: [
            SizedBox(
              width: 26,
              child: _Rank(rank: entry.rank, color: p.mut),
            ),
            const SizedBox(width: 12),
            _Avatar(initials: entry.initials, color: av),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink),
              ),
            ),
            const SizedBox(width: 8),
            Text(pts, style: AppTypography.number(14, color: p.purT)),
          ],
        ),
      ),
    );
  }
}

/// 26 px sütunda sıra numarası: büyük yazıda iki basamak alt satıra kırılmasın diye tek satır, sığmazsa küçülür.
class _Rank extends StatelessWidget {
  const _Rank({required this.rank, required this.color});

  final int rank;
  final Color color;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: Text('$rank', maxLines: 1, style: AppTypography.number(15, color: color)),
  );
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.initials, required this.color});

  final String initials;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    alignment: Alignment.center,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        initials,
        maxLines: 1,
        style: AppTypography.body(13, weight: FontWeight.w900, color: context.palette.onTile),
      ),
    ),
  );
}

/// Alt navigasyonun üstünde yapışkan "Sen" satırı: sağda bu haftaki puan, adın altında toplam puan ([total]) ve
/// yükselmeye kalan ([subtitle]).
class LeagueMeBar extends StatelessWidget {
  const LeagueMeBar({super.key, required this.me, this.total, this.subtitle});

  final BuanLeagueEntry me;

  /// Diğer ekranlardaki toplam puan; okunamadıysa null (satır çizilmez).
  final int? total;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final pts = Fmt.number(me.points);
    final notes = [if (total case final t?) l.ligTotal(Fmt.number(t)), ?subtitle];
    return Semantics(
      container: true,
      label: [l.buanLeagueRowSemantics(me.rank, l.buanLeagueMe, pts), ...notes].join('. '),
      excludeSemantics: true,
      child: Container(
        // Büyük yazıda satır içeriğe göre uzar (WCAG 1.4.4).
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: p.buanFill,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: p.buanShadow.withValues(alpha: .4), blurRadius: 24, offset: const Offset(0, 10))],
        ),
        child: Row(
          children: [
            SizedBox(
              width: 26,
              child: _Rank(rank: me.rank, color: p.onBuan),
            ),
            const SizedBox(width: 12),
            _Avatar(initials: me.initials, color: p.yelS),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.buanLeagueMe,
                    style: AppTypography.body(15, weight: FontWeight.w900, color: p.onBuan),
                  ),
                  for (final note in notes)
                    Text(
                      note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(11, weight: FontWeight.w800, color: p.onBuan),
                    ),
                ],
              ),
            ),
            // Koyu temada mor zemin açık: turkuaz puan 2,8:1 kalır, düz beyaz yazılır (WCAG 1.4.3).
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(pts, style: AppTypography.number(15, color: p.isDark ? p.onBuan : p.glow)),
                Text(
                  l.ligThisWeek,
                  style: AppTypography.body(11, weight: FontWeight.w800, color: p.onBuan),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
