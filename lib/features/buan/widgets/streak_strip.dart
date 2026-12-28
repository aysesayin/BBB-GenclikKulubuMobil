import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/buan/buan_wallet.dart';
import '../../../l10n/l10n.dart';

/// 7 günlük seri kartı (tasarım E · BUAN): ateş + "Serin N gün oldu" (+ bonus notu), altında gün adlı yedi daire.
/// Tamamlanan gün sarı dolu + ateş + yeşil onay işareti (fark yalnız renkte değil), bugün ink çerçeveli.
class StreakStrip extends StatelessWidget {
  const StreakStrip({super.key, required this.streak});

  final BuanStreak streak;

  /// Bonus notunun başlıkla yan yana kalması için gereken en dar genişlik (yazı ölçeği 1'de).
  static const double sideBonusMinWidth = 240;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final locale = Localizations.localeOf(context).languageCode;
    final st = streak;
    final week = st.week.take(7).toList();
    final bonusDay = st.bonusDay, bonus = st.bonusAmount;
    return Semantics(
      container: true,
      label: l.buanStreakLabel,
      child: AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, box) {
                final title = Text(
                  l.buanStreakTitle(st.days),
                  style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
                );
                final bonusText = bonusDay != null && bonus != null
                    ? Text(
                        l.buanStreakBonus(bonusDay, Fmt.number(bonus)),
                        style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut),
                      )
                    : null;
                // Dar ekranda / büyük yazıda bonus notu başlığın altına iner; yan yana kalırsa başlık kelime ortasından bölünür.
                final narrow = box.maxWidth < MediaQuery.textScalerOf(context).scale(StreakStrip.sideBonusMinWidth);
                return Row(
                  children: [
                    AppIcon(AppIcons.flame, size: 22, color: p.ctaShadow, fill: p.cta, strokeWidth: 1.5),
                    const SizedBox(width: 8),
                    Expanded(
                      child: narrow && bonusText != null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [title, const SizedBox(height: 2), bonusText],
                            )
                          : title,
                    ),
                    if (!narrow && bonusText != null) bonusText,
                  ],
                );
              },
            ),
            if (week.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final d in week)
                    Expanded(
                      child: _Day(day: d, label: Fmt.weekdayShort(d.date, locale)),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({required this.day, required this.label});

  final BuanStreakDay day;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final fg = day.done ? p.onTile : p.mut;
    return Semantics(
      label: day.done ? l.buanStreakDayDone(label) : l.buanStreakDayPending(label),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: day.done ? p.cta : p.sf2,
                    shape: BoxShape.circle,
                    border: day.today ? Border.all(color: p.ink, width: 3) : null,
                  ),
                  alignment: Alignment.center,
                  child: AppIcon(AppIcons.flame, size: 16, color: fg, fill: day.done ? p.tile6 : null, strokeWidth: 2),
                ),
                // Tamamlanan gün yalnız renkle ayrılmasın: onay işareti (WCAG 1.4.1).
                if (day.done)
                  PositionedDirectional(
                    end: -3,
                    bottom: -3,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(color: p.grnT, shape: BoxShape.circle, border: Border.all(color: p.sf, width: 1.5)),
                      alignment: Alignment.center,
                      child: AppIcon(AppIcons.check, size: 10, color: p.sf, strokeWidth: 3.4),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            // Büyük yazıda gün adı kesilmez, sığmazsa küçülür (WCAG 1.4.4).
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: AppTypography.body(11, weight: FontWeight.w900, color: day.today ? p.ink : p.mut),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
