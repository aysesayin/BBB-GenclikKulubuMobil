import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/older_view_model.dart';

/// Soru satırı. Gösterimde yerini aynı boyda ✓ "Doğru!" / ✕ "Yanlış!" alır; satır yüksekliği değişmez, kartlar oynamaz.
class OlderPrompt extends StatelessWidget {
  const OlderPrompt({super.key, required this.feedback, required this.strength, this.announcement});

  /// asking → yalnız soru.
  final OlderPhase feedback;

  /// 0 → soru, 1 → sonuç.
  final double strength;

  /// Ekran okuyucuya canlı bölge olarak hemen duyurulan metin; null → sonuç yazısı süs.
  final String? announcement;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final result = switch (feedback) {
      OlderPhase.correct => (l.gameOlderCorrect, p.successText, p.success, AppIcons.check),
      OlderPhase.wrong => (l.gameOlderWrong, p.errorText, p.error, AppIcons.close),
      OlderPhase.asking => null,
    };
    final t = result == null ? 0.0 : strength.clamp(0.0, 1.0);
    final announcement = this.announcement;
    return Stack(
      alignment: Alignment.center,
      children: [
        Opacity(
          opacity: 1 - t,
          child: Semantics(
            header: true,
            child: Text(l.gameOlderQuestion, textAlign: TextAlign.center, style: AppTypography.display(26, color: p.ink)),
          ),
        ),
        if (result case (final text, final color, final badge, final icon))
          Semantics(
            container: announcement != null,
            liveRegion: announcement != null,
            label: announcement,
            child: ExcludeSemantics(
              child: Opacity(
                opacity: t,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: badge, shape: BoxShape.circle),
                      child: AppIcon(icon, size: 15, color: p.sf, strokeWidth: 3),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(text, textAlign: TextAlign.center, style: AppTypography.display(26, color: color)),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// İki kart arasındaki "VS" ayracı: iki yanda ince çizgi, ortada koyu yuvarlak rozet (süs; ekran okuyucu okumaz,
/// yazı boyutuyla büyümez).
class OlderVersus extends StatelessWidget {
  const OlderVersus({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final line = Expanded(child: Container(height: 1.5, color: p.line));
    return SizedBox(
      height: 48,
      child: ExcludeSemantics(
        child: Row(
          children: [
            const SizedBox(width: 24),
            line,
            const SizedBox(width: 10),
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: p.ink, shape: BoxShape.circle, boxShadow: p.cardShadow),
              child: Text(
                context.l10n.gameOlderVersus,
                textScaler: TextScaler.noScaling,
                style: AppTypography.number(12, color: p.bg),
              ),
            ),
            const SizedBox(width: 10),
            line,
            const SizedBox(width: 24),
          ],
        ),
      ),
    );
  }
}
