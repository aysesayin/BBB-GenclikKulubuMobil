import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/application.dart';
import '../../../../data/models/services/application_details.dart';
import '../../../../l10n/l10n.dart';
import '../../../profile/widgets/document_picker.dart';
import '../view_model/application_detail_view_model.dart';
import 'detail_parts.dart';

/// İstenen belgeler (proje kararı 0013): karar, personel notu; geri çevrilen belge yeni dosyayla yeniden yüklenir.
class DetailDocumentsSection extends StatelessWidget {
  const DetailDocumentsSection({super.key, required this.documents});

  final List<RegistrationDocument> documents;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final review = context.watch<ApplicationDetailViewModel>().app.status == ApplicationStatus.documentReview;
    return DetailSection(
      title: l.kyiDocsTitle,
      children: [
        if (review) DetailMuted(l.kyiDocsNotePending),
        for (final doc in documents) _DocumentRow(doc),
      ],
    );
  }
}

class _DocumentRow extends StatelessWidget {
  const _DocumentRow(this.doc);

  final RegistrationDocument doc;

  Future<void> _reupload(BuildContext context) async {
    final vm = context.read<ApplicationDetailViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final file = await pickDocument(context);
    if (file == null || !context.mounted) return;
    if (file.tooLarge) {
      showDetailToast(messenger, l.kyiReqDocumentTooLarge);
      return;
    }
    final error = await vm.reuploadDocument(doc, path: file.path, name: file.name);
    showDetailToast(messenger, error == null ? l.kyiDocUploaded(doc.name) : errorMessageFor(l, error));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = context.watch<ApplicationDetailViewModel>();
    final decision = switch (doc.decision) {
      DocumentDecision.pending => l.kyiDocDecisionPending,
      DocumentDecision.approved => l.kyiDocDecisionApproved,
      DocumentDecision.rejected => l.kyiDocDecisionRejected,
      DocumentDecision.unknown => l.svcReqUnknown,
    };
    return DetailLine(
      title: doc.required ? doc.name : '${doc.name} (${l.kyiDocOptional})',
      subtitle: [
        if (doc.fromEarlier) l.kyiDocFromEarlier,
        if (doc.fileName case final f?) l.kyiDocFile(f),
        if (doc.note case final n?) l.kyiDocStaffNote(n),
      ].join('\n'),
      trailing: decision,
      action: doc.canReupload
          ? AppButton.outline(
              label: l.kyiDocReupload,
              expand: false,
              busy: vm.isBusy(doc.id),
              onPressed: vm.isBusy(doc.id) ? null : () => _reupload(context),
            )
          : null,
    );
  }
}
