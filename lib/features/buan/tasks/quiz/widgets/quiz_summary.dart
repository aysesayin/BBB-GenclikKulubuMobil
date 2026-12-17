import 'package:flutter/material.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/utils/formatters.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../../../../l10n/l10n.dart';

/// Quiz sonu: maskot + "4 / 5 doğru" + sonuç. Geçtiyse kazanılan BUAN (sunucunun yazdığı) ve bu dönem kalan hak;
/// geçemediyse eşik ve "hakkın kullanılmadı" bilgisi, "Yeniden dene".
class QuizSummary extends StatefulWidget {
  const QuizSummary({
    super.key,
    required this.correct,
    required this.total,
    required this.awarded,
    this.passed = true,
    this.passThreshold,
    this.pending = false,
    this.remaining,
    this.onRetry,
    this.onBack,
  });

  final int correct, total, awarded;
  final bool passed;

  /// Geçmek için gereken doğru sayısı (canlı `gecmeEsigi`); yoksa eşik metni yazılmaz.
  final int? passThreshold;

  /// Geçti ama puan henüz hesaba yazılamadı.
  final bool pending;

  /// Bu dönem kalan hak (geçtiyse gösterilir).
  final int? remaining;

  /// Geçemeyen denemede yeni yarışma (hak tüketilmedi).
  final VoidCallback? onRetry;
  final VoidCallback? onBack;

  @override
  State<QuizSummary> createState() => _QuizSummaryState();
}

class _QuizSummaryState extends State<QuizSummary> {
  @override
  void initState() {
    super.initState();
    if (widget.awarded > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showRewardToast(context, label: context.l10n.taskQuizToast, amount: widget.awarded);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final won = widget.awarded > 0;
    final threshold = widget.passThreshold;
    final notes = [
      if (widget.passed && widget.pending) l.taskQuizSummaryPending,
      if (widget.passed && !widget.pending && threshold != null) l.taskQuizSummaryPassed(threshold),
      if (widget.passed && widget.remaining != null) l.taskQuizSummaryRemaining(widget.remaining!),
      if (!widget.passed) l.taskQuizSummaryFailed(threshold ?? widget.total),
    ];
    final back = widget.onBack ?? () => Navigator.of(context).maybePop();
    return Stack(
      children: [
        Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                ExcludeSemantics(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 230,
                        height: 230,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(colors: [p.mint, p.mint.withValues(alpha: 0)], stops: const [.45, 1]),
                        ),
                      ),
                      Mascot(mood: won ? MascotMood.celebrate : MascotMood.happy, size: 160),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Semantics(
                  header: true,
                  child: Text(l.taskQuizSummaryTitle, textAlign: TextAlign.center, style: AppTypography.display(28, color: p.ink)),
                ),
                const SizedBox(height: 8),
                Text(
                  l.taskQuizSummaryScore(widget.correct, widget.total),
                  textAlign: TextAlign.center,
                  style: AppTypography.body(17, weight: FontWeight.w800, color: p.mut),
                ),
                const SizedBox(height: 12),
                if (won)
                  Semantics(
                    label: l.buanAmount(Fmt.signed(widget.awarded)),
                    excludeSemantics: true,
                    child: Text(l.buanAmount(Fmt.signed(widget.awarded)), style: AppTypography.number(40, color: p.buanFill)),
                  ),
                for (final n in notes) ...[
                  const SizedBox(height: 8),
                  Text(
                    n,
                    textAlign: TextAlign.center,
                    style: AppTypography.body(15, weight: FontWeight.w700, height: 1.4, color: p.ink),
                  ),
                ],
                const SizedBox(height: 28),
                if (!widget.passed && widget.onRetry != null) ...[
                  AppButton(label: l.taskQuizRetry, onPressed: widget.onRetry),
                  const SizedBox(height: 10),
                  AppButton(label: l.taskQuizSummaryBack, variant: AppButtonVariant.outlineInk, onPressed: back),
                ] else
                  AppButton(label: l.taskQuizSummaryBack, onPressed: back),
              ],
            ),
          ),
        ),
        Positioned.fill(child: IgnorePointer(child: CelebrationOverlay(play: won))),
      ],
    );
  }
}
