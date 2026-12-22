import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/training/training_approval.dart';
import '../../../../l10n/l10n.dart';
import '../../../profile/widgets/profile_ui.dart';
import '../../../services/widgets/group_format.dart';
import '../../../services/widgets/svc_format.dart';

/// Aidatlarım'ın üstündeki "Onayınızı bekleyen kayıt" kartı (site `AntrenmanOnayKarti`, GK-038): sporcu (çocuksa
/// "Çocuğunuz"), branş · grup, tesis · gün/saat, aylık tutar, açıklama ve son gün. Kabul hukuki onay kapısından geçer:
/// kulübün güncel metinleri onaylanmamışsa "Metinleri oku ve onayla" ([onApproveTexts]) görünür ve kabul kapalıdır;
/// metin yayında değilse kabul kapalıdır. Ret iki adımlıdır (yanlışlıkla kapanmasın).
class TrainingApprovalCard extends StatefulWidget {
  const TrainingApprovalCard({
    super.key,
    required this.approval,
    required this.onAccept,
    required this.onReject,
    required this.onApproveTexts,
    this.onBranch,
    this.busy = false,
    this.locked = false,
    this.error,
  });

  final TrainingApproval approval;
  final VoidCallback onAccept, onReject, onApproveTexts;

  /// Branş adına dokununca branş sayfası (site `bransYolu`); null → düz metin.
  final VoidCallback? onBranch;

  /// Bu kartın işlemi sürüyor.
  final bool busy;

  /// Başka kartın işlemi sürüyor: düğmeler kapalı.
  final bool locked;

  /// Son işlemin hata metni.
  final String? error;

  @override
  State<TrainingApprovalCard> createState() => _TrainingApprovalCardState();
}

class _TrainingApprovalCardState extends State<TrainingApprovalCard> {
  bool _askReject = false;

  @override
  void didUpdateWidget(TrainingApprovalCard old) {
    super.didUpdateWidget(old);
    if (old.approval.athleteId != widget.approval.athleteId) _askReject = false;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final a = widget.approval;
    final locale = Localizations.localeOf(context).toString();
    final muted = AppTypography.body(13, weight: FontWeight.w700, color: p.mut, height: 1.4);
    final schedule = [GroupFormat.daysLong(context, a.days), GroupFormat.time(a.start, a.end)].where((s) => s.isNotEmpty).join(' · ');
    final place = [a.facility, schedule].where((s) => s.isNotEmpty).join(' · ');
    final idle = !widget.busy && !widget.locked;
    return AppCard(
      key: Key('trainingApproval-${a.athleteId}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.trnOnayTitle, style: AppTypography.body(13, weight: FontWeight.w900, color: p.mut)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(header: true, child: UnbrokenText(a.name, style: AppTypography.display(20, color: p.ink, height: 1.2))),
              if (a.isChild) StatusPill(label: l.trnOnayChild, icon: AppIcons.user, background: p.yelS, foreground: p.warningText),
            ],
          ),
          const SizedBox(height: 2),
          _BranchLine(approval: a, onBranch: widget.onBranch),
          if (place.isNotEmpty) Text(place, style: muted),
          if (a.monthlyFee > 0)
            Text(l.trnMonthly(SvcFmt.money(context, a.monthlyFee)), key: const Key('trainingApprovalFee'), style: muted),
          const SizedBox(height: 10),
          Text(l.trnOnayBody, style: AppTypography.body(14, weight: FontWeight.w600, color: p.ink, height: 1.45)),
          if (a.deadline case final d?) ...[
            const SizedBox(height: 6),
            Text(
              l.trnOnayDeadline(Fmt.fullDate(d, locale)),
              key: const Key('trainingApprovalDeadline'),
              style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink, height: 1.4),
            ),
          ],
          if (a.textsUnpublished) ...[
            const SizedBox(height: 10),
            _Notice(
              key: const Key('trainingApprovalTextsUnpublished'),
              background: p.warningSoft,
              child: Text(l.trnOnayTextsUnpublished, style: AppTypography.body(13, weight: FontWeight.w700, color: p.warningText, height: 1.4)),
            ),
          ] else if (a.consentMissing) ...[
            const SizedBox(height: 10),
            _Notice(
              key: const Key('trainingApprovalConsentMissing'),
              background: p.bg,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.trnOnayMissingConsent, style: AppTypography.body(13, weight: FontWeight.w700, color: p.ink, height: 1.4)),
                  const SizedBox(height: 8),
                  AppButton.outline(
                    key: const Key('trainingApprovalTexts'),
                    label: l.trnOnayApproveTexts,
                    expand: false,
                    onPressed: idle ? widget.onApproveTexts : null,
                  ),
                ],
              ),
            ),
          ],
          if (widget.error case final e?) ...[
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: Text(e, key: const Key('trainingApprovalError'), style: AppTypography.body(13, weight: FontWeight.w800, color: p.errorText, height: 1.4)),
            ),
          ],
          const SizedBox(height: 12),
          if (_askReject)
            Column(
              key: const Key('trainingApprovalRejectQuestion'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l.trnOnayRejectQuestion, style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink, height: 1.4)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    AppButton(
                      key: const Key('trainingApprovalRejectCancel'),
                      label: l.trnOnayCancel,
                      variant: AppButtonVariant.outlineLine,
                      size: AppButtonSize.medium,
                      expand: false,
                      onPressed: widget.busy ? null : () => setState(() => _askReject = false),
                    ),
                    AppButton(
                      key: const Key('trainingApprovalRejectConfirm'),
                      label: l.trnOnayRejectConfirm,
                      variant: AppButtonVariant.outlineInk,
                      size: AppButtonSize.medium,
                      expand: false,
                      busy: widget.busy,
                      onPressed: idle ? widget.onReject : null,
                    ),
                  ],
                ),
              ],
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                AppButton(
                  key: const Key('trainingApprovalAccept'),
                  label: l.trnOnayAccept,
                  size: AppButtonSize.medium,
                  expand: false,
                  busy: widget.busy,
                  onPressed: idle && !a.acceptClosed ? widget.onAccept : null,
                ),
                AppButton.text(
                  key: const Key('trainingApprovalReject'),
                  label: l.trnOnayReject,
                  expand: false,
                  onPressed: widget.busy ? null : () => setState(() => _askReject = true),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// "Yüzme · Yüzme Alt Yapı": branş adı branş sayfasına bağlı (site `NuxtLink`).
class _BranchLine extends StatelessWidget {
  const _BranchLine({required this.approval, this.onBranch});

  final TrainingApproval approval;
  final VoidCallback? onBranch;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = approval;
    final style = AppTypography.body(15, weight: FontWeight.w900, color: p.ink);
    final group = a.group.isEmpty ? '' : ' · ${a.group}';
    if (onBranch == null || a.branch.isEmpty) {
      return Text([a.branch, a.group].where((s) => s.isNotEmpty).join(' · '), style: style);
    }
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TextButton(
          onPressed: onBranch,
          style: TextButton.styleFrom(
            minimumSize: const Size(AppSpacing.minTouch, AppSpacing.minTouch),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.padded,
            foregroundColor: p.teal,
          ),
          child: Text(a.branch, style: style.copyWith(color: p.teal, decoration: TextDecoration.underline, decorationColor: p.teal)),
        ),
        if (group.isNotEmpty) Text(group, style: style),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({super.key, required this.background, required this.child});

  final Color background;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(AppRadii.md)),
        child: child,
      );
}
