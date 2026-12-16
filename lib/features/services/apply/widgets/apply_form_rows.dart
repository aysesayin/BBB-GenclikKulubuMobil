import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/services/program_application.dart';
import '../../../../data/models/services/program_extras.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/group_format.dart';
import '../../widgets/group_parts.dart';
import '../view_model/application_form_view_model.dart';
import 'apply_form_sections.dart';
import 'apply_parts.dart';

/// Başvuru ekranındaki grup satırı: solda saat bloğu, başlıkta günler ("Cumartesi ve Pazar"), altında "Haftada 2 gün ·
/// 8 ders" ve kalan yer. Seçiliyken grubun ders tarihleri açılır: kişi hangi günlerde derse geleceğini görür.
class ApplyGroupRow extends StatelessWidget {
  const ApplyGroupRow({super.key, required this.group, required this.selected, required this.onTap, this.unavailable});

  final ApplicationGroup group;
  final bool selected;
  final VoidCallback onTap;

  /// Seçili katılımcıya uygun değil (`gruplar/uygunluk`): neden gösterilir, seçilemez.
  final GroupAvailability? unavailable;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final g = group;
    final u = unavailable;
    final note = [?g.note, if (u != null) u.message ?? l.kytGroupUnavailable].where((s) => s.isNotEmpty).join(' · ');
    final card = ApplyChoiceCard(
      title: GroupFormat.heading(context, g),
      subtitle: GroupFormat.rhythm(l, g),
      leading: GroupTimeBlock(group: g),
      selected: selected,
      onTap: onTap,
      // Kalan yer alt satırda: başlığa (uzun gün adları) yer kalsın.
      detail: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (u == null) SpotsBadge(left: g.left, waitlistOpen: g.waitlistOpen),
            if (note.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(top: u == null ? 6 : 0),
                child: Text(note, style: AppTypography.body(12, weight: FontWeight.w700, color: u == null ? p.mut : p.pinkT)),
              ),
          ],
        ),
      ),
      footer: selected && u == null && g.lessonDates.isNotEmpty ? GroupLessonDates(dates: g.lessonDates) : null,
    );
    return u == null ? card : Opacity(opacity: .55, child: card);
  }
}

class ApplyFieldInput extends StatelessWidget {
  const ApplyFieldInput({super.key, required this.field, required this.vm});

  final ApplicationField field;
  final ApplicationFormViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final label = field.required ? l.svcApplyRequired(field.label) : field.label;
    void set(String v) => vm.setAnswer(field.key, v);
    return switch (field.type) {
      ApplicationFieldType.text => ApplyTextAnswer(
        // Ön doldurma değeri yazınca alan yeniden kurulur (denetleyici ilk değeri bir kez okur).
        key: ValueKey('answer-${field.key}-${vm.prefillVersion}'),
        label: label,
        initial: vm.answer(field.key),
        maxLength: field.maxLength,
        onChanged: set,
      ),
      ApplicationFieldType.choice => ApplyChoice(label: label, options: field.options, value: vm.answer(field.key), onChanged: set),
      // Sunucu yanıtı tam olarak "EVET" / "HAYIR" bekler.
      ApplicationFieldType.yesNo => ApplyChoice(
        label: label,
        options: const ['EVET', 'HAYIR'],
        labels: [l.svcApplyYes, l.svcApplyNo],
        value: vm.answer(field.key),
        onChanged: set,
      ),
    };
  }
}
