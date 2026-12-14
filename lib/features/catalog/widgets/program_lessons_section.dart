import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/di/locator.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/catalog/catalog.dart';
import '../../../data/repositories/catalog_repository.dart';
import '../../../l10n/l10n.dart';
import '../../events/widgets/event_format.dart';
import '../view_model/program_lessons_view_model.dart';
import 'trainer_sheet.dart';

/// Program / etkinlik detayı "Dersler" (`programlar/{id}/dersler`): yaklaşan dersler, durum (iptal, sürüyor) ve
/// eğitmen kartı. Ders yoksa ya da alınamazsa bölüm çizilmez.
class ProgramLessonsSection extends StatelessWidget {
  const ProgramLessonsSection({super.key, required this.programId});

  final String programId;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        key: ValueKey(programId),
        create: (_) => ProgramLessonsViewModel(sl<CatalogRepository>(), programId)..load(),
        child: const _Body(),
      );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<ProgramLessonsViewModel>();
    final lessons = vm.visible;
    if (lessons.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(l.ktlLessonsTitle, style: AppTypography.display(20, color: p.ink))),
          const SizedBox(height: 10),
          for (var i = 0; i < lessons.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _LessonRow(lesson: lessons[i]),
          ],
          if (vm.canToggle)
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton(
                label: vm.expanded ? l.ktlLessonsShowLess : l.ktlLessonsShowAll(vm.all.length),
                variant: AppButtonVariant.text,
                expand: false,
                onPressed: vm.toggle,
              ),
            ),
        ],
      ),
    );
  }
}

class _LessonRow extends StatelessWidget {
  const _LessonRow({required this.lesson});

  final ProgramLesson lesson;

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
    final time = '${EventFormat.weekdayShort(context, x.startsAt)} ${EventFormat.dayMonth(context, x.startsAt)} · '
        '${Fmt.time(x.startsAt, loc)}–${Fmt.time(x.endsAt, loc)}';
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
