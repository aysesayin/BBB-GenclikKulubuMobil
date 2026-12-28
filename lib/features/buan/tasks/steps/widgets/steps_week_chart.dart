import 'package:flutter/material.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/utils/formatters.dart';
import '../../../../../core/widgets/widgets.dart';
import '../../../../../l10n/l10n.dart';

/// "Bu hafta" kartı: 7 çubuk, kesikli hedef çizgisi; hedefi tutan günler koyu yeşil dolu, tutmayanlar açık zeminde
/// gri çerçeveli, bugün (hedef tutmadıysa) yeşil çerçeveli. Çubuk etiketleri ekran okuyucuya okunur.
class StepsWeekChart extends StatelessWidget {
  const StepsWeekChart({super.key, required this.days, required this.goal, required this.goalDays, required this.targetDays});

  /// (gün, adım) — sonuncusu bugün.
  final List<(DateTime, int)> days;
  final int goal, goalDays, targetDays;

  static const _barMax = 88.0;
  static const _barMin = 6.0;
  static const _gap = 10.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final locale = Localizations.localeOf(context).languageCode;
    // Hedef çizgisi üst kenara yapışmasın: en yüksek değer hedefin en az %115'i sayılır.
    final peak = days.fold<double>(goal * 1.15, (m, d) => d.$2 > m ? d.$2.toDouble() : m);
    double h(int v) => (v / peak * _barMax).clamp(_barMin, _barMax);
    return AppCard(
      radius: AppRadii.lg,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: UnbrokenText(l.taskStepsWeek, style: AppTypography.display(17, color: p.ink)),
                ),
              ),
              Text(
                l.taskStepsWeekGoal(goalDays, targetDays),
                style: AppTypography.body(12, weight: FontWeight.w800, color: p.grnT),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: _barMax,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: h(goal),
                  // Hedef çizgisi ≥ 3:1 (WCAG 1.4.11).
                  child: CustomPaint(size: const Size(double.infinity, 2), painter: _DashPainter(p.borderStrong)),
                ),
                // Çubuklar alttan yükselir: satır grafiğin tüm yüksekliğini kaplar.
                Positioned.fill(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < days.length; i++) ...[
                        if (i > 0) const SizedBox(width: _gap),
                        Expanded(
                          child: _bar(context, days[i], today: i == days.length - 1, height: h(days[i].$2), locale: locale),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          ExcludeSemantics(
            child: Row(
              children: [
                for (var i = 0; i < days.length; i++) ...[
                  if (i > 0) const SizedBox(width: _gap),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        i == days.length - 1 ? l.taskStepsToday : Fmt.weekdayShort(days[i].$1, locale),
                        style: AppTypography.body(11, weight: FontWeight.w800, color: i == days.length - 1 ? p.ink : p.mut),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bar(BuildContext context, (DateTime, int) d, {required bool today, required double height, required String locale}) {
    final p = context.palette;
    final l = context.l10n;
    final hit = d.$2 >= goal;
    final day = today ? l.taskStepsToday : Fmt.weekdayShort(d.$1, locale);
    final steps = Fmt.number(d.$2);
    // Bugün hedef tutmadıysa çerçeveli (gün sürüyor); tuttuysa diğer başarılı günler gibi dolu.
    final open = today && !hit;
    return Semantics(
      label: hit ? l.taskStepsBarDone(day, steps) : l.taskStepsBar(day, steps),
      excludeSemantics: true,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          // Tutan gün dolu, tutmayan çerçeveli: fark yalnız renkte değil, çizgiler ≥ 3:1 (WCAG 1.4.1, 1.4.11).
          color: hit ? p.grnT : (open ? p.sf : p.grnS),
          border: hit ? null : Border.all(color: open ? p.grnT : p.borderStrong, width: open ? 2 : 1.5),
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    for (double x = 0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, 1), Offset(x + 4, 1), paint);
    }
  }

  @override
  bool shouldRepaint(_DashPainter o) => o.color != color;
}
