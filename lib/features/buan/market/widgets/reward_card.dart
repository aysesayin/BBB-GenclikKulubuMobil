import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_reward.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/gift_goal_store.dart';
import 'gift_look.dart';

/// Kartın altındaki özel not: panelin limit metni ya da "ilk N kişi" kampanyası. Düz stok ve kişi başı sınır kartta
/// yazılmaz (hediye sayfasında var; son 1–2 adet karonun köşesinde "Son N"); tükenen hediyede "Tükendi".
String rewardStockNote(AppLocalizations l, BuanReward r) {
  if (r.soldOut) return l.buanMarketSoldOut;
  if (r.limitNote case final s? when s.isNotEmpty) return s;
  if (r.firstN != null && r.firstNLeft != null) return l.buanMarketFirstN(r.firstN!, r.firstNLeft!);
  return '';
}

/// Karonun köşesindeki etiket: panelin etiketi ("Popüler"), yoksa son 1–2 adet için "Son N".
String? rewardTag(AppLocalizations l, BuanReward r) {
  if (r.tag case final t? when t.isNotEmpty) return t;
  final left = r.remaining;
  if (left != null && left > 0 && left <= 2) return l.buanMarketLastN(left);
  return null;
}

/// Fiyat çipi: bakiye yetiyorsa mor dolgu, yetmiyorsa açık mor. Sabit min genişlik, satır kırmaz.
class RewardPriceChip extends StatelessWidget {
  const RewardPriceChip({super.key, required this.price, required this.affordable});

  final int price;
  final bool affordable;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return BuanPointsBadge(
      points: price,
      signed: false,
      minWidth: 72,
      height: 26,
      background: affordable ? p.buanFill : p.purS,
      foreground: affordable ? p.onBuan : p.purT,
    );
  }
}

/// Pazar kartı (A tasarımı): çizimli karo, ad, fiyat, bakiyeye göre ilerleme ("%17") ya da "Alabilirsin".
/// Normalde basamağın yatay şeridinde 156 px; Kolay Modda [large] tam genişlik.
class RewardCard extends StatelessWidget {
  const RewardCard({super.key, required this.reward, required this.balance, required this.onTap, this.large = false});

  final BuanReward reward;
  final int balance;
  final VoidCallback onTap;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final note = rewardStockNote(l, reward);
    final tag = rewardTag(l, reward);
    final affordable = reward.price <= balance;
    final percent = GiftGoalStore.percent(balance, reward.price);
    final status = reward.soldOut
        ? null
        : affordable
        ? l.buanMarketCanGet
        : l.a11yBuanTaskProgress(percent);
    final semantics = l.buanMarketCardSemantics(
      reward.title,
      Fmt.number(reward.price),
      [?tag, ?status, if (note.isNotEmpty) note].join(', '),
    );
    return AppCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      clip: true,
      semanticLabel: semantics,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: large ? 130 : 96,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GiftArt(reward: reward, iconSize: large ? 60 : 46),
                  if (tag != null)
                    PositionedDirectional(
                      start: 8,
                      top: 8,
                      end: 8,
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TagBadge(label: tag, fontSize: 11, radius: 8),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      // İki sütunda büyük yazıda uzun sözcük harf ortasından bölünmez, sığacak kadar küçülür.
                      child: UnbrokenText(
                        reward.title,
                        style: AppTypography.body(large ? 17 : 14, weight: FontWeight.w800, height: 1.25, color: p.ink),
                      ),
                    ),
                    const SizedBox(height: 8),
                    RewardPriceChip(price: reward.price, affordable: affordable && !reward.soldOut),
                    const SizedBox(height: 8),
                    if (reward.soldOut)
                      Text(
                        l.buanMarketSoldOut,
                        style: AppTypography.body(12, weight: FontWeight.w900, color: p.pinkT),
                      )
                    else if (affordable)
                      Text(
                        l.buanMarketCanGet,
                        style: AppTypography.body(12, weight: FontWeight.w900, color: p.grnT),
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            child: GiftProgressBar(value: percent / 100, track: p.sf2, fill: p.buanFill),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            l.buanGoalPercent(percent),
                            style: AppTypography.number(12, weight: FontWeight.w900, color: p.mut),
                          ),
                        ],
                      ),
                    if (note.isNotEmpty && !reward.soldOut) ...[
                      const SizedBox(height: 6),
                      Text(
                        note,
                        maxLines: 2,
                        style: AppTypography.body(11, weight: FontWeight.w800, color: p.mut),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
