import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../data/target_puzzle.dart';
import 'target_icons.dart';

/// Izgaranın altındaki yönlendirme satırı: kurulan işlem ("75 × ?") ve sıradaki adım ("Şimdi ikinci sayıya dokun");
/// kural dışı denemede kırmızı zeminde ikonla kısa açıklama (ekran okuyucuya hemen okunur).
class StatusLine extends StatelessWidget {
  const StatusLine({super.key, this.first, this.op, this.error});

  /// Seçili ilk sayı.
  final int? first;
  final TargetOp? op;
  final TargetRule? error;

  static String errorText(AppLocalizations l, TargetRule rule) => switch (rule) {
    TargetRule.negative => l.gameTargetErrNegative,
    TargetRule.zero => l.gameTargetErrZero,
    TargetRule.notWhole => l.gameTargetErrNotWhole,
  };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final err = error;
    final Widget content;
    final String label;
    if (err != null) {
      label = errorText(l, err);
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(AppIcons.info, size: 18, color: p.errorText),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              style: AppTypography.body(14, weight: FontWeight.w800, color: p.errorText, height: 1.3),
            ),
          ),
        ],
      );
    } else {
      final a = first;
      final o = op;
      final hint = a == null ? l.gameTargetHintNumber : (o == null ? l.gameTargetHintOp : l.gameTargetHintSecond);
      final expression = a == null ? null : (o == null ? Fmt.number(a) : '${Fmt.number(a)} ${o.symbol} ?');
      label = [if (a != null) Fmt.number(a), if (o != null) targetOpName(l, o), hint].join(', ');
      content = Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 2,
        children: [
          if (expression != null) Text(expression, style: AppTypography.number(20, color: p.ink, height: 1.2)),
          Text(
            hint,
            textAlign: TextAlign.center,
            style: AppTypography.body(14, weight: FontWeight.w700, color: p.mut, height: 1.3),
          ),
        ],
      );
    }
    return Semantics(
      container: true,
      liveRegion: err != null,
      label: label,
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: err != null ? p.errorSoft : p.sf2,
            borderRadius: BorderRadius.circular(AppRadii.md),
          ),
          child: content,
        ),
      ),
    );
  }
}
