import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/firm/firm.dart';
import '../../../l10n/l10n.dart';

/// Bölüm başlığı.
class FirmSectionTitle extends StatelessWidget {
  const FirmSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
    child: Semantics(
      header: true,
      child: Text(text, style: AppTypography.body(17, weight: FontWeight.w900, color: context.palette.ink)),
    ),
  );
}

/// Logo (yoksa logo metni) + firma adı + kısa açıklama.
class FirmHeader extends StatelessWidget {
  const FirmHeader({super.key, required this.firm});

  final FirmSummary firm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final initials = Text(
      firm.logoText.isNotEmpty ? firm.logoText : firm.name.characters.take(2).toString(),
      maxLines: 1,
      style: AppTypography.body(16, weight: FontWeight.w900, color: p.onTile),
    );
    return AppCard(
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: p.tile3, borderRadius: BorderRadius.circular(AppRadii.sm)),
            alignment: Alignment.center,
            child: firm.logoUrl == null
                ? initials
                // 56 px kutu için kaynağın tam çözünürlüğünü çözmemek adına genişliğe göre küçültülür.
                : CachedNetworkImage(
                    imageUrl: firm.logoUrl!,
                    fit: BoxFit.cover,
                    width: 56,
                    height: 56,
                    memCacheWidth: (2 * 56 * MediaQuery.devicePixelRatioOf(context)).round(),
                    errorWidget: (_, _, _) => initials,
                  ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(firm.name, style: AppTypography.body(18, weight: FontWeight.w900, color: p.ink)),
                const SizedBox(height: 2),
                Text(context.l10n.frmPanelSummary, style: AppTypography.body(13, weight: FontWeight.w600, color: p.mut)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Kasada okutma fırsatı: indirim, BU'AN ödülü, kalan stok ve "QR'ı göster".
class FirmOfferCard extends StatelessWidget {
  const FirmOfferCard({super.key, required this.offer, required this.onShowQr});

  final FirmOffer offer;
  final VoidCallback onShowQr;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(offer.title, style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (offer.discountLabel.isNotEmpty) TagBadge(label: offer.discountLabel, background: p.yelS, foreground: p.ink, fontSize: 12),
                if (offer.buanReward case final n? when n > 0)
                  TagBadge(label: l.frmBuanReward(Fmt.number(n)), background: p.purS, foreground: p.purT, fontSize: 12),
                if (offer.stockLeft case final n?) TagBadge(label: l.frmStockLeft(Fmt.number(n)), background: p.sf2, foreground: p.mut, fontSize: 12),
              ],
            ),
            const SizedBox(height: 12),
            AppButton(label: l.frmShowQr, icon: AppIcons.qr, size: AppButtonSize.medium, onPressed: onShowQr),
          ],
        ),
      ),
    );
  }
}

/// Günün kullanım satırı: fırsat, maskeli kişi adı, saat; eski kod ve BU'AN etiketleri.
class FirmUsageRow extends StatelessWidget {
  const FirmUsageRow({super.key, required this.usage});

  final FirmUsage usage;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final u = usage;
    final time = Fmt.time(u.usedAt.toLocal(), Localizations.localeOf(context).languageCode);
    return MergeSemantics(
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.line))),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(u.offerTitle, style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink)),
                  const SizedBox(height: 2),
                  Text([?u.personName, time].join(' · '), style: AppTypography.body(12, color: p.mut)),
                  if (u.legacyCode || (u.buanReward ?? 0) > 0) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      children: [
                        if (u.legacyCode) TagBadge(label: l.frmUsageLegacy, background: p.sf2, foreground: p.mut, fontSize: 11),
                        if (u.buanReward case final n? when n > 0)
                          TagBadge(label: l.frmBuanReward(Fmt.number(n)), background: p.purS, foreground: p.purT, fontSize: 11),
                      ],
                    ),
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
