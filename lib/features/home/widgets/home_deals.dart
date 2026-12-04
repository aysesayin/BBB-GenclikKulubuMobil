import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/home/home_items.dart';
import '../../../l10n/l10n.dart';
import '../home_links.dart';

/// "Sana Özel Fırsatlar": 262 px yatay kartlar.
///
/// [HomeDeals.comingSoon]: fırsat backend'i gelene dek (canlı) ilk tasarımdaki aynı kart — renkli üst bant, sol üstte
/// rozet ("Yakında"), sağda logo kutusu (etiket ikonu), marka satırında "İş ortakları", başlıkta kısa açıklama, kalan
/// gün satırının yerinde "Çok yakında" (sahte marka/indirim yok). Dokununca "Çok yakında" sayfası açılır.
class HomeDeals extends StatelessWidget {
  const HomeDeals({super.key, required List<HomeDeal> this.deals});

  const HomeDeals.comingSoon({super.key}) : deals = null;

  /// null → tek "Yakında" kartı.
  final List<HomeDeal>? deals;

  @override
  Widget build(BuildContext context) {
    final items = deals;
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title: context.l10n.homeDealsTitle, onAction: () => context.go(Routes.opportunities)),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: items == null
                    ? const [_DealCard.soon()]
                    : [for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(width: 12), _DealCard(deal: items[i])]],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DealCard extends StatelessWidget {
  const _DealCard({required HomeDeal this.deal});

  const _DealCard.soon() : deal = null;

  /// null → "Yakında" kartı.
  final HomeDeal? deal;

  /// "Yakında" kartının tonu: tasarımdaki ilk kartın mavisi.
  static const soonTone = 3;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final d = deal;
    final blob =
        '<svg viewBox="0 0 262 90"><path d="M160 -10c50 0 110 20 105 60s-50 50-95 45-55-30-50-60 5-45 40-45z" '
        'fill="${p.paper.hex}" fill-opacity=".35"/></svg>';
    final badge = d == null ? l.commonComingSoon : d.badge;
    final brand = d == null ? l.homeSoonDealBrand : d.brand;
    final title = d == null ? l.homeSoonDealTitle : d.title;
    return SizedBox(
      width: 262,
      child: AppCard(
        padding: EdgeInsets.zero,
        clip: true,
        semanticLabel: d == null ? l.homeSoonItemSemantics(l.homeDealsTitle) : '${d.brand}, ${d.title}',
        onTap: () => context.push(d == null ? Routes.comingSoon : Routes.opportunity(d.id)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 90,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(child: ColoredBox(color: toneColor(p, d?.tone ?? soonTone))),
                  Positioned.fill(child: SvgArt(blob, fit: BoxFit.cover)),
                  if (badge.isNotEmpty) Positioned(left: 12, top: 12, child: TagBadge(label: badge)),
                  Positioned(
                    right: 12,
                    bottom: -18,
                    child: Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: p.paper,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: p.line),
                      ),
                      child: d == null
                          ? AppIcon(AppIcons.tag, size: 20, color: p.onTile, strokeWidth: 2.2)
                          : Text(
                              d.logo,
                              maxLines: 1,
                              style: AppTypography.body(11, weight: FontWeight.w900, color: p.onTile),
                            ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    brand,
                    style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut),
                  ),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.only(right: 40),
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink, height: 1.25),
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (d?.daysLeft case final days?) DaysLeftLabel(days: days, color: p.pinkT) else _SoonLabel(noEnd: d != null),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kalan gün satırının ([DaysLeftLabel]) yerinde, aynı yazı ve ikonla "Çok yakında"; bitişi olmayan fırsatta
/// ([noEnd]) "Süresiz".
class _SoonLabel extends StatelessWidget {
  const _SoonLabel({this.noEnd = false});

  final bool noEnd;

  @override
  Widget build(BuildContext context) {
    final c = context.palette.pinkT;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIcon(AppIcons.clock, size: 14, color: c, strokeWidth: 2.4),
        const SizedBox(width: 4),
        Text(
          noEnd ? context.l10n.oppNoEndDate : context.l10n.comingSoonTitle,
          style: AppTypography.body(12, weight: FontWeight.w800, color: c),
        ),
      ],
    );
  }
}
