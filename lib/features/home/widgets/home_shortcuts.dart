import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/home/home_items.dart';
import '../../../l10n/l10n.dart';
import '../home_links.dart';
import 'home_icons.dart';
import 'home_soon.dart';

/// 4 sütunlu kısayol ızgarası (satır arası 14, sütun arası 8). Canlıda karşılığı olmayan ekrana giden kısayol
/// tasarımdaki aynı karo + karonun alt kenarına binen "Yakında" etiketiyle çizilir (satır yüksekliği değişmez;
/// dokununca "Çok yakında" sayfası).
class HomeShortcuts extends StatelessWidget {
  const HomeShortcuts({super.key, required this.items});

  final List<HomeShortcut> items;

  static const columns = 4;

  @override
  Widget build(BuildContext context) {
    final shown = [for (final s in items) if (!isHiddenRoute(routeForLink(s.link))) s];
    final rows = <List<HomeShortcut>>[
      for (var i = 0; i < shown.length; i += columns) shown.sublist(i, (i + columns).clamp(0, shown.length)),
    ];
    return Semantics(
      container: true,
      label: context.l10n.homeShortcutsSemantics,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
        child: Column(
          children: [
            for (var r = 0; r < rows.length; r++) ...[
              if (r > 0) const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var c = 0; c < columns; c++) ...[
                    if (c > 0) const SizedBox(width: 8),
                    Expanded(child: c < rows[r].length ? _ShortcutItem(item: rows[r][c]) : const SizedBox.shrink()),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ShortcutItem extends StatelessWidget {
  const _ShortcutItem({required this.item});

  final HomeShortcut item;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final label = shortcutLabel(context.l10n, item);
    final soon = isSoonRoute(routeForLink(item.link));
    return Semantics(
      button: true,
      label: soon ? context.l10n.homeSoonItemSemantics(label) : label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.tile),
        onTap: () => openLink(context, item.link),
        child: Column(
          children: [
            Stack(
              alignment: Alignment.bottomCenter,
              clipBehavior: Clip.none,
              children: [
                IconTile(icon: HomeIcons.of(item.icon), color: toneColor(p, item.tone)),
                if (soon) const Positioned(bottom: -HomeSoonPill.overhang, child: HomeSoonPill()),
              ],
            ),
            const SizedBox(height: 6),
            // Büyük yazıda ad harf ortasından bölünmez ("Havuzla|r" olmaz); sözcük sığmazsa ad biraz küçülür.
            UnbrokenText(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body(12, weight: FontWeight.w800, color: p.ink, height: 1.15),
            ),
          ],
        ),
      ),
    );
  }
}

/// Uygulamanın kendi kısayolları (`app.*`, canlı akış) yerelleştirilir; panelden gelen etiket olduğu gibi kalır.
String shortcutLabel(AppLocalizations l, HomeShortcut s) => switch (s.id) {
  'app.map' => l.homeShortcutMap,
  'app.events' => l.homeShortcutEvents,
  'app.pools' => l.homeShortcutPools,
  'app.sportsSchools' => l.homeShortcutSportsSchools,
  'app.tennis' => l.homeShortcutTennis,
  'app.youthCenters' => l.homeShortcutYouthCenters,
  'app.games' => l.homeShortcutGames,
  'app.surveys' => l.homeShortcutSurveys,
  _ => s.label,
};
