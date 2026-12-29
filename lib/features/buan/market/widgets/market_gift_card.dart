import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_reward.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/gift_goal_store.dart';
import 'gift_look.dart';
import 'market_tones.dart';

/// Kartın altındaki özel not: panelin limit metni ya da "ilk N kişi" kampanyası; tükenen hediyede "Tükendi". Düz stok
/// ve kişi başı sınır kartta yazılmaz (hediye sayfasında var).
String rewardStockNote(AppLocalizations l, BuanReward r) {
  if (r.soldOut) return l.buanMarketSoldOut;
  if (r.limitNote case final s? when s.isNotEmpty) return s;
  if (r.firstN != null && r.firstNLeft != null) return l.buanMarketFirstN(r.firstN!, r.firstNLeft!);
  return '';
}

/// Görselin köşesindeki etiket: panelin etiketi ("Popüler"), yoksa son 1–2 adet için "Son N".
String? rewardTag(AppLocalizations l, BuanReward r) {
  if (r.soldOut) return null;
  if (r.tag case final t? when t.isNotEmpty) return t;
  final left = r.remaining;
  return left != null && left > 0 && left <= 2 ? l.buanMarketLastN(left) : null;
}

/// Pazarın büyük ürün kartı (M2 tasarımı, 29 Ara 2026): kenarlıksız, büyük görsel karosu, ad, fiyat ve bakiyeye göre
/// ilerleme ("%17") ya da "Alabilirsin". Yan yana kartlardan birinin adı iki satırsa ([anyWraps]) hepsi iki satırlık yer
/// tutar ([twoLineName]), fiyatlar aynı hizada kalır. Tek sütunda ([wide]) karo daha basıktır. Kolay Modda ad ve fiyat büyür.
class MarketGiftCard extends StatelessWidget {
  const MarketGiftCard({super.key, required this.reward, required this.balance, required this.onTap, this.wide = false, this.twoLineName = false});

  final BuanReward reward;
  final int balance;
  final VoidCallback onTap;
  final bool wide, twoLineName;

  static const _radius = 18.0;

  /// Adın iki yanındaki boşluk.
  static const _inset = 2.0;

  static TextStyle _nameStyle(BuildContext context) =>
      AppTypography.body(context.easyMode ? 17 : 14, weight: FontWeight.w800, height: 1.3, color: context.palette.ink);

  /// [width] genişliğindeki kartlarda adı tek satıra sığmayan var mı.
  static bool anyWraps(BuildContext context, Iterable<BuanReward> items, double width) {
    final style = _nameStyle(context);
    return items.any((r) => UnbrokenText.minWidthOf(context, r.title, style: style, maxLines: 1, minScale: 1) > width - _inset * 2);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final easy = context.easyMode;
    final soldOut = reward.soldOut;
    final affordable = !soldOut && reward.price <= balance;
    final percent = GiftGoalStore.percent(balance, reward.price);
    final note = rewardStockNote(l, reward);
    final tag = rewardTag(l, reward);
    final status = soldOut
        ? null
        : affordable
        ? l.buanMarketCanGet
        : l.a11yBuanTaskProgress(percent);
    final nameStyle = _nameStyle(context);
    final twoLines = MediaQuery.textScalerOf(context).scale(nameStyle.fontSize!) * nameStyle.height! * 2;
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(_radius),
      semanticLabel: l.buanMarketCardSemantics(
        reward.title,
        Fmt.number(reward.price),
        [?tag, ?status, if (note.isNotEmpty) note].join(', '),
      ),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: wide ? 2 : 1.17,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(_radius),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    GiftArt(reward: reward, iconSize: 72),
                    if (tag != null)
                      PositionedDirectional(
                        start: 10,
                        top: 10,
                        end: 10,
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TagBadge(label: tag, fontSize: 11, radius: 8),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(_inset, 10, _inset, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(minHeight: twoLineName ? twoLines : 0),
                    // İki sütunda büyük yazıda uzun sözcük harf ortasından bölünmez, sığacak kadar küçülür.
                    child: UnbrokenText(reward.title, style: nameStyle),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      BuanCoin(size: easy ? 19 : 16),
                      const SizedBox(width: 6),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            Fmt.number(reward.price),
                            style: AppTypography.number(easy ? 19 : 16, weight: FontWeight.w900, color: soldOut ? p.mut : p.ink),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (soldOut)
                    Text(l.buanMarketSoldOut, style: AppTypography.body(12, weight: FontWeight.w900, color: p.pinkT))
                  else if (affordable)
                    Text(l.buanMarketCanGet, style: AppTypography.body(12, weight: FontWeight.w900, color: p.grnT))
                  else
                    Row(
                      children: [
                        Expanded(
                          child: GiftProgressBar(
                            value: percent / 100,
                            track: p.isDark ? p.line : const Color(0xFFE7E3EC),
                            fill: marketAccent(p),
                            height: 4,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(l.buanGoalPercent(percent), style: AppTypography.number(12, weight: FontWeight.w800, color: p.mut)),
                      ],
                    ),
                  if (note.isNotEmpty && !soldOut) ...[
                    const SizedBox(height: 4),
                    Text(note, style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
