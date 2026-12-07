import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/program_application.dart';
import '../../../../data/models/services/program_conditions.dart';
import '../../../../l10n/l10n.dart';
import 'apply_parts.dart';

/// Yaş bandı etiketi ("6–9 yaş", "16 yaş ve üzeri"); bantsız şartta null.
String? conditionBand(AppLocalizations l, int? min, int? max) => switch ((min, max)) {
  (final a?, final b?) => l.svcCondAgeRange('$a', '$b'),
  (final a?, null) => l.svcCondAgeMin('$a'),
  (null, final b?) => l.svcCondAgeMax('$b'),
  _ => null,
};

/// Bilinen beyan kodu uygulama dilinde; diğerleri sunucunun (kayıtta saklanan) metni.
String declarationText(AppLocalizations l, ConditionDeclaration d) => switch (d.code) {
  'YUZME_BILEN' => l.svcCondDeclSwim,
  'REFAKATCI' => l.svcCondDeclEscort,
  'VELI_IZNI' => l.svcCondDeclParent,
  'SAGLIK_BEYANI' => l.svcCondDeclHealth,
  _ => d.text.isEmpty ? d.code : d.text,
};

/// Ücret muafiyeti niteliğinin adı (`engelli` → "engelli bireyler"); bilinmiyorsa kod.
String exemptionGroup(AppLocalizations l, String code) => switch (code.replaceAll(':', '_')) {
  'engelli' => l.svcCondGroupDisabled,
  'sehit_yakini' => l.svcCondGroupMartyr,
  'gazi' => l.svcCondGroupVeteran,
  'gazi_yakini' => l.svcCondGroupVeteranRelative,
  'ogrenci' => l.svcCondGroupStudent,
  'ogrenci_ilkokul' => l.svcCondGroupPrimary,
  'ogrenci_ortaokul' => l.svcCondGroupMiddle,
  'ogrenci_lise' => l.svcCondGroupHigh,
  'ogrenci_universite' => l.svcCondGroupUniversity,
  'personel' => l.svcCondGroupStaff,
  _ => code,
};

/// Personel onaylı yeterlilik nedeni (ön denetimde).
const competenceReasonCode = 'uygunluk.yeterlilik';

/// Katılım şartı kartı: bant + başlık, durum rozeti, notlar, beyan kutuları ve "Belge yükle".
/// Sağlanan şartta kutu gösterilmez (beyana gerek yok).
class ConditionCard extends StatelessWidget {
  const ConditionCard({
    super.key,
    required this.item,
    required this.met,
    required this.declared,
    required this.onDeclare,
    required this.onUpload,
  });

  final ConditionItem item;

  /// Sunucu sağlandı dedi ya da beyan kutuları yeterince işaretli.
  final bool met;
  final bool Function(String code) declared;
  final void Function(String code, {required bool value}) onDeclare;
  final ValueChanged<String> onUpload;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final band = conditionBand(l, item.ageMin, item.ageMax);
    final missing = item.status == ConditionStatus.missing;
    final badge = met
        ? (l.svcCondMet, p.successSoft, p.successText)
        : missing
        ? (item.declarations.isNotEmpty ? l.svcCondDeclare : l.svcCondMissing, item.required ? p.warningSoft : p.sf2, item.required ? p.warningText : p.mut)
        : null;
    Widget note(String text) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(text, style: AppTypography.body(12, color: p.mut, height: 1.35)),
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  band == null ? item.title : '$band: ${item.title}',
                  style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink, height: 1.3),
                ),
              ),
              if (badge case (final label, final bg, final fg)) ...[
                const SizedBox(width: 8),
                TagBadge(label: label, background: bg, foreground: fg, fontSize: 12),
              ],
            ],
          ),
          if (item.isCompetence && item.status != ConditionStatus.met) note(l.svcCondCompetence),
          if (missing && item.documentType != null && item.declarationReplacesDocument) note(l.svcCondEscortOrDoc),
          if (item.status != ConditionStatus.met && item.declarations.isNotEmpty) ...[
            const SizedBox(height: 4),
            for (final d in item.declarations)
              ApplyCheckRow(
                label: declarationText(l, d),
                value: declared(d.code),
                onChanged: (v) => onDeclare(d.code, value: v),
              ),
          ],
          if (item.uploadType case final type?)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton.text(label: l.svcCondUpload, expand: false, onPressed: () => onUpload(type)),
            ),
        ],
      ),
    );
  }
}

/// Veli eşlikli bant: velinin de kayıt olduğu ve ücreti.
class ParentRegistrationNotice extends StatelessWidget {
  const ParentRegistrationNotice({super.key, required this.fee});

  final double fee;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return ApplyNotice(
      text: l.svcParentRegTitle,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 24, top: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.svcParentRegBody, style: AppTypography.body(12, color: p.ink, height: 1.35)),
            const SizedBox(height: 4),
            Text(
              fee > 0 ? l.svcParentRegFee(Fmt.currency(fee)) : l.svcParentRegFree,
              style: AppTypography.body(12, weight: FontWeight.w900, color: p.ink),
            ),
          ],
        ),
      ),
    );
  }
}

/// Uygunluk engelinin nedenleri: her biri kendi metni, yeterlilikte eğitmen notu, eksik belgede "Belge yükle".
class PrecheckReasons extends StatelessWidget {
  const PrecheckReasons({super.key, required this.reasons, required this.onUpload});

  final List<PrecheckItem> reasons;
  final ValueChanged<String> onUpload;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 24, top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final r in reasons) ...[
            Text(r.message, style: AppTypography.body(12, weight: FontWeight.w800, color: p.pinkT, height: 1.35)),
            if (r.code == competenceReasonCode) Text(l.svcCondCompetence, style: AppTypography.body(12, color: p.mut, height: 1.35)),
            if (documentTypeOfAction(r.action) case final type?)
              AppButton.text(label: l.svcCondUpload, expand: false, onPressed: () => onUpload(type)),
            const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }
}
