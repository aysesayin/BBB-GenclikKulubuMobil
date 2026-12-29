import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/session/session_controller.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/session.dart';
import '../../../../l10n/l10n.dart';
import '../../../profile/consents/consent_gate.dart';
import '../../widgets/registration_notice.dart';
import '../../widgets/services_icons.dart';
import '../../widgets/staff_only_parts.dart';
import '../view_model/application_form_view_model.dart';
import '../view_model/program_fit_rule.dart';
import 'apply_parts.dart';
import 'fit_parts.dart';
import 'missing_parts.dart';

/// Numaralı bölüm başlığı: "① Sorular".
class ApplyStepTitle extends StatelessWidget {
  const ApplyStepTitle({super.key, required this.step, required this.text});

  final int step;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
      child: Semantics(
        header: true,
        label: context.l10n.pdStepSemantics('$step', text),
        excludeSemantics: true,
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(color: p.ink, shape: BoxShape.circle),
              alignment: Alignment.center,
              // Büyük yazıda rakam dairede kalır (WCAG 1.4.4); okunan ad başlığın etiketinde.
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: FittedBox(fit: BoxFit.scaleDown, child: Text('$step', maxLines: 1, style: AppTypography.number(13, color: p.sf))),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: UnbrokenText(text, style: AppTypography.display(19, color: p.ink))),
          ],
        ),
      ),
    );
  }
}

/// Seçim kartı: solda işaret dairesi, ortada başlık + alt satır, sağda isteğe bağlı rozet. Seçiliyken kenar vurgulu.
/// [onTap] null → seçilemez (ör. katılımcıya uygun olmayan grup): gri zemin, `mut` başlık; soluk katman yok (WCAG 1.4.3).
class ApplyChoiceCard extends StatelessWidget {
  const ApplyChoiceCard({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle = '',
    this.leading,
    this.trailing,
    this.detail,
    this.footer,
  });

  final String title, subtitle;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? leading, trailing;

  /// Alt satırın altında ek satır (not, uygun olmama nedeni).
  final Widget? detail;

  /// Kartın tam genişlikte alt kısmı (ör. seçili grubun ders tarihleri); boyu değişince kart yumuşak büyür.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final br = BorderRadius.circular(18);
    final muted = onTap == null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Pressable(
        onTap: onTap,
        haptic: PressHaptic.selection,
        borderRadius: br,
        // Radyo durumu Pressable'ın kendi düğümünde (dıştan Semantics işe yaramaz, WCAG 4.1.2).
        checked: selected,
        inMutuallyExclusiveGroup: true,
        child: AnimatedContainer(
          duration: AppDurations.chip,
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: muted ? p.sf2 : p.sf,
            borderRadius: br,
            border: Border.all(color: selected ? p.teal : p.line, width: selected ? 2 : 1.5),
          ),
          child: AnimatedSize(
            duration: AppDurations.chip,
            alignment: Alignment.topCenter,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _Radio(selected: selected),
                    const SizedBox(width: 12),
                    if (leading case final w?) ...[w, const SizedBox(width: 12)],
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: AppTypography.body(15, weight: FontWeight.w900, color: muted ? p.mut : p.ink, height: 1.25)),
                          if (subtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(subtitle, style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut)),
                          ],
                          ?detail,
                        ],
                      ),
                    ),
                    if (trailing case final w?) ...[const SizedBox(width: 10), w],
                  ],
                ),
                if (footer case final w?) ...[
                  const SizedBox(height: 12),
                  Divider(height: 1, thickness: 1, color: p.line),
                  const SizedBox(height: 12),
                  w,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedContainer(
      duration: AppDurations.chip,
      width: 22,
      height: 22,
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: selected ? p.teal : p.borderStrong, width: 2)),
      alignment: Alignment.center,
      child: selected ? Container(width: 12, height: 12, decoration: BoxDecoration(color: p.teal, shape: BoxShape.circle)) : null,
    );
  }
}

/// Kimin için (program sayfası, site `WhoPicker`): kişi kartları (profil görseli ya da baş harf, ad,
/// "Kendim · 19 yaş"). Görsel yalnız oturum sahibinde var; çocuk listesi görsel taşımaz. [participants] boşsa
/// (misafir) seçilemeyen "Kendim · Üye olunca adın gelir" kartı.
class ApplyWhoPicker extends StatelessWidget {
  const ApplyWhoPicker({super.key, required this.participants, required this.selectedId, required this.onSelect, this.fitInfo, this.fitOf});

  final List<Participant> participants;
  final String? selectedId;
  final ValueChanged<String> onSelect;

  /// Uyum rozeti için programın kuralı ve kişinin uyumu.
  final ProgramFitInfo? fitInfo;
  final PersonFit? Function(Participant x)? fitOf;

  /// Program kişiye göre sınırlıysa uyum rozeti ("Uygun · 7–9 yaş seansı", "Katılamaz · yaş sınırı 7–15").
  Widget? _fit(AppLocalizations l, Participant x) {
    final info = fitInfo;
    final fit = fitOf?.call(x);
    if (info == null || fit == null || !fitLimited(info)) return null;
    final text = fitBadge(l, fit);
    if (text == null) return null;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Align(alignment: AlignmentDirectional.centerStart, child: FitBadge(text: text, ok: fit.ok)),
    );
  }

  String _role(AppLocalizations l, Participant x) {
    final role = x.relation == Relation.child ? l.pscMyChild : l.svcWhoSelf;
    return x.age == null ? role : l.pscRoleAge(role, '${x.age}');
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final selfUrl = context.select<SessionController?, String?>((s) => s?.user?.avatarUrl);
    return Semantics(
      container: true,
      label: l.pscWhoGroup,
      child: Column(
        children: [
          if (participants.isEmpty)
            ApplyChoiceCard(
              title: l.svcWhoSelf,
              subtitle: l.pscGuestName,
              selected: true,
              onTap: null,
              leading: _WhoAvatar(name: l.svcWhoSelf),
            ),
          for (final x in participants)
            ApplyChoiceCard(
              title: x.name.isEmpty ? l.svcWhoSelf : x.name,
              subtitle: _role(l, x),
              selected: selectedId == x.id,
              onTap: () => onSelect(x.id),
              detail: _fit(l, x),
              leading: _WhoAvatar(name: x.name, child: x.relation == Relation.child, url: x.relation == Relation.self ? selfUrl : null),
            ),
        ],
      ),
    );
  }
}

/// Kişi kartının dairesi: [url] varsa profil görseli; yoksa, yüklenirken ve yüklenemezse baş harf.
class _WhoAvatar extends StatelessWidget {
  const _WhoAvatar({required this.name, this.child = false, this.url});

  static const double _size = 40;

  final String name;
  final bool child;
  final String? url;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Baş harf büyük yazıda dairede kalır (WCAG 1.4.4).
    final fallback = Padding(
      padding: const EdgeInsets.all(4),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase(),
          maxLines: 1,
          style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink),
        ),
      ),
    );
    return Container(
      width: _size,
      height: _size,
      decoration: BoxDecoration(color: child ? p.yelS : p.tealS, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: switch (url) {
        final url? when url.isNotEmpty => ExcludeSemantics(
          child: ClipOval(
            child: CachedNetworkImage(
              imageUrl: url,
              width: _size,
              height: _size,
              fit: BoxFit.cover,
              memCacheWidth: (2 * _size * MediaQuery.devicePixelRatioOf(context)).round(),
              placeholder: (_, _) => Center(child: fallback),
              errorWidget: (_, _, _) => Center(child: fallback),
            ),
          ),
        ),
        _ => fallback,
      },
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
            ApplyTarget(
              id: ApplyTargetId.swim,
              child: ApplyAttentionFrame(
                error: vm.showMissing && vm.swimMissing,
                message: l.eksikCheckError,
                child: ApplyCheckRow(
                  label: l.svcApplyRequired(l.svcSwimConfirm),
                  semanticLabel: requiredFieldSemantics(l, l.svcSwimConfirm),
                  value: vm.swimConfirmed,
                  onChanged: (v) => vm.setSwimConfirmed(value: v),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Gönder çubuğu: sunucu hatası (ve çözüm düğmesi), eksikler listesi, gönder düğmesi.
/// Eksik varken sarı kutu "Önce bunları tamamla: …" ve "Göster" yazar; kutuya ya da kapalı düğmeye dokununca
/// [onShowMissing] ilk eksiğe götürür.
class ApplySubmitBar extends StatelessWidget {
  const ApplySubmitBar({super.key, required this.vm, required this.onSubmit, required this.onUploadDocs, this.onShowMissing});

  final ApplicationFormViewModel vm;
  final VoidCallback onSubmit;
  final VoidCallback? onShowMissing;

  /// Uygunluk hatasında belge yükleme (Belgelerim).
  final VoidCallback onUploadDocs;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final m = vm.missing;
    final items = [
      if (m.group) l.svcApplyMissingGroup,
      if (m.confirmation) l.pscMissingConfirm,
      ...m.fields,
      ...m.consents,
      ...m.declarations,
      ...m.documents,
      if (m.swim) l.svcApplyMissingSwim,
      if (m.waitlist) l.svcApplyMissingWaitlist,
    ];
    final error = vm.submitError;
    // Site `basvuru` sayfası `dugmeEtiketi` (ortak karar 0071): bekleme listesi, incelemeye giden başvuru, ücretli kayıt,
    // ücretsiz kayıt.
    final label = vm.willWaitlist
        ? l.svcApplySubmitWaitlist
        : vm.submitsForReview
        ? l.kyeSubmitApplication
        : vm.program?.paid ?? false
        ? l.kyeSubmitRegisterPay
        : l.kyeSubmitComplete;
    return StickyBottomBar(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null && !vm.outsideAudience) ...[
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
          if (items.isNotEmpty && vm.state.dataOrNull != null && !vm.outsideAudience) ...[
            _MissingBox(text: l.eksikBarText(items.join(', ')), onShow: onShowMissing),
            const SizedBox(height: 8),
          ],
          if (vm.paysAfterReview && !vm.noSelfRegistration && !vm.outsideAudience) ...[
            Text(
              l.kyiReviewPayNote,
              textAlign: TextAlign.center,
              style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut, height: 1.35),
            ),
            const SizedBox(height: 8),
          ],
          // `kayitEylemi: YOK`: vatandaş kendisi kaydolamaz, düğme yok.
          if (vm.noSelfRegistration)
            const SizedBox.shrink()
          // Personele özel programda hedef kitlede olmayan kişi: düğme yerine açıklama (site `ProgramPersonelNotu`).
          else if (vm.outsideAudience)
            const StaffOnlyNote()
          // Eksik varken kapalı düğmeye dokunmak da eksiği gösterir (ekran okuyucuda "Göster" düğmesi var).
          else if (items.isNotEmpty && !vm.canSubmit && onShowMissing != null && !vm.submitting)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: onShowMissing,
              child: AppButton(label: label, busy: vm.submitting, onPressed: null),
            )
          else
            AppButton(label: label, busy: vm.submitting, onPressed: vm.canSubmit ? onSubmit : null),
        ],
      ),
    );
  }
}

/// Gönder çubuğundaki eksik kutusu: sarı zemin, uyarı ikonu, eksiklerin adları ve "Göster". Dokununca ilk eksiğe gider.
class _MissingBox extends StatelessWidget {
  const _MissingBox({required this.text, required this.onShow});

  final String text;
  final VoidCallback? onShow;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final br = BorderRadius.circular(14);
    return Pressable(
      onTap: onShow,
      borderRadius: br,
      semanticLabel: text,
      semanticHint: onShow == null ? null : l.eksikBarShowHint,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(color: p.warningSoft, borderRadius: br),
        child: ExcludeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: AppIcon(SvcIcons.alert, size: 16, color: p.warningText, strokeWidth: 2.6),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: UnbrokenText(text, style: AppTypography.body(13, weight: FontWeight.w800, color: p.warningText, height: 1.35)),
              ),
              if (onShow != null) ...[
                const SizedBox(width: 10),
                Text(
                  l.eksikBarShow,
                  style: AppTypography.body(13, weight: FontWeight.w900, color: p.warningText).copyWith(
                    decoration: TextDecoration.underline,
                    decorationColor: p.warningText,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
