import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/di/locator.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/catalog/catalog.dart';
import '../../../data/models/services/program_application.dart';
import '../../../data/repositories/catalog_repository.dart';
import '../../../l10n/l10n.dart';
import '../../events/widgets/event_format.dart';
import '../../services/widgets/group_format.dart';
import '../view_model/program_lessons_view_model.dart';
import 'trainer_sheet.dart';

/// Program / etkinlik detayı "Dersler" (`programlar/{id}/dersler`): yaklaşan dersler, durum (iptal, sürüyor) ve
/// eğitmen kartı. Ders yoksa ya da alınamazsa bölüm çizilmez.
///
/// Gruplu programda dersin saati programınkidir (tüm grupları kapsar, ör. 09:00–18:00): satırda o gün ders yapan
/// grupların saati tekse o, değilse saat yazılmaz; günleri farklı gruplar varsa hangilerinin dersi olduğu yazılır.
class ProgramLessonsSection extends StatelessWidget {
  const ProgramLessonsSection({super.key, required this.programId, this.groups = const [], this.fold});

  final String programId;
  final List<ApplicationGroup> groups;

  /// Verilirse bölüm başlıksız çizilip buna sarılır (program sayfasında "Ayrıntılar" altındaki açılır satır): başlık
  /// ve içerik. Ders yoksa sarılmaz, hiç çizilmez.
  final Widget Function(String title, Widget child)? fold;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        key: ValueKey(programId),
        create: (_) => ProgramLessonsViewModel(sl<CatalogRepository>(), programId)..load(),
        child: _Body(groups: groups, fold: fold),
      );
}

class _Body extends StatelessWidget {
  const _Body({required this.groups, this.fold});

  final List<ApplicationGroup> groups;
  final Widget Function(String title, Widget child)? fold;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<ProgramLessonsViewModel>();
    final lessons = vm.visible;
    if (lessons.isEmpty) return const SizedBox.shrink();
    final wrap = fold;
    final content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wrap == null) Semantics(header: true, child: Text(l.ktlLessonsTitle, style: AppTypography.display(20, color: p.ink))),
          if (groups.length > 1) ...[
            if (wrap == null) const SizedBox(height: 4),
            Text(l.pdLessonsByGroupNote, style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut)),
          ],
          if (wrap == null || groups.length > 1) const SizedBox(height: 10),
          for (var i = 0; i < lessons.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _LessonRow(lesson: lessons[i], groups: groups),
          ],
          if (vm.canToggle)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                label: vm.expanded ? l.ktlLessonsShowLess : l.ktlLessonsShowAll(vm.all.length),
                variant: AppButtonVariant.text,
                expand: false,
                onPressed: vm.toggle,
              ),
            ),
        ],
      );
    if (wrap != null) return wrap(l.ktlLessonsTitle, content);
    return Padding(padding: const EdgeInsets.only(top: 16), child: content);
  }
}

class _LessonRow extends StatelessWidget {
  const _LessonRow({required this.lesson, this.groups = const []});

  final ProgramLesson lesson;
  final List<ApplicationGroup> groups;

  /// O gün ders yapan grupların saati (tekse) ve gün etiketi ("Cmt-Paz grupları", günleri farklı gruplar varsa).
  (String? time, String? groupsLabel) _byGroup(BuildContext context) {
    final day = lesson.startsAt.weekday;
    final today = [for (final g in groups) if (g.days.isEmpty || g.days.contains(day)) g];
    final times = {for (final g in today) GroupFormat.time(g.start, g.end)}..remove('');
    final sets = GroupFormat.daySets(groups);
    final mine = sets.where((d) => d.contains(day)).toList();
    return (
      times.length == 1 ? times.single : null,
      sets.length > 1 && mine.length == 1 ? context.l10n.pdLessonDayGroups(GroupFormat.days(context, mine.single)) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final x = lesson;
    final cancelled = x.status == LessonStatus.cancelled;
    final status = switch (x.status) {
      LessonStatus.cancelled => (l.ktlLessonCancelled, p.pinkT),
      LessonStatus.ongoing => (l.ktlLessonOngoing, p.grnT),
      LessonStatus.completed => (l.ktlLessonCompleted, p.mut),
      LessonStatus.planned || LessonStatus.unknown => null,
    };
    final loc = Localizations.localeOf(context).languageCode;
    final (groupTime, groupsLabel) = groups.isEmpty ? (null, null) : _byGroup(context);
    final day = '${EventFormat.weekdayShort(context, x.startsAt)} ${EventFormat.dayMonth(context, x.startsAt)}';
    final time = groups.isEmpty
        ? '$day · ${Fmt.time(x.startsAt, loc)}–${Fmt.time(x.endsAt, loc)}'
        : [day, ?groupTime].join(' · ');
    final trainerId = x.trainerId;
    return Container(
      constraints: BoxConstraints(minHeight: context.touchTarget),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          AppIcon(AppIcons.clock, size: 18, color: cancelled ? p.mut : p.teal),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  time,
                  style: AppTypography.body(14, weight: FontWeight.w800, color: cancelled ? p.mut : p.ink).copyWith(
                    decoration: cancelled ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (groupsLabel != null) Text(groupsLabel, style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut)),
                if (status != null) Text(status.$1, style: AppTypography.body(12, weight: FontWeight.w900, color: status.$2)),
                if ((x.note ?? '').isNotEmpty) Text(x.note!, style: AppTypography.body(12, weight: FontWeight.w600, color: p.mut)),
              ],
            ),
          ),
          if (trainerId != null)
            AppIconButton(
              icon: AppIcons.user,
              semanticLabel: l.ktlLessonTrainerOpen,
              background: p.sf,
              onPressed: () => TrainerSheet.show(context, trainerId),
            ),
        ],
      ),
    );
  }
}
