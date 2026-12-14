import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/program_application.dart';
import '../../../../data/models/services/session.dart';
import '../../../../data/repositories/application_repository.dart';
import '../../../../data/repositories/cart_repository.dart';
import '../../../../data/repositories/event_repository.dart';
import '../../../../data/repositories/facility_repository.dart';
import '../../../../data/services/cart_payment_launcher.dart';
import '../../../../l10n/l10n.dart';
import '../../../profile/consents/consent_gate.dart';
import '../../widgets/registration_notice.dart';
import '../view_model/application_form_view_model.dart';
import '../widgets/apply_form_rows.dart';
import '../widgets/apply_parts.dart';
import '../widgets/condition_parts.dart';
import '../widgets/required_documents.dart';

/// Başvuru bilgileri (tam ekran): `/basvuru/:programId`. Seans ekranından gelindiyse başarıda sepete geçer,
/// etkinlikten gelindiyse sonuçla ([EventApplyResult]) geri döner.
class ApplicationFormView extends StatelessWidget {
  const ApplicationFormView({super.key, required this.args, @visibleForTesting this.createViewModel});

  final ApplicationFormArgs args;

  /// Testlerde sahte repository'lerle VM kurmak için.
  final ApplicationFormViewModel Function()? createViewModel;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) =>
        (createViewModel?.call() ??
                ApplicationFormViewModel(
                  sl<FacilityRepository>(),
                  sl<CartRepository>(),
                  sl<EventRepository>(),
                  applications: sl<ApplicationRepository>(),
                  payment: sl<PaymentLauncher>(),
                  args: args,
                ))
          ..load(),
    child: ConsentGate(programId: args.programId, child: const _Body()),
  );
}

class _Body extends StatelessWidget {
  const _Body();

  Future<void> _submit(BuildContext context, ApplicationFormViewModel vm) async {
    final o = await vm.submit();
    if (!context.mounted) return;
    switch (o.kind) {
      case ApplyOutcomeKind.held:
        Haptics.medium();
        context.pushReplacement(Routes.purchase);
      case ApplyOutcomeKind.eventDone:
        Haptics.medium();
        context.pop(o.event);
      case ApplyOutcomeKind.failed:
        Haptics.error();
    }
  }

  /// Belgelerim (kişi ve tür seçili); dönünce belge durumu ve engel yeniden okunur.
  static Future<void> _upload(BuildContext context, ApplicationFormViewModel vm, [String? type]) async {
    final query = {'kisi': ?vm.documentOwnerId, 'tur': ?type};
    await context.push(Uri(path: Routes.documents, queryParameters: query.isEmpty ? null : query).toString());
    await vm.recheck();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ApplicationFormViewModel>();
    final p = context.palette;
    final l = context.l10n;
    final data = vm.state.dataOrNull;
    return Scaffold(
      backgroundColor: p.bg,
      bottomNavigationBar: data == null ? null : _SubmitBar(vm: vm, onSubmit: () => _submit(context, vm)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.svcApplyTitle, titleSize: 26),
          Expanded(
            child: ViewStateBuilder<ApplicationFormData>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const Shimmer(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Column(
                    children: [
                      SkeletonBox(height: 20, width: 220),
                      SizedBox(height: 20),
                      SkeletonBox(height: 56, radius: 18),
                      SizedBox(height: 8),
                      SkeletonBox(height: 56, radius: 18),
                      SizedBox(height: 20),
                      SkeletonBox(height: 120, radius: 18),
                    ],
                  ),
                ),
              ),
              builder: (context, data, {required offline}) => ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  if (offline) const OfflineBanner(),
                  _ProgramHeader(program: data.program),
                  if (vm.replacedCartItems.isNotEmpty)
                    ApplyNotice(text: l.svcApplyReplaceHeld(vm.replacedCartItems.map((i) => i.title).toSet().join('", "'))),
                  if (vm.participants.length > 1) ...[ApplySectionTitle(l.svcApplyWho), _WhoPicker(vm: vm)],
                  if (vm.groups.isNotEmpty) ...[
                    ApplySectionTitle(l.svcApplyGroup),
                    for (final g in vm.groups)
                      ApplyGroupRow(
                        group: g,
                        selected: vm.group?.id == g.id,
                        unavailable: vm.groupUnavailable(g.id),
                        onTap: () => vm.selectGroup(g.id),
                      ),
                  ],
                  if (vm.fields.isNotEmpty) ...[
                    ApplySectionTitle(l.svcApplyQuestions),
                    if (vm.showsPrefillNote) ApplyNotice(text: l.kytPrefilled),
                    for (final f in vm.fields) ApplyFieldInput(field: f, vm: vm),
                  ],
                  if (vm.consentItems.isNotEmpty) ...[
                    ApplySectionTitle(l.svcApplyConsents),
                    for (final c in vm.consentItems)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: ApplyCheckRow(
                          label: c.required ? l.svcApplyRequired(c.title) : c.title,
                          value: vm.consentChecked(c.id),
                          onChanged: (v) => vm.setConsent(c.id, value: v),
                          trailing: c.body.isEmpty
                              ? null
                              : TextButton(
                                  onPressed: () => showConsentText(context, title: c.title, body: c.body),
                                  child: Text(l.svcApplyConsentRead),
                                ),
                        ),
                      ),
                  ],
                  ..._conditions(context, vm),
                  ...requiredDocumentsSection(context, vm),
                  ..._capacity(context, vm),
                  ..._precheck(context, vm),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Katılım şartları (sunucudan, katılımcıya göre) ya da alınamadıysa sabit beyan kutuları.
  List<Widget> _conditions(BuildContext context, ApplicationFormViewModel vm) {
    final l = context.l10n;
    if (vm.conditionsLoading) {
      return [
        ApplySectionTitle(l.svcCondTitle),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: Shimmer(child: SkeletonBox(height: 56, radius: 18))),
      ];
    }
    final c = vm.conditions;
    if (c == null) return [ApplySectionTitle(l.svcApplyDeclarations), _Declarations(vm: vm)];
    return [
      if (c.items.isNotEmpty) ...[
        ApplySectionTitle(l.svcCondTitle),
        for (final item in c.items)
          ConditionCard(
            key: ValueKey('cond-${item.id}'),
            item: item,
            met: vm.conditionMet(item),
            declared: vm.declared,
            onDeclare: vm.setDeclaration,
            onUpload: (type) => _upload(context, vm, type),
          ),
      ],
      if (c.feeExemption case final code?) ApplyNotice(text: l.svcCondFeeExemption(exemptionGroup(l, code))),
      if (c.parentFee case final fee?) ParentRegistrationNotice(fee: fee),
    ];
  }

  List<Widget> _capacity(BuildContext context, ApplicationFormViewModel vm) {
    final l = context.l10n;
    if (!vm.isFull) return const [];
    if (!vm.waitlistOpen) return [ApplyNotice(text: l.svcApplyFull, tone: NoticeTone.danger)];
    return [
      ApplyNotice(
        text: l.svcApplyFullWaitlist,
        tone: NoticeTone.warning,
        child: ApplyCheckRow(label: l.svcApplyWaitlistConsent, value: vm.waitlistConsent, onChanged: (v) => vm.setWaitlistConsent(value: v)),
      ),
    ];
  }

  List<Widget> _precheck(BuildContext context, ApplicationFormViewModel vm) {
    final pc = vm.precheck;
    if (pc == null) return const [];
    return [
      if (pc.block case final b? when b.message.isNotEmpty)
        ApplyNotice(
          text: b.message,
          tone: NoticeTone.danger,
          // Uygunluk engeli nedenleri tek tek: eksik belge "Belge yükle" ile Belgelerim'e gider.
          child: b.code == ApplicationFormViewModel.ineligibleCode && pc.reasons.isNotEmpty
              ? PrecheckReasons(reasons: pc.reasons, onUpload: (type) => _upload(context, vm, type))
              : null,
        ),
      for (final w in pc.warnings)
        if (w.message.isNotEmpty) ApplyNotice(text: w.message, tone: NoticeTone.warning),
    ];
  }
}

class _ProgramHeader extends StatelessWidget {
  const _ProgramHeader({required this.program});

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

class _WhoPicker extends StatelessWidget {
  const _WhoPicker({required this.vm});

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

class _Declarations extends StatelessWidget {
  const _Declarations({required this.vm});

  final ApplicationFormViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          ApplyCheckRow(label: l.svcApplyHealth, value: vm.health, onChanged: (v) => vm.setHealth(value: v)),
          if (vm.showParentConsent)
            ApplyCheckRow(label: l.svcApplyParentConsent, value: vm.parentConsent, onChanged: (v) => vm.setParentConsent(value: v)),
          if (vm.requiresSwim)
            ApplyCheckRow(label: l.svcApplyRequired(l.svcSwimConfirm), value: vm.swimConfirmed, onChanged: (v) => vm.setSwimConfirmed(value: v)),
        ],
      ),
    );
  }
}

class _SubmitBar extends StatelessWidget {
  const _SubmitBar({required this.vm, required this.onSubmit});

  final ApplicationFormViewModel vm;
  final VoidCallback onSubmit;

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
              AppButton.text(label: l.svcApplyUploadDocs, onPressed: () => _Body._upload(context, vm)),
            // Gençlik Kulübü onayları eksik (`sepet.onay_eksik`): Onaylarım'dan dönünce yeniden gönderilebilir.
            if (error.code == ConsentGate.missingCode)
              AppButton.text(label: l.hspConsentsGive, onPressed: () => ConsentGate.open(context, programId: vm.args.programId)),
            const SizedBox(height: 8),
          ],
          if (items.isNotEmpty && vm.state.dataOrNull != null) ...[
            Text(l.svcApplyMissing(items.join(', ')), style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut)),
            const SizedBox(height: 8),
          ],
          AppButton(label: label, busy: vm.submitting, onPressed: vm.canSubmit ? onSubmit : null),
        ],
      ),
    );
  }
}
