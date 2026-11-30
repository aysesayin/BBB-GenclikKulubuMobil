import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';

/// Keşfet'te gösterilecek içerik (duyuru, etkinlik, yakındaki yer) yokken: uykulu maskot + kısa açıklama +
/// gerçekten kullanılabilen hizmetlere iki kısayol. Demo veriyle doldurulmaz.
class HomeEmptyCard extends StatelessWidget {
  const HomeEmptyCard({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.lg)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Mascot(mood: MascotMood.sleepy, size: 64),
                const SizedBox(width: 14),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(l.homeEmptyTitle, style: AppTypography.display(22, height: 1.05, color: p.ink)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(l.homeEmptyMessage, style: AppTypography.body(14, color: p.mut, height: 1.4)),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: l.homeEmptyPools,
                    onPressed: () => context.push(Routes.pools),
                    size: AppButtonSize.medium,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    label: l.homeEmptySports,
                    onPressed: () => context.push(Routes.sportsSchools),
                    variant: AppButtonVariant.outlineInk,
                    size: AppButtonSize.medium,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
