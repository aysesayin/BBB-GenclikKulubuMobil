// Başvuru ekranında kişinin programa uyumu: rozet metinleri ("Katılamaz · yaş sınırı 7–15"), "Kendi adına
// başvuramazsın" uyarısının nedeni ve "Çocuğunu ekle" satırı.
import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/program_application.dart';
import '../../../../l10n/l10n.dart';
import '../../../events/widgets/program_detail_parts.dart';
import '../../widgets/group_format.dart';
import '../view_model/program_fit_rule.dart';

/// Yaş aralığının kısa yazımı: "7–15", "7+", "15 ve altı".
String ageSpan(AppLocalizations l, int? min, int? max) => switch ((min, max)) {
  (final a?, final b?) => '$a–$b',
  (final a?, null) => '$a+',
  (null, final b?) => '0–$b',
  _ => '',
};

/// Seansın kısa adı (düğme ve rozet için): yaş aralığı, yoksa başlama saati, o da yoksa adı.
String groupShort(AppLocalizations l, ApplicationGroup g) {
  final ages = GroupFormat.ages(l, g.minAge, g.maxAge);
  if (ages.isNotEmpty) return ages;
  return g.start.isNotEmpty ? g.start.substring(0, g.start.length < 5 ? g.start.length : 5) : g.name;
}

/// Uyum rozeti: "Uygun · 7–9 yaş seansı" (uyan seansların yaşı tekse), "Uygun", "Katılamaz · yaş sınırı 7–15",
/// "Katılamaz · seanslar yalnız kadınlar için".
String? fitBadge(AppLocalizations l, PersonFit fit) {
  final labels = fit.groups.map((g) => groupShort(l, g)).toSet();
  return switch (fit.fit) {
    AgeFit.fits => labels.length == 1 ? l.pbFitsGroup(labels.single) : l.pbFits,
    AgeFit.tooYoung when fit.min != null => l.pbNotEligibleYet(fit.min!),
    AgeFit.tooYoung || AgeFit.tooOld => l.pbNotEligibleRange(ageSpan(l, fit.min, fit.max)),
    AgeFit.noGroup => switch (fit.reason) {
      NoGroupReason.womenOnly => l.pbNotEligibleWomen,
      NoGroupReason.menOnly => l.pbNotEligibleMen,
      NoGroupReason.genderMissing => l.pbNotEligibleGender,
      _ => l.pbNotEligibleGroups,
    },
    AgeFit.unknown => null,
  };
}

/// Kişinin katılamama nedeni, tam cümle ("Kendi adına başvuramazsın" uyarısı).
String blockText(AppLocalizations l, PersonFit fit) => switch (fit.fit) {
  AgeFit.noGroup => switch (fit.reason) {
    NoGroupReason.womenOnly => l.pbNoGroupWomen,
    NoGroupReason.menOnly => l.pbNoGroupMen,
    NoGroupReason.genderMissing => l.pbNoGroupGender,
    _ => l.pbNoGroupOther,
  },
  _ => l.pbProgramAges(ageSpan(l, fit.min, fit.max)),
};

/// Program kişiye göre sınırlı mı (yaş aralığı, yaşa ya da cinsiyete ayrılmış seanslar): değilse kişi kartlarında uyum
/// rozeti gösterilmez (herkese "Uygun" yazmak gürültü).
bool fitLimited(ProgramFitInfo e) =>
    e.ageMin != null || e.ageMax != null || e.groups.any((g) => g.minAge != null || g.maxAge != null || g.genderOnly);

/// "Kendi adına başvuramazsın": seçili kişi kendisi ve programa katılamıyor. Neden (yaş sınırı, seanslar yalnız
/// kadınlara...), uyan çocuğu varsa onu seçme ipucu, altta "Çocuğunu ekle".
class SelfBlockAlert extends StatelessWidget {
  const SelfBlockAlert({super.key, required this.fit, required this.hasChildren, required this.hasFittingChild, required this.onAddChild});

  final PersonFit fit;
  final bool hasChildren, hasFittingChild;
  final VoidCallback onAddChild;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: ProgramAlert(
        title: l.pbSelfBlockedTitle,
        body: blockText(l, fit),
        footer: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              hasFittingChild ? l.pbPickChildHint : l.pbAddChildHint,
              style: AppTypography.body(13, weight: FontWeight.w700, color: p.ink, height: 1.4),
            ),
            const SizedBox(height: 10),
            AddChildRow(sub: hasChildren ? l.pbAddAnotherSub : l.pbNoChildSub, onTap: onAddChild),
          ],
        ),
      ),
    );
  }
}

/// Uyum rozeti: uyan yeşil, uymayan açık kırmızı zeminde.
class FitBadge extends StatelessWidget {
  const FitBadge({super.key, required this.text, required this.ok});

  final String text;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (bg, fg) = ok ? (p.successSoft, p.successText) : (p.errorSoft, p.errorText);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(ok ? AppIcons.check : AppIcons.close, size: 12, color: fg, strokeWidth: 3),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              style: AppTypography.body(12, weight: FontWeight.w900, color: fg, height: 1.2),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Çocuğunu ekle" satırı: "Kendi adına başvuramazsın" uyarısının altında.
class AddChildRow extends StatelessWidget {
  const AddChildRow({super.key, required this.sub, required this.onTap});

  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final br = BorderRadius.circular(16);
    return Pressable(
      onTap: onTap,
      borderRadius: br,
      semanticLabel: '${l.pbAddChild}, $sub',
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: p.sf,
          borderRadius: br,
          border: Border.all(color: p.teal.withValues(alpha: .6), width: 2),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: p.teal, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: AppIcon(AppIcons.plus, size: 20, color: p.sf, strokeWidth: 3),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.pbAddChild,
                    style: AppTypography.body(15, weight: FontWeight.w900, color: p.teal),
                  ),
                  Text(
                    sub,
                    style: AppTypography.body(12, weight: FontWeight.w700, color: p.mut),
                  ),
                ],
              ),
            ),
            AppIcon(AppIcons.chevronRight, size: 18, color: p.teal, strokeWidth: 2.4),
          ],
        ),
      ),
    );
  }
}
