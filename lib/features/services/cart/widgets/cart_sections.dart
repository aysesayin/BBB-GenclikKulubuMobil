import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/benefits.dart';
import '../../../../data/models/services/cart.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/escort_badge.dart';
import '../../widgets/services_icons.dart';
import '../../widgets/svc_format.dart';
import 'cart_item_sent_sheet.dart';

/// Sepet kalemi kartı.
class CartItemCard extends StatelessWidget {
  const CartItemCard({super.key, required this.item});

  final CartItem item;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final start = item.start;
    final when = start == null ? '' : '${SvcFmt.dayMonth(context, start)} ${SvcFmt.time(context, start)}';
    final who = item.forSelf ? l.svcWhoSelf : item.participantName;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.lg)),
      child: Row(
        children: [
          IconTile(icon: SvcIcons.of(item.icon), color: SvcFmt.tile(p, item.tile), size: 52, radius: 16, iconSize: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink)),
                const SizedBox(height: 2),
                Text(l.svcPurchaseItemMeta(item.facilityName, when, who), style: AppTypography.body(12, color: p.mut)),
                if (item.waitlist || item.escort != Escort.none) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (item.waitlist) TagBadge(label: l.svcPurchaseWaitlistTag, background: p.yelS, foreground: p.warningText, fontSize: 11),
                      if (item.escort != Escort.none) EscortBadge(escort: item.escort, fontSize: 11),
                    ],
                  ),
                ],
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AppButton.text(
                    label: l.kytCartSent,
                    size: AppButtonSize.small,
                    expand: false,
                    onPressed: () => showCartItemSent(context, item.id),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(SvcFmt.price(context, item.price), style: AppTypography.number(16, color: p.ink)),
        ],
      ),
    );
  }
}

/// "Uygun indirimler" radyo satırı. [discount] null → "İndirim kullanma".
class DiscountOptionRow extends StatelessWidget {
  const DiscountOptionRow({super.key, required this.discount, required this.selected, required this.onTap});

  final EligibleDiscount? discount;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final d = discount;
    final enabled = d == null || d.usable;
    final title = d?.name ?? l.svcDiscountNone;
    final sub = switch (d) {
      null => '',
      EligibleDiscount(:final usable, :final validUntil) when usable =>
        validUntil == null ? l.svcDiscountApprovedNoDate : l.svcDiscountApproved(SvcFmt.shortDate(validUntil)),
      EligibleDiscount(status: DiscountStatus.pending) => l.svcDiscountPending,
      _ => l.svcDiscountUnavailable,
    };
    // Kullanılamayan indirim de dokunulur (İndirim Tanımla'ya götürür): tam renkli, radyo değil düğme; durum yazıyla
    // ("Kullanılamaz", "Onay bekliyor") ve kilit ikonuyla görünür (WCAG 1.4.3 / 4.1.2).
    final state = d?.status == DiscountStatus.pending ? l.a11yServicesDiscountPending : l.a11yServicesDiscountUnusable;
    final rate = d != null && d.rate > 0 ? l.svcDiscountRate('${d.rate}') : null;
    return Pressable(
      onTap: onTap,
      haptic: PressHaptic.selection,
      borderRadius: BorderRadius.circular(18),
      checked: enabled ? selected : null,
      inMutuallyExclusiveGroup: enabled,
      semanticLabel: enabled ? null : [title, ?rate, state, l.a11yServicesDiscountOpen].join(', '),
      child: ExcludeSemantics(
        excluding: !enabled,
        child: AnimatedContainer(
          duration: AppDurations.chip,
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: p.sf,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? p.teal : Colors.transparent, width: 2),
          ),
          child: Row(
            children: [
              if (enabled)
                _RadioDot(selected: selected)
              else
                SizedBox.square(dimension: 22, child: Center(child: AppIcon(AppIcons.lock, size: 18, color: p.mut))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink)),
                    if (sub.isNotEmpty) Text(sub, style: AppTypography.body(12, color: p.mut)),
                  ],
                ),
              ),
              if (rate != null) Text(rate, style: AppTypography.body(14, weight: FontWeight.w900, color: enabled ? p.grnT : p.mut)),
            ],
          ),
        ),
      ),
    );
  }
}

class _RadioDot extends StatelessWidget {
  const _RadioDot({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedContainer(
      duration: AppDurations.chip,
      width: 22,
      height: 22,
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: selected ? p.teal : p.borderStrong, width: 2)),
      alignment: Alignment.center,
      child: selected ? Container(width: 12, height: 12, decoration: BoxDecoration(color: p.teal, shape: BoxShape.circle)) : null,
    );
  }
}

/// "Bakiyemi kullan" anahtarı (özet kartının içinde): kullanılabilir bakiye ve bu kayıtta kullanılacak tutar.
class BalanceToggle extends StatelessWidget {
  const BalanceToggle({super.key, required this.balance, required this.used, required this.value, required this.onChanged});

  /// Programın kurumunda kullanılabilen bakiye ve bu kayıtta kullanılacak kısmı (0 = kullanılmayacak).
  final num balance, used;
  final bool value;

  /// null → onay sürüyor, değiştirilemez.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final amount = SvcFmt.money(context, balance);
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 8, 10),
        decoration: BoxDecoration(color: p.tealS, borderRadius: BorderRadius.circular(18)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: UnbrokenText(l.svcBalanceUse, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink)),
                ),
                Switch.adaptive(value: value, onChanged: onChanged),
              ],
            ),
            UnbrokenText(
              used > 0 ? l.svcBalanceUsed(amount, SvcFmt.money(context, used)) : l.svcBalanceNotUsed(amount),
              style: AppTypography.body(12, color: p.ink),
            ),
          ],
        ),
      ),
    );
  }
}
