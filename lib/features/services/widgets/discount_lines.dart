import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/models/services/benefits.dart';
import '../../../l10n/l10n.dart';
import 'svc_format.dart';

/// İndirim satırının adı: personel ve kardeş indirimi uygulamanın dilinde, diğerleri yöneticinin yazdığı adla (site
/// `basvuru` özeti); ad gelmezse genel "İndirim".
String discountLineLabel(BuildContext c, DiscountLine line) {
  if (line.isStaff) return c.l10n.pprStaffDiscount;
  if (line.isSibling) return c.l10n.pscSiblingDiscount;
  return line.name.isEmpty ? c.l10n.svcDiscountLine : line.name;
}

/// "Personel indirimi %20 + Kardeş indirimi %10" (site `ProgramSatinAlma` `indirimEtiketi`).
String discountTag(BuildContext c, DiscountPreview d) => [
  for (final line in DiscountPreview.mergeLines([d]))
    c.l10n.pscDiscountPercent(discountLineLabel(c, line), SvcFmt.percent(c, d.percentOf(line))),
].join(' + ');

/// Ücret: indirim varsa indirimsiz fiyat üstü çizili, yanında sunucunun indirimli fiyatı, altında indirimin adı ve
/// yüzdesi; yoksa düz fiyat. Ekran okuyucu "İndirimsiz ücret: … İndirimli ücret: …" okur.
class DiscountedPrice extends StatelessWidget {
  const DiscountedPrice({super.key, required this.price, this.discount, this.fontSize = 16, this.compact = false});

  final num price;
  final DiscountPreview? discount;
  final double fontSize;

  /// Dar yer (alt çubuk): başa yaslı; sığmazsa yalnız fiyat satırı küçülür, indirimin adı en çok iki satıra iner.
  final bool compact;

  /// [compact]'ta tek satır, sığmazsa küçülür; değilse olduğu gibi.
  Widget _fit(Widget child) =>
      compact ? FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: child) : child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final d = discount;
    final strong = AppTypography.body(fontSize, weight: FontWeight.w900, color: p.ink);
    if (d == null) return Semantics(liveRegion: true, child: _fit(Text(SvcFmt.price(context, price), style: strong)));
    final old = SvcFmt.price(context, price), now = SvcFmt.price(context, d.finalPrice), tag = discountTag(context, d);
    return Semantics(
      liveRegion: true,
      label: '${l.pscListPrice} $old, ${l.pscDiscountedPrice} $now, $tag',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: compact ? CrossAxisAlignment.start : CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          _fit(Wrap(
            spacing: 8,
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                old,
                style: AppTypography.body(fontSize - 2, weight: FontWeight.w700, color: p.mut)
                    .copyWith(decoration: TextDecoration.lineThrough, decorationColor: p.mut),
              ),
              Text(now, style: strong),
            ],
          )),
          if (tag.isNotEmpty)
            Text(
              tag,
              textAlign: compact ? TextAlign.start : TextAlign.end,
              maxLines: compact ? 2 : null,
              overflow: compact ? TextOverflow.ellipsis : null,
              style: AppTypography.body(13, weight: FontWeight.w800, color: p.grnT),
            ),
        ],
      ),
    );
  }
}

/// Kayıt özeti (site `basvuru` sayfası `ozet`): dönem ücreti, kendiliğinden uygulanan indirimler (`indirim/onizleme`)
/// ve toplam. Yalnız sunucu indirim döndürdüyse çizilir (ortak karar 0048); kesin tutar ödeme başlatılırken gelir.
class DiscountSummaryCard extends StatelessWidget {
  const DiscountSummaryCard({super.key, required this.fee, required this.lines, required this.total});

  final num fee, total;
  final List<DiscountLine> lines;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    Widget row(String k, String v, {Color? color}) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Expanded(child: Text(k, style: AppTypography.body(14, color: p.mut))),
              Text(v, style: AppTypography.number(14, color: color ?? p.ink)),
            ],
          ),
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.tile)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(l.pprSummaryTitle, style: AppTypography.display(17, color: p.ink))),
          const SizedBox(height: 12),
          row(l.pprTermFee, SvcFmt.money(context, fee)),
          for (final line in lines)
            row(discountLineLabel(context, line), l.svcMinus(SvcFmt.money(context, line.amount)), color: p.grnT),
          Container(
            padding: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
            child: Row(
              children: [
                Expanded(child: Text(l.pprTotal, style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink))),
                Text(SvcFmt.money(context, total), style: AppTypography.number(18, color: p.ink)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
