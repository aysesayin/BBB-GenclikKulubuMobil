import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/utils/formatters.dart';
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
///
/// Oyun bugünün turundaysa ve panel eşiği > 0 ise hedef kartının altında şart satırı ("Tur için hedefe 3 yakınlık
/// yeter"); en yakın sayı eşiğe girince satır bunu söyler ve "Pes et"in yerine "310 ile bitir" gelir (onaylı; gün doğru
/// sayılarak biter). Turda değilse oyun klasik: yalnız tam isabet.
class TargetPlay extends StatelessWidget {
  const TargetPlay({super.key, required this.vm, this.inTour = false});

  final TargetViewModel vm;

  /// Oyun bugünün Günün Turu'nda: eşik satırı ve "… ile bitir" yalnız o zaman.
  final bool inTour;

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
    final l = context.l10n;
    final ok = await AppSheet.show<bool>(
      context,
      builder: (_) => _ConfirmSheet(title: l.gameTargetGiveUpTitle, body: l.gameTargetGiveUpBody, confirm: l.gameTargetGiveUpConfirm),
    );
    if (ok ?? false) await vm.giveUp();
  }

  /// "310 ile bitir": onaylanınca gün doğru sayılarak biter (kazanma titreşimi).
  Future<void> _settle(BuildContext context) async {
    GameFeedback.tap();
    final l = context.l10n;
    final value = Fmt.number(vm.closest);
    final ok = await AppSheet.show<bool>(
      context,
      builder: (_) => _ConfirmSheet(title: l.gameTargetSettleTitle(value), body: l.gameTargetSettleBody, confirm: l.gameTargetSettleConfirm),
    );
    if (!(ok ?? false) || !vm.canSettle) return;
    GameFeedback.win();
    await vm.settle();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final selected = vm.selected;
    final steps = vm.steps;
    final rule = inTour && vm.threshold > 0;
    final settle = rule && vm.canSettle;
    final closest = Fmt.number(vm.closest);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TargetBoard(target: vm.target, nearest: vm.nearest),
        if (rule) ...[
          const SizedBox(height: 10),
          GameRuleHint(text: settle ? l.gameTargetRuleReached(closest) : l.gameTargetRule(Fmt.number(vm.threshold))),
        ],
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
        // Eşiğe girilince "Pes et" yerine "… ile bitir": pes etmek doğru sonucu boşa harcardı; çözüm bitince de görünür.
        if (settle)
          AppButton.outline(label: l.gameTargetSettle(closest), icon: AppIcons.check, onPressed: () => unawaited(_settle(context)))
        else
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

/// Günü bitiren eylemin onayı ("Pes et", "… ile bitir"): oyun biter, çözüm gösterilir. true → onaylandı.
class _ConfirmSheet extends StatelessWidget {
  const _ConfirmSheet({required this.title, required this.body, required this.confirm});

  final String title, body, confirm;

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
          child: Text(title, style: AppTypography.display(24, color: p.ink)),
        ),
        const SizedBox(height: 8),
        Text(body, style: AppTypography.body(15, color: p.mut, height: 1.4)),
        const SizedBox(height: 22),
        AppButton(
          label: confirm,
          size: AppButtonSize.medium,
          onPressed: () => Navigator.of(context).pop(true),
        ),
        const SizedBox(height: 10),
        AppButton.outline(label: l.gameTargetGiveUpCancel, onPressed: () => Navigator.of(context).pop(false)),
      ],
    );
  }
}
