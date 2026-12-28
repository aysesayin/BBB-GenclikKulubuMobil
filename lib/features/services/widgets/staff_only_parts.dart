import 'package:flutter/material.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/services/program_application.dart';
import '../../../data/models/services/program_conditions.dart';
import '../../../l10n/l10n.dart';

// Personele özel program (ortak karar 0078; site `ProgramPersonelEtiketi`, `ProgramPersonelNotu`). Kişinin hedef
// kitlede olup olmadığına sunucu karar verir: uygulama nitelik okuyup program gizlemez ya da kayıt kapatmaz.

/// Ön denetim ya da yer tutma "hedef kitlede değil" dedi (`uygunluk.hedef_kitle`): engelin kendi kodu ya da uygunluk
/// engelinin nedenleri (`nedenler[].kod`).
bool audienceBlocked({Precheck? precheck, AppException? error}) {
  bool audience(PrecheckItem? i) => i?.code == ConditionItem.audienceReasonCode;
  if (audience(precheck?.block) || (precheck?.reasons.any(audience) ?? false)) return true;
  if (error == null) return false;
  if (error.code == ConditionItem.audienceReasonCode) return true;
  final reasons = error.extras['nedenler'];
  return reasons is List && reasons.any((r) => r is Map && r['kod'] == ConditionItem.audienceReasonCode);
}

/// "Personele özel" etiketi: sarı (uyarı) zemin, kalın kısa metin.
class StaffOnlyTag extends StatelessWidget {
  const StaffOnlyTag({super.key, this.fontSize = 12});

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Büyük yazıda etiket yazıyla birlikte uzar, kesilmez (WCAG 1.4.4).
    return Container(
      constraints: const BoxConstraints(minHeight: 24),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: p.warningSoft, borderRadius: BorderRadius.circular(14)),
      child: Center(
        widthFactor: 1,
        child: Text(context.l10n.pprTag, style: AppTypography.body(fontSize, weight: FontWeight.w900, color: p.warningText)),
      ),
    );
  }
}

/// Kayıt düğmesinin yerindeki açıklama: "Bu program yalnız belediye ve bağlı kuruluş personeline açık."
class StaffOnlyNote extends StatelessWidget {
  const StaffOnlyNote({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      liveRegion: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(18)),
        alignment: AlignmentDirectional.centerStart,
        child: Text(context.l10n.pprNote, style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink, height: 1.35)),
      ),
    );
  }
}
