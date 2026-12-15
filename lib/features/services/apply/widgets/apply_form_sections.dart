import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/program_application.dart';
import '../../../../data/models/services/session.dart';
import '../../../../l10n/l10n.dart';
import '../../../profile/consents/consent_gate.dart';
import '../../widgets/registration_notice.dart';
import '../view_model/application_form_view_model.dart';
import 'apply_parts.dart';

/// Başvurulan programın adı ve tesisi (başlığın altında).
class ApplyProgramHeader extends StatelessWidget {
  const ApplyProgramHeader({super.key, required this.program});

  final ProgramApplication program;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Text(
        [program.title, program.facilityName].where((s) => s.isNotEmpty).join(' · '),
        style: AppTypography.body(14, weight: FontWeight.w800, color: p.mut),
      ),
    );
  }
}

/// Kimin için: birden çok katılımcı varsa seçim hapları.
class ApplyWhoPicker extends StatelessWidget {
  const ApplyWhoPicker({super.key, required this.vm});

  final ApplicationFormViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Semantics(
        container: true,
        label: l.svcApplyWho,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final x in vm.participants)
              FilterPill(
                label: x.relation == Relation.child ? l.svcWhoChild(x.name, '${x.age}') : l.svcWhoSelf,
                selected: vm.participant?.id == x.id,
                onTap: () => vm.selectParticipant(x.id),
              ),
          ],
        ),
      ),
    );
  }
}

/// Şartlar alınamadığında sabit beyan kutuları (sağlık, veli izni, yüzme).
class ApplyDeclarations extends StatelessWidget {
  const ApplyDeclarations({super.key, required this.vm});

  final ApplicationFormViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          ApplyCheckRow(
            label: l.svcApplyHealth,
            value: vm.health,
            onChanged: (v) => vm.setHealth(value: v),
          ),
          if (vm.showParentConsent)
            ApplyCheckRow(
              label: l.svcApplyParentConsent,
              value: vm.parentConsent,
              onChanged: (v) => vm.setParentConsent(value: v),
            ),
          if (vm.requiresSwim)
            ApplyCheckRow(
              label: l.svcApplyRequired(l.svcSwimConfirm),
              value: vm.swimConfirmed,
              onChanged: (v) => vm.setSwimConfirmed(value: v),
            ),
        ],
      ),
    );
  }
}

/// Gönder çubuğu: sunucu hatası (ve çözüm düğmesi), eksikler listesi, gönder düğmesi.
class ApplySubmitBar extends StatelessWidget {
  const ApplySubmitBar({super.key, required this.vm, required this.onSubmit, required this.onUploadDocs});

  final ApplicationFormViewModel vm;
  final VoidCallback onSubmit;

  /// Uygunluk hatasında belge yükleme (Belgelerim).
  final VoidCallback onUploadDocs;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final m = vm.missing;
    final items = [
      if (m.group) l.svcApplyMissingGroup,
      ...m.fields,
      ...m.consents,
      ...m.declarations,
      ...m.documents,
      if (m.swim) l.svcApplyMissingSwim,
      if (m.waitlist) l.svcApplyMissingWaitlist,
    ];
    final error = vm.submitError;
    final label = vm.willWaitlist
        ? l.svcApplySubmitWaitlist
        : vm.args.source == ApplySource.event
        ? l.eventApply
        : l.svcBuy;
    return StickyBottomBar(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                registrationErrorText(context, error) ?? errorMessageOf(context, error),
                style: AppTypography.body(13, weight: FontWeight.w800, color: p.pinkT),
              ),
            ),
            // Uygunluk kriteri karşılanmadı (sunucu `sepet.uygunsuz`; çoğu zaman eksik belge): belge kişiye bağlı
            // yüklenir, taramadan sonra başvuru yeniden denenir.
            if (error.code == ApplicationFormViewModel.ineligibleCode)
              AppButton.text(label: l.svcApplyUploadDocs, onPressed: onUploadDocs),
            // Gençlik Kulübü onayları eksik (`sepet.onay_eksik`): Onaylarım'dan dönünce yeniden gönderilebilir.
            if (error.code == ConsentGate.missingCode)
              AppButton.text(
                label: l.hspConsentsGive,
                onPressed: () => ConsentGate.open(context, programId: vm.args.programId),
              ),
            const SizedBox(height: 8),
          ],
          if (items.isNotEmpty && vm.state.dataOrNull != null) ...[
            Text(
              l.svcApplyMissing(items.join(', ')),
              style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut),
            ),
            const SizedBox(height: 8),
          ],
          AppButton(label: label, busy: vm.submitting, onPressed: vm.canSubmit ? onSubmit : null),
        ],
      ),
    );
  }
}
