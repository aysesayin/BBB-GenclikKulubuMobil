import 'package:flutter/material.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../data/models/services/program_application.dart';
import '../../../../data/models/services/program_extras.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/application_form_view_model.dart';
import 'apply_parts.dart';

/// Başvuru ekranındaki grup satırı ve form alanı.
class ApplyGroupRow extends StatelessWidget {
  const ApplyGroupRow({super.key, required this.group, required this.selected, required this.onTap, this.unavailable});

  final ApplicationGroup group;
  final bool selected;
  final VoidCallback onTap;

  /// Seçili katılımcıya uygun değil (`gruplar/uygunluk`): neden gösterilir, seçilemez.
  final GroupAvailability? unavailable;

  static String _days(BuildContext context, List<int> days) {
    final f = Fmt.pattern('E', Localizations.localeOf(context).toString());
    // 2024-01-01 Pazartesi: gün numarası 1–7 → tarih.
    return days.map((d) => f.format(DateTime(2024, 1, d)).replaceAll('.', '')).join('-');
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final time = [group.start, group.end].where((s) => s.isNotEmpty).join('–');
    final sub = [_days(context, group.days), time, ?group.note].where((s) => s.isNotEmpty).join(' · ');
    final left = group.isFull ? (group.waitlistOpen ? l.svcApplyGroupFullWaitlist : l.svcApplyGroupFull) : l.svcApplyGroupLeft('${group.left}');
    final u = unavailable;
    if (u == null) return ApplyRadioRow(title: group.name, subtitle: sub, selected: selected, onTap: onTap, trailing: left);
    final reason = u.message ?? l.kytGroupUnavailable;
    return Opacity(
      opacity: .55,
      child: ApplyRadioRow(title: group.name, subtitle: [sub, reason].where((s) => s.isNotEmpty).join(' · '), selected: selected, onTap: onTap),
    );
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
