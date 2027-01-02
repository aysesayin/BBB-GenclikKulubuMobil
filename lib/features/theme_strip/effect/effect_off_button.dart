import 'package:flutter/material.dart';

import '../../../core/utils/a11y.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../theme_strip_controller.dart';

/// Şeridin sağ üst köşesinde süs efektini kapatan düğme: 24 görünür, 48 dokunma alanı (şerit izin verdiği kadar).
/// Tercih cihazda kalır; sonraki zamanlamada efekt yeniden açılır.
class EffectOffButton extends StatelessWidget {
  const EffectOffButton({super.key, required this.controller, required this.ground, required this.ink});

  final ThemeStripController controller;
  final Color ground, ink;

  static const touch = 48.0;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Pressable(
      overlay: false,
      semanticLabel: l.themeStripEffectOff,
      onTap: () {
        context.announce(l.themeStripEffectOffDone);
        controller.turnOffEffect();
      },
      child: SizedBox(
        width: touch,
        child: Align(
          alignment: AlignmentDirectional.topEnd,
          child: Container(
            width: 24,
            height: 24,
            margin: const EdgeInsets.all(4),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: ground, shape: BoxShape.circle, border: Border.all(color: ink)),
            child: AppIcon(AppIcons.close, size: 12, color: ink),
          ),
        ),
      ),
    );
  }
}
