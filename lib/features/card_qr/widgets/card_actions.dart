import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import 'card_icons.dart';

/// Kartım eylemleri: QR'ın hemen altında yan yana "QR Oku" (tesis girişi / check-in, `tesis-girisi` → BU'AN puanı) ve
/// "QR Göster" (gişe görünümü: tam ekran, parlak QR). Kolay Mod: tam genişlik, alt alta.
/// "Cüzdana ekle · Yakında" çipi kart bilgilerinin altında ([WalletSoonChip]); mağaza derlemesinde (YAKINDA=false) çizilmez.
class CardActions extends StatelessWidget {
  const CardActions({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scan = AppButton.buan(label: l.cardScanCta, icon: CardIcons.scan, fontSize: 16, onPressed: () => context.push(Routes.qrScan));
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

  /// Cüzdan çipi gösterilsin mi (canlı mağaza derlemesinde YAKINDA=false → hayır). [live] test için.
  static bool showWallet({bool? live}) => !((live ?? ApiConfig.isLive) && !ApiConfig.showComingSoon);
}

/// "Cüzdana ekle" henüz yok: pasif görünümlü çip + "Yakında" rozeti (ölü buton yerine).
// TODO(varsayım): Apple/Google Wallet pass'i backend'den (.pkpass / JWT) gelince gerçek buton olacak.
class WalletSoonChip extends StatelessWidget {
  const WalletSoonChip({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Semantics(
      label: '${l.cardAddToWallet}, ${l.commonComingSoon}',
      excludeSemantics: true,
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: p.sf2,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: p.line, width: 1.5),
        ),
        // Yarım genişlikte etiket ve rozet yan yana sığmazsa rozet etiketin altına iner (etiket "Cü…" diye kesilmez).
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(AppIcons.wallet, size: 18, color: p.mut, strokeWidth: 2.2),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    l.cardAddToWallet,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut),
                  ),
                ),
              ],
            ),
            TagBadge(label: l.commonComingSoon, background: p.yelS, foreground: p.onTile, fontSize: 11),
          ],
        ),
      ),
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
