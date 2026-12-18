import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/application_details.dart';
import '../../../../l10n/l10n.dart';
import '../../../profile/widgets/document_picker.dart';
import '../view_model/application_form_view_model.dart';
import 'apply_form_sections.dart';
import 'apply_parts.dart';
import 'missing_parts.dart';

/// Başvurudaki istenen belgeler (proje kararı 0013; site `IstenenBelgeler`): programın her belge şartı için ad,
/// açıklama, zorunluluk ve dosya. Seçilen dosya hemen yüklenir; önceki geçerli kararla karşılanan şartta yükleme yok.
/// Belgeleri personel inceler, başvuru o sırada "Belge incelemede" olur.
/// [step] verilirse başlık numaralı ([ApplyStepTitle]); bölüm boşsa çağrılmaz.
List<Widget> requiredDocumentsSection(BuildContext context, ApplicationFormViewModel vm, {int Function()? step}) {
  final docs = vm.requiredDocuments;
  if (docs.isEmpty) return const [];
  final l = context.l10n;
  return [
    if (step != null) ApplyStepTitle(step: step(), text: l.kyiDocsTitle) else ApplySectionTitle(l.kyiDocsTitle),
    ApplyNotice(text: l.kyiFormDocsHint),
    const SizedBox(height: 10),
    for (final d in docs)
      ApplyTarget(
        id: ApplyTargetId.document(d.id),
        child: RequiredDocumentCard(key: ValueKey('reqdoc-${d.id}'), doc: d, vm: vm),
      ),
  ];
}

class RequiredDocumentCard extends StatelessWidget {
  const RequiredDocumentCard({super.key, required this.doc, required this.vm});

  final RequiredDocument doc;
  final ApplicationFormViewModel vm;

  Future<void> _pick(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final file = await pickDocument(context);
    if (file == null || !context.mounted) return;
    if (file.tooLarge) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l.kyiReqDocumentTooLarge)));
      return;
    }
    await vm.uploadDocument(doc, path: file.path, name: file.name);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final uploaded = vm.uploadedDocument(doc.id);
    final busy = vm.documentUploading(doc.id);
    final failed = vm.documentFailed(doc.id);
    final (status, color) = switch (doc) {
      _ when !doc.needsUpload => (l.kyiFormDocApprovedBefore, p.grnT),
      _ when failed => (l.kyiFormDocFailed, p.pinkT),
      _ when uploaded != null => (l.kyiFormDocReady(uploaded.name), p.grnT),
      _ => (null, p.mut),
    };
    // Kişi "Göster"e dokunduysa yüklenmemiş zorunlu belge kırmızı çerçeveli (kenar hep 2 px: içerik kaymaz).
    final error = vm.showMissing && vm.documentMissing(doc);
    return AnimatedContainer(
      duration: AppDurations.chip,
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: error ? p.errorSoft : p.sf,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: error ? p.error : Colors.transparent, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Ekran okuyucu "yıldız" değil "zorunlu" der (WCAG 1.3.1); "*" anlamı formun başında yazılı.
          Semantics(
            label: doc.required ? requiredFieldSemantics(l, doc.name) : null,
            excludeSemantics: doc.required,
            child: Text(
              doc.required ? l.svcApplyRequired(doc.name) : '${doc.name} (${l.kyiDocOptional})',
              style: AppTypography.body(14, weight: FontWeight.w900, color: p.ink, height: 1.3),
            ),
          ),
          if (doc.description case final d? when d.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(d, style: AppTypography.body(12, color: p.mut, height: 1.35)),
            ),
          if (error) ApplyMissingNote(l.eksikDocError),
          if (status != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(status, style: AppTypography.body(12, weight: FontWeight.w800, color: color, height: 1.35)),
              ),
            ),
          if (doc.needsUpload) ...[
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton.outline(
                label: uploaded == null ? l.kyiFormDocPick : l.kyiFormDocChange,
                icon: uploaded == null ? AppIcons.plus : null,
                expand: false,
                busy: busy,
                onPressed: busy || vm.submitting ? null : () => _pick(context),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
