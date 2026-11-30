import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/l10n.dart';
import '../router/routes.dart';
import 'app_button.dart';
import 'app_icons.dart';
import 'blob.dart';
import 'state_views.dart';

/// Canlı sistemde henüz karşılığı olmayan bölüm için tam sayfa (Fırsatlar, Kartım, BUAN, harita, oyunlar…).
/// Mock veri gösterilmez. Sekme kökünde [pushed] false: geri düğmesi yok, "Keşfet'e dön" var;
/// yığına itilmiş sayfada [pushed] true: üstte geri düğmesi.
class ComingSoonPage extends StatelessWidget {
  const ComingSoonPage({super.key, this.pushed = false});

  final bool pushed;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: BlobBackground(
          child: SafeArea(
            child: Column(
              children: [
                if (pushed)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: AppIconButton(
                        icon: AppIcons.back,
                        semanticLabel: context.l10n.commonBack,
                        onPressed: () => context.canPop() ? context.pop() : context.go(Routes.home),
                      ),
                    ),
                  ),
                Expanded(child: ComingSoonState(showBack: !pushed)),
              ],
            ),
          ),
        ),
      );
}
