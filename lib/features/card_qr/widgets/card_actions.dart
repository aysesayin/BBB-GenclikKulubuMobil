import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import 'card_icons.dart';

/// Kartım eylemleri: kartın hemen altında yan yana "QR Oku" (çerçeveli; tesis girişi, `tesis-girisi` → BU'AN puanı) ve
/// "QR Göster" (sarı; gişe görünümü: tam ekran, parlak QR). Kolay Mod: tam genişlik, alt alta.
class CardActions extends StatelessWidget {
  const CardActions({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scan = AppButton(
      label: l.cardScanCta,
      icon: CardIcons.scan,
      fontSize: 16,
      variant: AppButtonVariant.outlineLine,
      onPressed: () => context.push(Routes.qrScan),
    );
    final show = AppButton(label: l.cardShowQr, icon: CardIcons.qrSmall, fontSize: 16, onPressed: () => context.push(Routes.turnstile));
    if (context.easyMode) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [scan, const SizedBox(height: 10), show]);
    }
    return Row(
      children: [
        Expanded(child: scan),
        const SizedBox(width: 10),
        Expanded(child: show),
      ],
    );
  }
}

/// "Parlaklık arttı" çipi (başlık sağı).
class BrightChip extends StatelessWidget {
  const BrightChip({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(16)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(CardIcons.sun, size: 16, color: p.mut, strokeWidth: 2.4),
          const SizedBox(width: 6),
          Text(
            label,
            style: AppTypography.body(12, weight: FontWeight.w900, color: p.mut),
          ),
        ],
      ),
    );
  }
}
