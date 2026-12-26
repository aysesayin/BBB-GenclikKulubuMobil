import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/registration_status.dart';
import '../../../../data/models/services/session.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/discount_lines.dart';
import '../../widgets/registration_notice.dart';
import '../../widgets/services_icons.dart';
import '../../widgets/svc_format.dart';
import '../view_model/session_view_model.dart';
import 'session_cell_sheet.dart';

/// Alt şerit: kural uyarıları, seçim özeti ve "Kaydol" / "Başvur" (başvuru bilgileri ekranını açar; site
/// `ProgramSatinAlma`, ortak karar 0071). `kayitEylemi: YOK` → düğme yok.
class SessionBottomBar extends StatelessWidget {
  const SessionBottomBar({super.key, required this.vm, required this.onAdd});

  final SessionViewModel vm;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final slot = vm.selectedSlot;
    final registration = vm.registration;
    final action = registration?.action ?? RegistrationAction.register;
    return StickyBottomBar(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (registration != null && registrationReason(context, registration) != null) ...[
            RegistrationNotice(
              status: registration,
              margin: EdgeInsets.zero,
              exhausted: vm.registrationExhausted,
              onOpened: () => _opened(context),
              onRefresh: vm.refreshRegistration,
            ),
            const SizedBox(height: 8),
          ],
          for (final issue in vm.issues) ...[SessionIssueRow(issue: issue), const SizedBox(height: 8)],
          Semantics(
            liveRegion: true,
            child: Text(
              slot == null ? l.svcSelectPrompt : _summary(context, slot),
              style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut),
            ),
          ),
          if (slot != null && vm.discount != null) ...[
            const SizedBox(height: 6),
            DiscountedPrice(price: vm.selectedPrice ?? slot.price, discount: vm.discount),
          ],
          if (action != RegistrationAction.none) ...[
            const SizedBox(height: 10),
            AppButton(
              label: vm.registrationBlocks
                  ? registrationCta(context, registration!.code)
                  : action == RegistrationAction.apply
                  ? l.kyeApply
                  : l.kyeRegister,
              onPressed: vm.canAdd ? onAdd : null,
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _opened(BuildContext context) async {
    final text = context.l10n.kytOpened;
    final view = View.of(context);
    final dir = Directionality.of(context);
    if (await vm.registrationTick()) SemanticsService.sendAnnouncement(view, text, dir);
  }

  String _summary(BuildContext context, SessionSlot s) {
    final l = context.l10n;
    final base = l.svcSelected(SvcFmt.dayMonth(context, s.start), SvcFmt.time(context, s.start), s.label, SvcFmt.price(context, s.price));
    final late = s.lateJoinRate;
    return late == null || late <= 0 ? base : '$base · ${l.svcLateJoin('$late')}';
  }
}

/// Seçilen seansın kural uyarısı (seans ekranı ve program sayfası).
class SessionIssueRow extends StatelessWidget {
  const SessionIssueRow({super.key, required this.issue});

  final RuleIssue issue;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = ruleIssueText(context, issue);
    final (bg, fg) = issue.blocking ? (p.pinkS, p.pinkT) : (p.yelS, p.warningText);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIcon(issue.blocking ? SvcIcons.alert : AppIcons.info, size: 16, color: fg, strokeWidth: 2.6),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: AppTypography.body(12, weight: FontWeight.w800, color: fg, height: 1.35))),
        ],
      ),
    );
  }
}
