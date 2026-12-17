import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/catalog/catalog.dart';
import '../../../l10n/l10n.dart';
import '../../events/widgets/discover_palette.dart';

/// Takvim seans kartı: saat, program adı, kategori, kalan yer / dolu / yedek liste, ücret.
class CalendarSessionCard extends StatelessWidget {
  const CalendarSessionCard({super.key, required this.session, required this.onTap});

  final CalendarSession session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final s = session;
    final loc = Localizations.localeOf(context).languageCode;
    final time = '${Fmt.time(s.startsAt, loc)}–${Fmt.time(s.endsAt, loc)}';
    final (String seatLabel, Color seatColor) = switch (s) {
      CalendarSession(sellable: true, remaining: > 0) => (l.ktlCalendarSeats(s.remaining, s.capacity), p.grnT),
      CalendarSession(waitlistOpen: true) => (l.ktlCalendarWaitlist, p.teal),
      CalendarSession(status: 'DOLU') || CalendarSession(remaining: <= 0, capacity: > 0) => (l.ktlCalendarFull, p.pinkT),
      _ => (l.ktlCalendarClosed, p.mut),
    };
    final price = s.price > 0 ? Fmt.currency(s.price) : l.ktlCalendarFree;
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      // Kartta görünen her şey etikette: kategori, kalan yer / dolu / yedek liste, ücret (WCAG 1.3.1).
      semanticLabel: [
        l.ktlCalendarSessionOpen(s.programName, time),
        if ((s.categoryName ?? '').isNotEmpty) s.categoryName!,
        seatLabel,
        price,
      ].join(', '),
      child: DecoratedBox(
        decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: context.touchTarget),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 6,
                  height: 56,
                  decoration: BoxDecoration(color: paletteColor(p, s.tone), borderRadius: BorderRadius.circular(3)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ExcludeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(time, style: AppTypography.body(13, weight: FontWeight.w900, color: p.teal)),
                        const SizedBox(height: 2),
                        Text(s.programName, style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink)),
                        if ((s.categoryName ?? '').isNotEmpty)
                          Text(s.categoryName!, style: AppTypography.body(13, weight: FontWeight.w600, color: p.mut)),
                        const SizedBox(height: 4),
                        Text('$seatLabel · $price', style: AppTypography.body(12, weight: FontWeight.w800, color: seatColor)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ExcludeSemantics(child: AppIcon(AppIcons.chevronRight, size: 18, color: p.ink, strokeWidth: 2.4)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
