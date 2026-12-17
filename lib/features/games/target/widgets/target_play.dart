import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../view_model/target_view_model.dart';
import 'number_grid.dart';
import 'op_pad.dart';
import 'status_line.dart';
import 'step_list.dart';
import 'target_board.dart';
import 'target_icons.dart';

/// Oyun alanı: hedef kartı, sayı ızgarası, yönlendirme satırı, işlem düğmeleri, Geri al / Baştan, adımlar ve "Pes et".
/// Titreşim dokunuşun sonucuna göre: seçim, birleşme (orta), kural dışı (hata + sallanma), isabet (güçlü).
class TargetPlay extends StatelessWidget {
  const TargetPlay({super.key, required this.vm});

  final TargetViewModel vm;

  void _tapNumber(BuildContext context, int slot) {
    switch (vm.tapNumber(slot)) {
      case TargetTap.selected || TargetTap.deselected:
        GameFeedback.select();
      case TargetTap.combined:
        GameFeedback.correct();
        final l = context.l10n;
        context.announce(
          '${targetStepSpoken(l, vm.steps.last)}. ${targetProximity(l, nearest: vm.nearest, target: vm.target)}',
        );
      case TargetTap.invalid:
        GameFeedback.wrong();
      case TargetTap.won:
        GameFeedback.win();
      case TargetTap.ignored:
        break;
    }
  }

  Future<void> _giveUp(BuildContext context) async {
    GameFeedback.tap();
    final ok = await AppSheet.show<bool>(context, builder: (_) => const _GiveUpSheet());
    if (ok ?? false) await vm.giveUp();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final selected = vm.selected;
    final steps = vm.steps;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TargetBoard(target: vm.target, nearest: vm.nearest),
        const SizedBox(height: 16),
        GameShake(
          trigger: vm.invalidCount,
          child: NumberGrid(
            slots: vm.slots,
            selected: selected,
            made: vm.madeSlots,
            popSlot: vm.lastInto,
            popKey: steps.length,
            onTap: (i) => _tapNumber(context, i),
          ),
        ),
        const SizedBox(height: 12),
        StatusLine(first: selected == null ? null : vm.slots[selected], op: vm.op, error: vm.error),
        const SizedBox(height: 12),
        OpPad(selected: vm.op, enabled: selected != null, onTap: vm.chooseOp),
        const SizedBox(height: 14),
        _UndoRow(
          onUndo: vm.canUndo
              ? () {
                  GameFeedback.tap();
                  vm.undo();
                }
              : null,
          onRestart: vm.canUndo
              ? () {
                  GameFeedback.tap();
                  vm.restart();
                }
              : null,
        ),
        if (steps.isNotEmpty) ...[
          const SizedBox(height: 16),
          StepList(title: l.gameTargetSteps, steps: steps, target: vm.target),
        ],
        const SizedBox(height: 10),
        AppButton.text(label: l.gameTargetGiveUp, icon: TargetIcons.flag, onPressed: () => unawaited(_giveUp(context))),
      ],
    );
  }
}

/// Geri al + Baştan: yan yana; dar ekranda / büyük yazıda alt alta.
class _UndoRow extends StatelessWidget {
  const _UndoRow({required this.onUndo, required this.onRestart});

  final VoidCallback? onUndo, onRestart;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final undo = AppButton.outline(label: l.gameTargetUndo, icon: TargetIcons.undo, onPressed: onUndo);
    final restart = AppButton.outline(label: l.gameTargetRestart, icon: AppIcons.refresh, onPressed: onRestart);
    return LayoutBuilder(
      builder: (context, c) {
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        if (c.maxWidth / 2 < 150 * scale) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [undo, const SizedBox(height: 10), restart],
          );
        }
        return Row(
          children: [
            Expanded(child: undo),
            const SizedBox(width: 10),
            Expanded(child: restart),
          ],
        );
      },
    );
  }
}

/// "Pes et" onayı: oyun biter, çözüm gösterilir. true → onaylandı.
class _GiveUpSheet extends StatelessWidget {
  const _GiveUpSheet();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(l.gameTargetGiveUpTitle, style: AppTypography.display(24, color: p.ink)),
        ),
        const SizedBox(height: 8),
        Text(l.gameTargetGiveUpBody, style: AppTypography.body(15, color: p.mut, height: 1.4)),
        const SizedBox(height: 22),
        AppButton(
          label: l.gameTargetGiveUpConfirm,
          size: AppButtonSize.medium,
          onPressed: () => Navigator.of(context).pop(true),
        ),
        const SizedBox(height: 10),
        AppButton.outline(label: l.gameTargetGiveUpCancel, onPressed: () => Navigator.of(context).pop(false)),
      ],
    );
  }
}
