import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../view_model/where_game_view_model.dart';
import 'where_tier.dart';

/// Oyunun üst şeridi: solda "Tur 2/5", sağda şimdiye dek toplanan puan çipi; altında tur sayısı kadar bölümlü çubuk.
/// Biten turun bölümü puanına göre renklenir (tam / çok yakın yeşil, puanlı sarı, puansız gri), oynanan tur turkuaz.
/// Renk tek başına bir şey anlatmaz: tur sayısı ve puan yazıyla da var.
class WhereRoundProgress extends StatelessWidget {
  const WhereRoundProgress({
    super.key,
    required this.index,
    required this.count,
    required this.revealed,
    this.results = const [],
    this.total,
  });

  final int index, count;

  /// Oynanan turun cevabı açıldı mı?
  final bool revealed;

  /// Biten (cevabı açılan) turlar, sırayla.
  final List<WhereRoundResult> results;

  /// Şimdiye dek toplanan puan; verilirse sağda çip.
  final int? total;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final sum = total;
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: p.tealS, shape: BoxShape.circle),
            child: AppIcon(AppIcons.pin, size: 16, color: p.teal, strokeWidth: 2.4),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(l.gameWhereRound(index + 1, count), style: AppTypography.number(16, color: p.ink)),
        ),
      ],
    );
    final chip = sum == null
        ? null
        : GameStatChip(
            icon: AppIcons.trophy,
            color: p.accentText,
            value: Fmt.number(sum),
            label: l.gameWherePointsUnit,
            semanticLabel: l.gameFrameStat(l.gameWhereTotal, Fmt.number(sum)),
          );
    final segments = ExcludeSemantics(
      child: _Segments(index: index, count: count, results: results),
    );
    // Üstte etiket ve puan (sığmazsa alt alta), altta tam genişlikte tur bölümleri.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [label, ?chip],
        ),
        const SizedBox(height: 10),
        segments,
      ],
    );
  }
}

/// Tur bölümleri: biten tur puan renginde, oynanan tur turkuaz (cevap açılınca puan rengine geçer), sıradakiler boş.
class _Segments extends StatelessWidget {
  const _Segments({required this.index, required this.count, required this.results});

  final int index, count;
  final List<WhereRoundResult> results;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dur = context.reduceMotion ? Duration.zero : const Duration(milliseconds: 260);
    final h = context.easyMode ? 10.0 : 8.0;
    Color colorOf(int i) {
      if (i < results.length) return WhereTier.of(results[i].score).bar(p);
      if (i == index) return p.primary;
      return p.sf2;
    }

    return Row(
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: AnimatedContainer(
              duration: dur,
              curve: Curves.easeOutCubic,
              height: h,
              decoration: BoxDecoration(
                color: colorOf(i),
                borderRadius: BorderRadius.circular(h),
                // Sıradaki turlar: boş yuva, ince çerçeve.
                border: i > index ? Border.all(color: p.line) : null,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
