import 'package:flutter/material.dart';

import '../../../../data/models/games/game.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';

// TODO(yer tutucu): oyun ajanı bu ekranı gerçek oyunla değiştirecek.
class MathSprintView extends StatelessWidget {
  const MathSprintView({super.key, this.game});

  /// Katalogdaki oyun (derin bağlantıda null).
  final Game? game;

  @override
  Widget build(BuildContext context) => GameScaffold(title: context.l10n.gameNameMathSprint, body: const SizedBox.shrink());
}
