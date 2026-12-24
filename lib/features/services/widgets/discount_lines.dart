import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/models/services/benefits.dart';
import '../../../l10n/l10n.dart';
import 'svc_format.dart';

/// İndirim satırının adı: personel indirimi uygulamanın dilinde, diğerleri yöneticinin yazdığı adla (site
/// `basvuru` özeti); ad gelmezse genel "İndirim".
String discountLineLabel(BuildContext c, DiscountLine line) {
  if (line.isStaff) return c.l10n.pprStaffDiscount;
  return line.name.isEmpty ? c.l10n.svcDiscountLine : line.name;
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
