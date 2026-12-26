import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/opportunities/opportunity.dart';
import '../../../l10n/l10n.dart';

/// Fırsat kartlarında ortak görsel kurallar (ton, stok metni). Görsel sahnesi: `DealArt`.
extension OppTone on AppPalette {
  /// API `tone` 1–6 → pastel karo.
  Color tone(int t) => tiles[(t - 1).clamp(0, 5)];
}

extension OppTexts on AppLocalizations {
  String claimTypeLabel(ClaimType t) => switch (t) {
    ClaimType.code => oppTypeCode,
    ClaimType.qr => oppTypeQr,
    ClaimType.pnr => oppTypePnr,
  };

  /// "Tükendi" ya da "Kalan: 120 / 500"; stok sınırsızsa ya da sayı gizliyse null: ne yazı ne çubuk çizilir.
  String? stockLabel(Opportunity o) => switch ((o.stockRemaining, o.stockTotal)) {
    _ when o.soldOut => oppSoldOut,
    (final left?, final total?) => oppStockLeft(Fmt.number(left), Fmt.number(total)),
    _ => null,
  };

  String filterLabel(OpportunityFilter f) => switch (f) {
    OpportunityFilter.popular => oppFilterPopular,
    OpportunityFilter.nearby => oppFilterNearby,
    OpportunityFilter.newest => oppFilterNew,
    OpportunityFilter.ending => oppFilterEnding,
    OpportunityFilter.favorites => oppFilterFavorites,
  };

  /// "12 Ekim’de" — Türkçe bulunma eki ay adına göre (ARB `select`).
  String dateLoc(DateTime d) => oppDateLoc(d.day, 'm${d.month}');

  /// Kategori adı: canlı kategori kimliği (`ULASIM` …) yerelleştirilir; bilinmeyen kimlikte (mock) verilen ad.
  String categoryLabel(String id, String fallback) {
    final name = oppCategoryName(id.toLowerCase());
    return name.isEmpty ? fallback : name;
  }
}

/// Görsel alanındaki logo karosu (48 / 64 px). İş ortağının logosu ([imageUrl]) varsa çizilir; yoksa ya da
/// yüklenemezse kısaltma ([text]) yazılır.
class OppLogoTile extends StatelessWidget {
  const OppLogoTile({
    super.key,
    required this.text,
    this.imageUrl,
    this.size = 48,
    this.radius = 16,
    this.fontSize = 12,
    this.shadow = true,
  });

  final String text;
  final String? imageUrl;
  final double size, radius, fontSize;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Büyük yazıda kısaltma karoya sığacak kadar küçülür, kesilmez (WCAG 1.4.4).
    final monogram = Padding(
      padding: const EdgeInsets.all(4),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          text,
          maxLines: 1,
          style: AppTypography.body(fontSize, weight: FontWeight.w900, color: p.onTile),
        ),
      ),
    );
    final url = imageUrl;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: p.paper,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: p.line),
        boxShadow: shadow ? [BoxShadow(color: p.onTile.withValues(alpha: .12), blurRadius: 10, offset: const Offset(0, 4))] : null,
      ),
      alignment: Alignment.center,
      // Logo karonun içinde kenar boşluğuyla, oranı bozulmadan durur (kare olmayan logolar da sığar).
      child: url == null || url.isEmpty
          ? monogram
          : Padding(
              padding: EdgeInsets.all(size * .14),
              child: CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.contain,
                // Logo küçük kutuda gösterilir; kaynak çözünürlükte çözmek bellek/CPU harcar.
                memCacheWidth: (size * .72 * MediaQuery.devicePixelRatioOf(context)).round(),
                placeholder: (_, _) => monogram,
                errorWidget: (_, _, _) => monogram,
              ),
            ),
    );
  }
}
