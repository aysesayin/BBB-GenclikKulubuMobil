import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/account_extras.dart';
import '../../../../data/repositories/account_extras_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/list_skeleton.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/report_card_view_model.dart';

/// Profil › Karnem (`/profil/karnem`, yalnız canlı).
class ReportCardView extends StatelessWidget {
  const ReportCardView({super.key});

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider(create: (_) => ReportCardViewModel(sl<AccountExtrasRepository>())..load(), child: const _Body());
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ReportCardViewModel>();
    final l = context.l10n;
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        children: [
          AppBackHeader(title: l.hsqReportTitle),
          Expanded(
            child: ViewStateBuilder<ReportCard>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(),
              builder: (context, card, {required offline}) => RefreshIndicator(
                onRefresh: vm.refresh,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.paddingOf(context).bottom + 24),
                  children: [
                    if (offline) const OfflineBanner(),
                    Text(l.hsqReportIntro, style: AppTypography.body(13, color: context.palette.mut, height: 1.4)),
                    const SizedBox(height: 14),
                    _ScoreCard(card: card, fill: vm.fill),
                    CapsLabel(l.hsqReportHistory, padding: const EdgeInsets.fromLTRB(4, 22, 4, 8)),
                    if (card.history.isEmpty)
                      Text(l.hsqReportHistoryEmpty, style: AppTypography.body(14, color: context.palette.mut))
                    else
                      DividedCard(children: [for (final e in card.history) _EntryRow(entry: e)]),
                    if (card.rules case final rules?) ...[
                      CapsLabel(l.hsqReportRules, padding: const EdgeInsets.fromLTRB(4, 22, 4, 8)),
                      _RulesCard(rules: rules),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _score(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

String _signed(num v) => v > 0 ? '+${_score(v)}' : _score(v);

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.card, required this.fill});

  final ReportCard card;
  final double fill;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    // Çubuk dolgusu koyu tonlarda: açık yeşil / sarı gri izde ~2:1 kalıyordu (WCAG 1.4.11).
    final (text, color) = switch (card.permission) {
      ReportCardPermission.normal => (l.hsqReportPermNormal, p.grnT),
      ReportCardPermission.delayedNotice => (l.hsqReportPermDelayed(card.delayMinutes), p.warningText),
      ReportCardPermission.quotaOnly => (l.hsqReportPermQuota, p.pinkT),
      ReportCardPermission.unknown => (l.hsqReportPermUnknown, p.mut),
    };
    final max = (card.rules?.max ?? 0) > 0 ? card.rules!.max : 100;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.hsqReportScoreLabel, style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut)),
          const SizedBox(height: 4),
          Semantics(
            label: '${l.hsqReportScoreLabel} ${_score(card.score)} ${l.hsqReportScoreOf(_score(max))}',
            excludeSemantics: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(_score(card.score), style: AppTypography.number(40, color: p.ink)),
                const SizedBox(width: 6),
                Text(l.hsqReportScoreOf(_score(max)), style: AppTypography.body(16, weight: FontWeight.w800, color: p.mut)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Çubuk ne ölçtüğünü söyler: "Öncelik puanı, 72 / 100" (WCAG 1.1.1 / 4.1.2).
          Semantics(
            container: true,
            label: l.hsqReportScoreLabel,
            child: AppProgressBar(value: fill, color: color, height: 8, semanticsValue: '${_score(card.score)} ${l.hsqReportScoreOf(_score(max))}'),
          ),
          const SizedBox(height: 12),
          Text(text, style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink, height: 1.35)),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry});

  final ReportCardEntry entry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final title = switch (entry.event) {
      'KATILIM_VAR' => l.hsqReportEventAttended,
      'KATILIM_YOK' => l.hsqReportEventAbsent,
      'KAYIT_BIRAKTI' => l.hsqReportEventDropped,
      'KAYIT_TAMAMLADI' => l.hsqReportEventRegistered,
      'DONEM_TAMAMLADI' => l.hsqReportEventTerm,
      'MANUEL_DUZELTME' => l.hsqReportEventManual,
      _ => l.hsqReportEventOther,
    };
    final at = entry.at;
    final locale = Localizations.localeOf(context).languageCode;
    final subtitle = [if (at != null) Fmt.pattern('d MMM y', locale).format(at.toLocal()), ?entry.note].join(' · ');
    final positive = entry.change >= 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(child: TitleSubtitle(title: title, subtitle: subtitle)),
          const SizedBox(width: 12),
          Text(
            _signed(entry.change),
            style: AppTypography.number(16, color: positive ? p.grnT : p.pinkT),
          ),
        ],
      ),
    );
  }
}

class _RulesCard extends StatelessWidget {
  const _RulesCard({required this.rules});

  final ReportCardRules rules;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final rows = [
      (l.hsqReportRuleAttended, rules.attended),
      (l.hsqReportRuleAbsent, rules.absent),
      (l.hsqReportRuleTerm, rules.termCompleted),
      (l.hsqReportRuleBonus, rules.perfectAttendanceBonus),
      (l.hsqReportRuleDropped, rules.dropped),
      (l.hsqReportRuleNoShow, rules.noShow),
    ].where((r) => r.$2 != 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DividedCard(
          children: [
            for (final (label, value) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    Expanded(child: Text(label, style: AppTypography.body(14, color: p.ink))),
                    Text(_signed(value), style: AppTypography.number(15, color: value >= 0 ? p.grnT : p.pinkT)),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          l.hsqReportRuleThresholds(_score(rules.delayedNoticeThreshold), _score(rules.restrictedThreshold)),
          style: AppTypography.body(12, color: p.mut, height: 1.4),
        ),
      ],
    );
  }
}
