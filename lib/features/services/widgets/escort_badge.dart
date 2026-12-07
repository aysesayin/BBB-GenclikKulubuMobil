import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/services/escort.dart';
import '../../../l10n/l10n.dart';

/// "Veli kaydı" / "Veli eşliğinde" etiketi (sepet kalemi ve başvuru kartı).
class EscortBadge extends StatelessWidget {
  const EscortBadge({super.key, required this.escort, this.fontSize = 12});

  final Escort escort;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return switch (escort) {
      Escort.none => const SizedBox.shrink(),
      Escort.parent => TagBadge(label: l.svcEscortParent, background: p.purS, foreground: p.purT, fontSize: fontSize),
      Escort.child => TagBadge(label: l.svcEscortChild, background: p.tealS, foreground: p.ink, fontSize: fontSize),
    };
  }
}
