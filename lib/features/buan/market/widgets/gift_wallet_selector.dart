import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_reward.dart';
import '../../../../l10n/l10n.dart';

/// "Kimin puanıyla?" (site `BuanHediyeAlDialog` `hediye-cuzdan` alanı): kendi puanı (varsayılan, ilk satır) ve
/// seçilebilir çocuk cüzdanları; her satırda harcanabilir BU'AN ya da "Bakiye okunamadı". Seçili çocuğun cüzdanı
/// yetmiyorsa uyarı, altında açıklama. Seçenek yoksa çağıran hiç çizmez.
class GiftWalletSelector extends StatelessWidget {
  const GiftWalletSelector({
    super.key,
    required this.ownSpendable,
    required this.children,
    required this.selectedChildId,
    required this.onSelect,
    this.notEnough = false,
    this.enabled = true,
  });

  /// Kendi harcanabilir BU'AN'ı; bilinmiyorsa null.
  final int? ownSpendable;
  final List<GiftChildWallet> children;

  /// null: kendi puanı.
  final String? selectedChildId;
  final ValueChanged<String?> onSelect;

  /// Seçili çocuk cüzdanının bakiyesi biliniyor ve yetmiyor.
  final bool notEnough;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    String balance(int? n) => n == null ? l.gwlUnreadable : l.gwlBalance(Fmt.number(n));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l.gwlTitle, style: AppTypography.display(20, color: p.ink)),
        ),
        const SizedBox(height: 8),
        _WalletOption(
          key: const ValueKey('gift-wallet-own'),
          title: l.gwlOwn,
          subtitle: balance(ownSpendable),
          selected: selectedChildId == null,
          onTap: enabled ? () => onSelect(null) : null,
        ),
        for (final c in children) ...[
          const SizedBox(height: 8),
          _WalletOption(
            key: ValueKey('gift-wallet-${c.childId}'),
            title: c.name,
            subtitle: balance(c.spendable),
            selected: selectedChildId == c.childId,
            onTap: enabled ? () => onSelect(c.childId) : null,
          ),
        ],
        if (notEnough) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              l.gwlNotEnough,
              style: AppTypography.body(13, weight: FontWeight.w800, color: p.warningText),
            ),
          ),
        ],
        const SizedBox(height: 8),
        Text(l.gwlNote, style: AppTypography.body(13, color: p.mut)),
      ],
    );
  }
}

class _WalletOption extends StatelessWidget {
  const _WalletOption({super.key, required this.title, required this.subtitle, required this.selected, required this.onTap});

  final String title, subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final radius = BorderRadius.circular(AppRadii.lg);
    return Pressable(
      onTap: onTap,
      haptic: PressHaptic.selection,
      borderRadius: radius,
      checked: selected,
      inMutuallyExclusiveGroup: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? p.purS : p.sf2,
          borderRadius: radius,
          border: Border.all(color: selected ? p.pur : p.line, width: 2),
        ),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? p.pur : null,
                  border: Border.all(color: selected ? p.pur : p.borderStrong, width: 2),
                ),
                alignment: Alignment.center,
                child: selected ? AppIcon(AppIcons.check, size: 13, color: p.sf, strokeWidth: 3.2) : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
