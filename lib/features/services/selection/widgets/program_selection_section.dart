import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/session.dart';
import '../../../../l10n/l10n.dart';
import '../../apply/widgets/add_child_sheet.dart';
import '../../apply/widgets/apply_form_rows.dart';
import '../../apply/widgets/apply_form_sections.dart';
import '../../apply/widgets/fit_parts.dart';
import '../../apply/widgets/missing_parts.dart';
import '../../session/view/session_view.dart';
import '../../session/view_model/session_view_model.dart';
import '../../session/widgets/session_bottom_bar.dart';
import '../../session/widgets/session_day_pager.dart';
import '../../widgets/discount_lines.dart';
import '../../widgets/group_format.dart';
import '../../widgets/group_parts.dart';
import '../../widgets/svc_format.dart';
import '../view_model/program_selection_view_model.dart';

/// Seans seçiminin kaydırma kimliği ([ApplyTargets]).
const programChoiceTarget = 'choice';

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Semantics(header: true, child: Text(text, style: AppTypography.display(20, color: context.palette.ink))),
  );
}

/// Program sayfasındaki seçim, site `ProgramSatinAlma` sırasıyla: kimin için (ve kişi uymuyorsa nedeni), dönemlik
/// programda "SEANS" grupları. Seansla satılan programın takvimi [ProgramSessionPicker]'dadır. Seçim yapılmadan
/// "Kaydol"a basılırsa sayfa [programChoiceTarget]'a kayar.
class ProgramSelectionSection extends StatelessWidget {
  const ProgramSelectionSection({super.key, required this.vm});

  final ProgramSelectionViewModel vm;

  Future<void> _addChild(BuildContext context) async {
    final info = vm.fitInfo;
    if (info == null) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final outcome = await addChildForProgram(context, info);
    if (outcome == null || vm.isDisposed) return;
    final added = await vm.childAdded(outcome.child?.id);
    if (added != null) messenger?.showSnackBar(SnackBar(content: Text(l.pscChildAdded(added.name))));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final who = vm.participant;
    if (vm.program == null) {
      return ViewStateBuilder(
        state: vm.state,
        onRetry: vm.load,
        skeleton: (_) => const Shimmer(
          child: Column(
            children: [SkeletonBox(height: 64, radius: 18), SizedBox(height: 8), SkeletonBox(height: 64, radius: 18)],
          ),
        ),
        builder: (_, _, {required offline}) => const SizedBox.shrink(),
      );
    }
    final groups = vm.shownGroups;
    final hidden = vm.groups.length > groups.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Title(l.pscWhoTitle),
        ApplyWhoPicker(
          participants: vm.participants,
          selectedId: who?.id,
          onSelect: vm.selectParticipant,
          fitInfo: vm.fitInfo,
          fitOf: vm.fitOf,
        ),
        if (!vm.guest) AddChildRow(sub: vm.hasChildren ? l.pbAddAnotherSub : l.pbNoChildSub, onTap: () => unawaited(_addChild(context))),
        if (vm.lock case final fit? when who != null) ...[
          const SizedBox(height: 12),
          PersonBlockAlert(name: who.name.isEmpty ? l.svcWhoSelf : who.name, fit: fit),
        ],
        if (vm.groups.isNotEmpty) ...[
          const SizedBox(height: 24),
          ApplyTarget(id: programChoiceTarget, child: _Title(l.pscSessionTitle)),
          if (vm.showMissing) ApplyMissingNote(l.eksikGroupError, padding: const EdgeInsets.only(bottom: 10)),
          // Grubun ne olduğu: aynı programın ayrı gün/saati; dönem boyunca yalnız o grubun derslerine gelinir.
          if (vm.groups.length > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(l.pdGroupStepHint, style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut, height: 1.4)),
            ),
          GroupsByAge(
            groups: groups,
            age: who?.age,
            itemBuilder: (g) => ApplyGroupRow(
              key: ValueKey('group-${g.id}'),
              group: g,
              selected: vm.group?.id == g.id,
              unavailable: vm.groupUnavailable(g.id),
              onTap: vm.canSelectGroup(g) ? () => vm.selectGroup(g.id) : null,
            ),
          ),
          if (hidden) AppButton.text(label: l.pscShowAll('${vm.groups.length}'), onPressed: vm.showAllGroups),
        ],
      ],
    );
  }
}

/// Seansla satılan programda gün ve giriş saati (site `GunlukSeansSeridi`): gün gezinme ve o günün seansları.
class ProgramSessionPicker extends StatelessWidget {
  const ProgramSessionPicker({super.key, required this.vm, required this.sessions});

  final ProgramSelectionViewModel vm;
  final SessionViewModel sessions;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final locked = vm.lock != null;
    return SessionPollScope(
      vm: sessions,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ApplyTarget(id: programChoiceTarget, child: _Title(l.pscDailyTitle)),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(l.pscDailyNote, style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut, height: 1.4)),
          ),
          if (vm.showMissing) ApplyMissingNote(l.eksikGroupError, padding: const EdgeInsets.only(bottom: 10)),
          ViewStateBuilder<SessionWeek>(
            state: sessions.state,
            onRetry: sessions.load,
            skeleton: (_) => const Shimmer(child: SkeletonBox(height: 160, radius: 18)),
            builder: (context, _, {required offline}) {
              final slots = sessions.slotsOn(sessions.focusSessionDay.date);
              // Kişi programa uymuyorsa seçim kilitli (site `disabled` alan); nedeni yukarıdaki uyarıda.
              return ExcludeFocus(
                excluding: locked,
                child: IgnorePointer(
                  ignoring: locked,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SessionDayNav(vm: sessions),
                      const SizedBox(height: 10),
                      if (slots.isEmpty)
                        Text(l.svcEasyNoSessionsDay, style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut)),
                      for (final s in slots)
                        Padding(padding: const EdgeInsets.only(bottom: 8), child: SessionSlotRow(vm: sessions, slot: s)),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// "SEÇİMİN" özeti (site `ProgramSatinAlma` `satin-alma-ozeti`): seçilen seans ve kişi, ücret (indirim varsa eski fiyat
/// üstü çizili), kalan yer, doluluk ve ücretli kayıt notu. "Kaydol" alt çubuktadır.
class ProgramSelectionSummary extends StatelessWidget {
  const ProgramSelectionSummary({super.key, required this.vm, this.title = ''});

  final ProgramSelectionViewModel vm;
  final String title;

  String _text(BuildContext context) {
    final l = context.l10n;
    final name = vm.participant?.name ?? '';
    final slot = vm.slot;
    if (vm.needsChoice) return vm.sessionSale ? l.pscPickSlot : l.svcSelectPrompt;
    final choice = slot != null
        ? '${SvcFmt.dayMonth(context, slot.start)} · ${SvcFmt.time(context, slot.start)}–${SvcFmt.time(context, slot.end)}'
        : switch (vm.group) {
            final g? => GroupFormat.label(context, g),
            null => '',
          };
    return [title, choice, name].where((s) => s.isNotEmpty).join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    if (vm.program == null) return const SizedBox.shrink();
    Widget row(String label, Widget value) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut))),
          const SizedBox(width: 10),
          Expanded(flex: 2, child: Align(alignment: AlignmentDirectional.topEnd, child: value)),
        ],
      ),
    );
    Widget note(String text) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(text, style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut, height: 1.4)),
    );
    final spots = vm.spotsLeft;
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(AppRadii.tile)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(l.pscYourSelection, style: AppTypography.body(13, weight: FontWeight.w900, color: p.teal))),
            const SizedBox(height: 6),
            Semantics(
              liveRegion: true,
              child: Text(_text(context), style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink, height: 1.35)),
            ),
            row(vm.sessionSale ? l.pscSessionFee : l.pprTermFee, DiscountedPrice(price: vm.fee, discount: vm.discount)),
            if (spots != null)
              row(l.pscSpotsLeft, Text('${spots < 0 ? 0 : spots}', style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink))),
            for (final issue in vm.sessions?.issues ?? const <RuleIssue>[])
              Padding(padding: const EdgeInsets.only(top: 10), child: SessionIssueRow(issue: issue)),
            if (!vm.sessionSale && vm.full) note(vm.waitlistOpen ? l.pscFullWaitlist : l.svcApplyFull),
            if (vm.fee > 0) note(l.pscPaidNote),
          ],
        ),
      ),
    );
  }
}
