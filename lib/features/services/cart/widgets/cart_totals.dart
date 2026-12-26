import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/services/benefits.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/amount_line.dart';
import '../../widgets/discount_lines.dart';
import '../../widgets/svc_format.dart';

/// Ara toplam · İndirim (ya da sunucunun indirim dökümü) · Kupon kodu (varsa) · Bakiyemi kullan · Ödenecek.
class CartTotals extends StatelessWidget {
  const CartTotals({
    super.key,
    required this.subtotal,
    required this.discount,
    required this.total,
    this.couponCode = 0,
    this.discountLines = const [],
    this.balance = 0,
    this.balanceToggle,
  });

  final num subtotal, discount, total;

  /// Bakiyeden karşılanan tutar; 0 ise satır çizilmez.
  final num balance;

  /// "Bakiyemi kullan" anahtarı (kullanılabilir bakiye varsa), toplamın üstünde.
  final Widget? balanceToggle;

  /// Kupon kodu önizleme indirimi (onaylamada kesinleşir).
  final num couponCode;

  /// Kendiliğinden uygulanacak indirimler (`indirim/onizleme`): doluysa genel "İndirim" satırının yerine adlarıyla.
  final List<DiscountLine> discountLines;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    String minus(num v) => v > 0 ? l.svcMinus(SvcFmt.money(context, v)) : SvcFmt.money(context, 0);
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
      margin: const EdgeInsets.fromLTRB(20, 18, 20, 24),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.tile)),
      child: Column(
        children: [
          row(l.svcSubtotal, SvcFmt.money(context, subtotal)),
          if (discountLines.isEmpty)
            row(l.svcDiscountLine, minus(discount), color: p.grnT)
          else
            for (final line in discountLines) row(discountLineLabel(context, line), minus(line.amount), color: p.grnT),
          if (couponCode > 0) row(l.svcCouponCodeLine, minus(couponCode), color: p.grnT),
          if (balanceToggle case final toggle?) Padding(padding: const EdgeInsets.only(bottom: 10), child: toggle),
          if (balance > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AmountLine(label: l.svcBalanceLine, value: minus(balance), valueColor: p.grnT),
            ),
          Container(
            padding: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
            child: Row(
              children: [
                Expanded(child: Text(l.svcTotal, style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink))),
                Text(SvcFmt.money(context, total), style: AppTypography.number(18, color: p.ink)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
