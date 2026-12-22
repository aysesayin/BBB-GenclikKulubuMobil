import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/opportunities/opportunity.dart';
import '../../../l10n/l10n.dart';
import 'opp_style.dart';

/// C1 fırsat kartı: 1050×360 görsel alanı (indirim rozeti sol üst, tip rozeti sağ üst), logo karosu,
/// "12 gün kaldı ▬▬ Son 40 kod" satırı (stok çubuğu ortada), favori kalbi gövdenin sağında.
/// Kolay Mod: başlık 18 px; büyük yazı sığsın diye kalan gün/stok tek satır, çubuk altında.
class DealCard extends StatelessWidget {
  const DealCard({super.key, required this.deal, required this.now, required this.onTap, required this.onFavorite});

  final Opportunity deal;
  final DateTime now;
  final VoidCallback onTap;
  final VoidCallback onFavorite;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final easy = context.easyMode;
    final days = deal.daysLeft(now);
    final urgent = deal.isEndingSoon(now);
    final stock = l.stockLabel(deal);
    final left = days == null ? l.oppNoEndDate : l.daysLeft(days);
    final meta = l.oppMetaLine(left, stock);
    // Bitmek üzere olan fırsat yalnız renkle değil alev simgesiyle de belli olur (WCAG 1.4.1).
    final clock = urgent ? AppIcons.flame : AppIcons.clock;
    final bar = AppProgressBar(value: deal.stockRatio, color: deal.isLowStock ? p.hotFill : p.primary, semanticsValue: stock);
    return Stack(
      children: [
        AppCard(
          radius: AppRadii.card,
          padding: EdgeInsets.zero,
          clip: true,
          onTap: onTap,
          semanticLabel: [
            if (deal.isPopular) l.oppFilterPopular,
            l.oppCardSemantics(deal.brand, deal.title, deal.discountLabel, left, stock),
          ].join('. '),
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DealImage(deal: deal),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Transform.translate(
                        offset: const Offset(0, -38),
                        child: OppLogoTile(text: deal.logoText, imageUrl: deal.logoUrl),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Padding(
                          // Sağdaki kalp butonuna yer.
                          padding: const EdgeInsetsDirectional.only(end: 30),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                deal.locationLabel.isEmpty ? deal.brand : '${deal.brand} · ${deal.locationLabel}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                deal.title,
                                style: AppTypography.body(easy ? 18 : 16, weight: FontWeight.w800, height: 1.25, color: p.ink),
                              ),
                              const SizedBox(height: 8),
                              if (easy) ...[
                                Row(
                                  children: [
                                    AppIcon(clock, size: 14, color: urgent ? p.pinkT : p.mut, strokeWidth: 2.4),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        meta,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.body(14, weight: FontWeight.w800, color: urgent ? p.pinkT : p.mut),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                bar,
                              ] else
                                Row(
                                  children: [
                                    AppIcon(clock, size: 14, color: urgent ? p.pinkT : p.mut, strokeWidth: 2.4),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        left,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTypography.body(12, weight: FontWeight.w800, color: urgent ? p.pinkT : p.mut),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(child: bar),
                                    const SizedBox(width: 10),
                                    Text(
                                      stock,
                                      maxLines: 1,
                                      softWrap: false,
                                      style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        PositionedDirectional(
          end: 10,
          bottom: 50,
          child: FavoriteButton(active: deal.isFavorite, onTap: onFavorite),
        ),
      ],
    );
  }
}

/// Kartın 1050×360 görsel alanı. İş ortağı görseli yoksa (ya da yüklenene dek) kategoriye göre canlı sahne.
class DealImage extends StatelessWidget {
  const DealImage({super.key, required this.deal});

  final Opportunity deal;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final art = DealArt(tone: deal.tone, category: deal.categoryId, label: deal.discountLabel, seed: deal.id);
    return AspectRatio(
      aspectRatio: 1050 / 360,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Afiş yüklenene dek ton zemini; sahnenin bilet çentiklerinden görünmesin diye aynı biçimde kesilir.
          ClipPath(
            clipper: const DealTicketClipper(DealArtLayout.card),
            child: ColoredBox(color: p.tone(deal.tone)),
          ),
          // Afiş tam genişlik; kaynak çözünürlüğünde değil ekran genişliğinde çözülsün (bellek/jank).
          if (deal.imageUrl case final url?)
            CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              memCacheWidth: (MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context)).round(),
              placeholder: (_, _) => art,
              errorWidget: (_, _, _) => art,
            )
          else
            art,
          Positioned(left: 14, top: 14, child: TagBadge(label: deal.discountLabel, fontSize: 15, radius: 12)),
          Positioned(
            right: 14,
            top: 14,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                TagBadge(
                  label: context.l10n.claimTypeLabel(deal.claimType),
                  fontSize: 11,
                  background: p.paper.withValues(alpha: .88),
                  foreground: p.onTile,
                ),
                if (deal.isPopular) ...[
                  const SizedBox(height: 6),
                  TagBadge(label: context.l10n.oppFilterPopular, fontSize: 11, background: p.hotFill, foreground: p.onHot),
                ],
              ],
            ),
          ),
          // Kasada QR'lı fırsatta okutunca kazanılan BU'AN.
          if (deal.buanReward > 0)
            Positioned(
              left: 14,
              bottom: 14,
              child: TagBadge(
                label: context.l10n.buanAmount(Fmt.signed(deal.buanReward)),
                fontSize: 12,
                background: p.purS,
                foreground: p.purT,
              ),
            ),
        ],
      ),
    );
  }
}

/// 44 px kalp butonu; dolu → sıcak pembe. [background] → beyaz daire (görsel üstünde).
class FavoriteButton extends StatelessWidget {
  const FavoriteButton({super.key, required this.active, required this.onTap, this.background, this.activeColor});

  final bool active;
  final VoidCallback onTap;
  final Color? background, activeColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = active ? (activeColor ?? p.hotFill) : (activeColor ?? p.mut);
    // Dokunma eylemi ve açık / kapalı durumu düğmenin kendi düğümünde; klavyeyle de odaklanır (WCAG 4.1.2, 2.1.1).
    return Pressable(
      onTap: onTap,
      haptic: PressHaptic.selection,
      scale: PressScale.small,
      circle: true,
      toggled: active,
      semanticLabel: active ? context.l10n.oppFavoriteRemove : context.l10n.oppFavoriteAdd,
      child: ExcludeSemantics(
        child: Container(
          width: AppSpacing.minTouch,
          height: AppSpacing.minTouch,
          decoration: BoxDecoration(
            color: background,
            shape: BoxShape.circle,
            boxShadow: background == null
                ? null
                : [BoxShadow(color: p.onTile.withValues(alpha: .15), blurRadius: 8, offset: const Offset(0, 2))],
          ),
          alignment: Alignment.center,
          child: AnimatedSwitcher(
            duration: AppDurations.fast,
            transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
            child: AppIcon(AppIcons.heart, key: ValueKey(active), size: 22, color: c, fill: active ? c : null, strokeWidth: 2.2),
          ),
        ),
      ),
    );
  }
}

/// Liste skeleton'ı (S1).
class DealCardSkeleton extends StatelessWidget {
  const DealCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) => AppCard(
    radius: AppRadii.card,
    padding: EdgeInsets.zero,
    clip: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AspectRatio(aspectRatio: 1050 / 360, child: SkeletonBox(radius: 0)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Row(
            children: [
              const SkeletonBox(width: 48, height: 48, radius: 16),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SkeletonBox(width: 120, height: 12),
                    const SizedBox(height: 8),
                    SkeletonBox(width: MediaQuery.sizeOf(context).width * .5, height: 16),
                    const SizedBox(height: 10),
                    const SkeletonBox(height: 8),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
