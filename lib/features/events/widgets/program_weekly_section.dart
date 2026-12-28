import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/events/event_detail.dart';
import '../../../data/models/services/session.dart' show Gender;
import '../../../l10n/l10n.dart';
import '../../services/widgets/group_format.dart';
import '../view_model/weekly_program.dart';

/// Program sayfasının haftalık programı (site `WeeklyProgram`, dar ekran listesi): ders olan her gün bir başlık, altında
/// o günün saatleri, grup adı ve kalan yer. Yalnız gösterim; seans üstündeki seçimden seçilir.
///
/// Kapalı başlar (mobil-program-kayit §5.4): "Programı haftalık olarak görmek için tıklayın" düğmesiyle açılır,
/// "Haftalık programı gizle" ile kapanır; açık / kapalı durumu ekran okuyucuya düğmenin `expanded` bilgisiyle gider.
/// Çizilecek satır yoksa bölüm hiç çizilmez.
class ProgramWeeklySection extends StatelessWidget {
  const ProgramWeeklySection({super.key, required this.event, required this.open, required this.onToggle});

  final EventDetail event;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final rows = WeeklyProgram.rows(event);
    if (rows.isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    final l = context.l10n;
    final br = BorderRadius.circular(22);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l.pdWeeklyTitle, style: AppTypography.display(20, color: p.ink))),
        const SizedBox(height: 10),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Pressable(
            onTap: onToggle,
            borderRadius: br,
            haptic: PressHaptic.selection,
            expanded: open,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(borderRadius: br, border: Border.all(color: p.ink, width: 2)),
              child: Text(
                open ? l.pdWeeklyHide : l.pdWeeklyShow,
                style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink),
              ),
            ),
          ),
        ),
        if (open)
          for (final day in WeeklyProgram.byDay(rows)) ...[
            const SizedBox(height: 12),
            Text(GroupFormat.daysLong(context, [day.weekday]), style: AppTypography.body(13, weight: FontWeight.w900, color: p.ink)),
            for (final r in day.rows) ...[const SizedBox(height: 6), _WeeklyRowTile(row: r)],
          ],
      ],
    );
  }
}

class _WeeklyRowTile extends StatelessWidget {
  const _WeeklyRowTile({required this.row});

  final WeeklyRow row;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Grup adı; seans düzeninde kime ayrıldığı (site: ad ?? cinsiyet etiketi).
    final name = row.name ??
        switch (row.gender) {
          Gender.male => context.l10n.svcGenderMale,
          Gender.female => context.l10n.svcGenderFemale,
          _ => '',
        };
    final left = row.left;
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 10, 8),
      decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(14)),
      // Büyük yazıda saat ve ad alt alta, rozet iki satıra iner; satır taşmaz (WCAG 1.4.4).
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(GroupFormat.time(row.start, row.end), style: AppTypography.number(13, color: p.ink)),
                if (name.isNotEmpty) Text(name, style: AppTypography.body(12, weight: FontWeight.w900, color: p.ink)),
              ],
            ),
          ),
          if (left != null) ...[const SizedBox(width: 8), Flexible(child: SpotsBadge(left: left, waitlistOpen: row.waitlistOpen))],
        ],
      ),
    );
  }
}
