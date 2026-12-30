import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/games/game.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../../widgets/game_reward_note.dart' show earnableNow;
import '../view_model/merge_view_model.dart';

/// 2048 sürerken puan satırı: hedef ("256 karosunu yap", +5 BUAN); karo yapılınca kazanılan puan, puan gönderilemediyse
/// "Tekrar dene". Tahtada karo dünden duruyorsa yeni oyun gerektiğini söyler. Söyleyecek bir şey yoksa yer tutmaz.
class MergeGoal extends StatelessWidget {
  const MergeGoal({super.key, required this.vm, this.game});

  final MergeViewModel vm;
  final Game? game;

  @override
  Widget build(BuildContext context) {
    final line = _line(context);
    if (line == null) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.only(top: 10), child: line);
  }

  Widget? _line(BuildContext context) {
    final l = context.l10n;
    if ((game?.reward ?? 0) == 0 && vm.result == null) return null;
    if (vm.submitFailed) {
      return Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 4,
        children: [
          Text(
            l.gameWordSendFailed,
            style: AppTypography.body(13, weight: FontWeight.w800, color: context.palette.ink),
          ),
          AppButton.outline(label: l.commonRetry, size: AppButtonSize.small, onPressed: vm.retrySubmit),
        ],
      );
    }
    if (vm.submitting) return GameRuleHint(text: l.gameWordSending);
    if (vm.result case final r?) {
      if (r.awarded > 0) {
        return GameRuleHint(text: l.gameGoalMergeDone(vm.threshold, l.buanAmount(Fmt.signed(r.awarded))), done: true);
      }
      if (r.pending) return GameRuleHint(text: l.gameRewardPending);
      if (r.signInRequired) return GameRuleHint(text: l.gameRewardSignIn);
      return null;
    }
    final reward = earnableNow(game);
    if (reward <= 0) return null;
    if (vm.goalPassed) return GameRuleHint(text: l.gameGoalMergeNewGame(vm.threshold));
    return GameRuleHint(text: '${l.gameGoalMerge(vm.threshold)}: ${l.buanAmount(Fmt.signed(reward))}');
  }
}
