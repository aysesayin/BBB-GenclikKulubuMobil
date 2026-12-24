import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/repositories/application_repository.dart';
import '../../../../data/repositories/cart_repository.dart';
import '../../../../data/repositories/event_repository.dart';
import '../../../../data/repositories/facility_repository.dart';
import '../../../../data/services/cart_payment_launcher.dart';
import '../../../../l10n/l10n.dart';
import '../../../notifications/push_reprompt.dart';
import '../../../profile/consents/consent_gate.dart';
import '../../widgets/discount_lines.dart';
import '../../widgets/group_parts.dart';
import '../view_model/application_form_view_model.dart';
import '../widgets/add_child_sheet.dart';
import '../widgets/apply_form_rows.dart';
import '../widgets/apply_form_sections.dart';
import '../widgets/apply_parts.dart';
import '../widgets/condition_parts.dart';
import '../widgets/fit_parts.dart';
import '../widgets/missing_parts.dart';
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
    // Doldurulacak yerlerin kaydırma anahtarları: "Göster" ilk eksiğe götürür.
    child: Provider(
      create: (_) => ApplyTargets(),
      child: ConsentGate(programId: args.programId, child: const _Body()),
    ),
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
        return;
    }
    // Bildirim izni yoksa bir kez daha sorulur (sonraki ekranın üstünde).
    unawaited(PushReprompt.afterApplication());
  }

  /// "Göster" ya da kapalı düğme: kalan eksikler kırmızıyla işaretlenir, ekran ilkine kayar.
  static void _showMissing(BuildContext context, ApplicationFormViewModel vm) {
    final first = vm.missingTargets.firstOrNull;
    final targets = context.read<ApplyTargets>();
    Haptics.light();
    vm.revealMissing();
    if (first == null) return;
    // İşaretler çizildikten sonra kaydırılır (kırmızı not kartı uzatır). İşaretler zaten açıksa yeni kare istenmez:
    // kareyi kendimiz isteriz, yoksa ikinci dokunuşta kaydırma bir sonraki çizime kadar beklerdi.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => unawaited(targets.reveal(first)))
      ..ensureVisualUpdate();
  }

  /// "Çocuğunu ekle" (U8): eklenen çocuk kişiler arasına gelir ve seçilir.
  static Future<void> _addChild(BuildContext context, ApplicationFormViewModel vm) async {
    final info = vm.fitInfo;
    if (info == null) return;
    final added = await addChildForProgram(context, info);
    if (added == null || !context.mounted) return;
    await vm.childAdded(added.child?.id);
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
      bottomNavigationBar: data == null
          ? null
          : ApplySubmitBar(
              vm: vm,
              onSubmit: () => _submit(context, vm),
              onUploadDocs: () => _upload(context, vm),
              onShowMissing: () => _showMissing(context, vm),
            ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.svcApplyTitle, titleSize: 26),
          Expanded(
            child: ViewStateBuilder<ApplicationFormData>(
              state: vm.state,
              onRetry: vm.load,
              // Yatayda iskelet taşmaz: alttan kırpılır, kaydırılmaz (WCAG 1.3.4).
              skeleton: (_) => const Shimmer(
                child: SingleChildScrollView(
                  physics: NeverScrollableScrollPhysics(),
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
              builder: (context, data, {required offline}) {
                // Bölümler sırayla numaralanır (yalnız çizilenler).
                var n = 0;
                int step() => ++n;
                // "*" işaretinin anlamı formda bir kez, ilk zorunlu alandan önce yazılır (WCAG 3.3.2).
                final hasRequired = vm.fields.any((f) => f.required) ||
                    vm.consentItems.any((c) => c.required) ||
                    vm.requiredDocuments.any((d) => d.required) ||
                    (!vm.conditionsLoading && vm.conditions == null && vm.requiresSwim);
                final selfBlock = vm.selfBlock;
                // Tek sütun (tembel liste değil): "Göster" ekranda olmayan eksiğe de kaydırabilsin.
                return SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 24),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (offline) const OfflineBanner(),
                  ApplyProgramHeader(program: data.program),
                  if (vm.replacedCartItems.isNotEmpty)
                    ApplyNotice(text: l.svcApplyReplaceHeld(vm.replacedCartItems.map((i) => i.title).toSet().join('", "'))),
                  if (hasRequired) const RequiredLegend(),
                  // Kişi tekse ve katılabiliyorsa seçim gösterilmez; katılamıyorsa uyarı ve "Çocuğunu ekle" burada.
                  if (vm.participants.length > 1 || selfBlock != null) ...[
                    ApplyStepTitle(step: step(), text: l.svcApplyWho),
                    if (vm.participants.length > 1) ApplyWhoPicker(vm: vm),
                    if (selfBlock != null)
                      SelfBlockAlert(
                        fit: selfBlock,
                        hasChildren: vm.hasChildren,
                        hasFittingChild: vm.hasFittingChild,
                        onAddChild: () => unawaited(_addChild(context, vm)),
                      ),
                  ],
                  if (vm.groups.isNotEmpty) ...[
                    ApplyTarget(
                      id: ApplyTargetId.group,
                      child: ApplyStepTitle(step: step(), text: vm.groups.length > 1 ? l.pdGroupStep : l.svcApplyGroup),
                    ),
                    if (vm.showMissing && vm.group == null)
                      ApplyMissingNote(l.eksikGroupError, padding: const EdgeInsets.fromLTRB(20, 0, 20, 10)),
                    // Grubun ne olduğu: aynı programın ayrı gün/saati; dönem boyunca yalnız o grubun derslerine gelinir.
                    if (vm.groups.length > 1)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                        child: Text(l.pdGroupStepHint, style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut, height: 1.4)),
                      ),
                    GroupsByAge(
                      groups: vm.orderedGroups,
                      age: vm.participant?.age,
                      headerPadding: const EdgeInsets.symmetric(horizontal: 20),
                      itemBuilder: (g) => ApplyGroupRow(
                        group: g,
                        selected: vm.group?.id == g.id,
                        unavailable: vm.groupUnavailable(g.id),
                        onTap: () => vm.selectGroup(g.id),
                      ),
                    ),
                  ],
                  if (vm.fields.isNotEmpty) ...[
                    ApplyStepTitle(step: step(), text: l.svcApplyQuestions),
                    if (vm.showsPrefillNote) ApplyNotice(text: l.kytPrefilled),
                    for (final f in vm.fields)
                      ApplyTarget(id: ApplyTargetId.field(f.key), child: ApplyFieldInput(field: f, vm: vm)),
                  ],
                  if (vm.consentItems.isNotEmpty) ...[
                    ApplyStepTitle(step: step(), text: l.svcApplyConsents),
                    for (final c in vm.consentItems)
                      ApplyTarget(
                        id: ApplyTargetId.consent(c.id),
                        child: Padding(
                          // Çerçevenin kenarı (2 + 2 px) dahil kutu eskisi gibi 12 px içeride.
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: ApplyAttentionFrame(
                            error: vm.showMissing && vm.consentMissing(c),
                            message: l.eksikCheckError,
                            child: ApplyCheckRow(
                              label: c.required ? l.svcApplyRequired(c.title) : c.title,
                              semanticLabel: c.required ? requiredFieldSemantics(l, c.title) : null,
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
                        ),
                      ),
                  ],
                  ..._conditions(context, vm, step),
                  ...requiredDocumentsSection(context, vm, step: step),
                  ..._capacity(context, vm),
                  ..._precheck(context, vm),
                  // Kayıt özeti yalnız sunucu indirim döndürdüyse (personel indirimi…); boşsa hiçbir şey çizilmez.
                  if (vm.discountLines.isNotEmpty)
                    DiscountSummaryCard(fee: vm.summaryFee, lines: vm.discountLines, total: vm.summaryTotal),
                ],
                ),
              );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Katılım şartları (sunucudan, katılımcıya göre) ya da alınamadıysa sabit beyan kutuları; [step] bölüm numarası.
  List<Widget> _conditions(BuildContext context, ApplicationFormViewModel vm, int Function() step) {
    final l = context.l10n;
    if (vm.conditionsLoading) {
      return [
        ApplyStepTitle(step: step(), text: l.svcCondTitle),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: Shimmer(child: SkeletonBox(height: 56, radius: 18))),
      ];
    }
    final c = vm.conditions;
    if (c == null) return [ApplyStepTitle(step: step(), text: l.svcApplyDeclarations), ApplyDeclarations(vm: vm)];
    return [
      if (c.items.isNotEmpty) ...[
        ApplyStepTitle(step: step(), text: l.svcCondTitle),
        for (final item in c.items)
          ApplyTarget(
            id: ApplyTargetId.condition(item.id),
            child: ConditionCard(
              key: ValueKey('cond-${item.id}'),
              item: item,
              met: vm.conditionMet(item),
              declared: vm.declared,
              onDeclare: vm.setDeclaration,
              onUpload: (type) => _upload(context, vm, type),
              attention: vm.showMissing,
            ),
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
      ApplyTarget(
        id: ApplyTargetId.waitlist,
        child: ApplyNotice(
          text: l.svcApplyFullWaitlist,
          tone: NoticeTone.warning,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ApplyCheckRow(label: l.svcApplyWaitlistConsent, value: vm.waitlistConsent, onChanged: (v) => vm.setWaitlistConsent(value: v)),
              if (vm.showMissing && vm.waitlistMissing) ApplyMissingNote(l.eksikCheckError, padding: const EdgeInsets.only(bottom: 4)),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _precheck(BuildContext context, ApplicationFormViewModel vm) {
    final pc = vm.precheck;
    if (pc == null) return const [];
    return [
      // Ön kontrol sonucu sonradan gelir: engel ve uyarılar ekran okuyucuya kendiliğinden okunur (WCAG 4.1.3).
      if (pc.block case final b? when b.message.isNotEmpty)
        ApplyNotice(
          text: b.message,
          tone: NoticeTone.danger,
          live: true,
          // Uygunluk engeli nedenleri tek tek: eksik belge "Belge yükle" ile Belgelerim'e gider.
          child: b.code == ApplicationFormViewModel.ineligibleCode && pc.reasons.isNotEmpty
              ? PrecheckReasons(reasons: pc.reasons, onUpload: (type) => _upload(context, vm, type))
              : null,
        ),
      for (final w in pc.warnings)
        if (w.message.isNotEmpty) ApplyNotice(text: w.message, tone: NoticeTone.warning, live: true),
    ];
  }
}
