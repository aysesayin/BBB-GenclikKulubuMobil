import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/session.dart';
import '../../../../l10n/l10n.dart';
import '../../../events/widgets/event_format.dart';
import '../../widgets/group_format.dart';
import '../../widgets/svc_format.dart';
import '../view_model/application_form_view_model.dart';
import 'apply_parts.dart';
import 'missing_parts.dart';

/// Hizmet özeti (site `HizmetOzetKutusu`): program sayfasında seçilen hizmetin tesisi, dönemi, tarihi, günleri, saati,
/// katılımcısı ve ücreti; altında zorunlu "kontrol ettim" kutusu ve "Seçimi değiştir" (program sayfasına döner). Kişi ve
/// seans burada yeniden sorulmaz. Bilinmeyen bilginin satırı çizilmez (ortak karar 0048).
class ApplySummaryCard extends StatelessWidget {
  const ApplySummaryCard({super.key, required this.vm, required this.onChange});

  final ApplicationFormViewModel vm;
  final VoidCallback onChange;

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// Takvim: seans > grup > program (site `hizmetOzeti.ts` `programdan`).
  List<(String, String)> _rows(BuildContext context) {
    final l = context.l10n;
    final loc = Localizations.localeOf(context).toString();
    final program = vm.program!, group = vm.group, who = vm.participant;
    final slot = program.sessionSale ? vm.args.slotStart : null;
    final slotEnd = vm.args.slotEnd;
    final single = slot ?? (group != null && group.lessonDates.length == 1 ? group.lessonDates.single : null);
    final from = single ?? program.startsOn, to = single ?? program.endsOn;
    final date = from == null
        ? ''
        : to == null || _sameDay(from, to)
        ? Fmt.pattern('d MMMM y EEEE', loc).format(from)
        : from.year == to.year
        ? '${Fmt.pattern('d MMMM', loc).format(from)} – ${Fmt.pattern('d MMMM y', loc).format(to)}'
        : '${Fmt.pattern('d MMMM y', loc).format(from)} – ${Fmt.pattern('d MMMM y', loc).format(to)}';
    final multiDay = single == null && (from == null || to == null || !_sameDay(from, to));
    final days = multiDay ? GroupFormat.daysLong(context, group?.days ?? program.days) : '';
    final time = slot != null
        ? [SvcFmt.time(context, slot), if (slotEnd != null) SvcFmt.time(context, slotEnd)].join('–')
        : group != null
        ? GroupFormat.time(group.start, group.end)
        : GroupFormat.time(program.start, program.end);
    final groupName = group == null
        ? ''
        : [GroupFormat.ages(l, group.minAge, group.maxAge), GroupFormat.gender(l, group)].where((s) => s.isNotEmpty).join(' · ');
    final name = who == null
        ? ''
        : who.name.isEmpty
        ? l.svcWhoSelf
        : who.relation == Relation.child && who.age != null
        ? '${who.name} (${who.age})'
        : who.name;
    final fee = vm.serviceFee;
    final free = vm.feeExempt || (fee <= 0 && !program.paid);
    return [
      (l.pscFacility, program.facilityName),
      (l.pscTerm, program.termName),
      (l.pscDate, date),
      (l.pscDays, days),
      (l.pscTime, time),
      (l.pscGroup, groupName),
      (l.pscParticipant, name),
      (l.pscFee, free ? l.svcFree : (fee > 0 ? SvcFmt.price(context, fee) : '')),
    ].where((r) => r.$2.isNotEmpty).toList();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final program = vm.program;
    if (program == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.tile)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.pscServiceTitle, style: AppTypography.body(13, weight: FontWeight.w800, color: p.teal)),
          const SizedBox(height: 2),
          Semantics(
            header: true,
            child: Text(
              EventFormat.shortTitle(program.title, program.facilityName),
              style: AppTypography.body(17, weight: FontWeight.w900, color: p.ink, height: 1.25),
            ),
          ),
          const SizedBox(height: 10),
          for (final (label, value) in _rows(context))
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut)),
                    // Yanlış seansa kayıt riski en çok saatte: saat daha büyük (site de öyle).
                    Text(value, style: AppTypography.body(label == l.pscTime ? 20 : 15, weight: FontWeight.w900, color: p.ink, height: 1.3)),
                  ],
                ),
              ),
            ),
          Divider(height: 9, thickness: 1, color: p.line),
          ApplyAttentionFrame(
            error: vm.showMissing && !vm.confirmed,
            message: l.pscConfirmRequired,
            child: ApplyCheckRow(
              label: l.pscConfirm,
              semanticLabel: requiredFieldSemantics(l, l.pscConfirm),
              value: vm.confirmed,
              onChanged: (v) => vm.setConfirmed(value: v),
            ),
          ),
          AppButton.text(label: l.pscChange, onPressed: onChange),
        ],
      ),
    );
  }
}
