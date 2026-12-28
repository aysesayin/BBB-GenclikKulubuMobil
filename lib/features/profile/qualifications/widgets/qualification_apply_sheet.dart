import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/account_extras.dart';
import '../../../../data/models/profile/account_ops.dart';
import '../../../../data/repositories/account_extras_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/document_picker.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/qualification_apply_view_model.dart';
import 'qualification_texts.dart';

/// Sheet sonucu: başvuru alındı ya da merkez işlemi engelledi (yeniden bağlan / yakında).
class QualificationApplyOutcome {
  const QualificationApplyOutcome({this.applied = false, this.blocked});

  final bool applied;
  final AccountOpState? blocked;
}

Future<QualificationApplyOutcome?> showQualificationApplySheet(
  BuildContext context, {
  required List<String> types,
  required String? childId,
  required String personName,
}) => AppSheet.show<QualificationApplyOutcome>(
  context,
  builder: (_) => ChangeNotifierProvider(
    create: (_) => QualificationApplyViewModel(sl<AccountExtrasRepository>(), types: types, childId: childId),
    child: _Form(personName: personName),
  ),
);

class _Form extends StatelessWidget {
  const _Form({required this.personName});

  final String personName;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<QualificationApplyViewModel>();
    final p = context.palette;
    final l = context.l10n;
    final issues = vm.issues;
    // Gönderince beliren alan hataları ekran okuyucuda da okunur (WCAG 3.3.1 / 4.1.3).
    Widget error(String text) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Semantics(liveRegion: true, child: Text(text, style: AppTypography.body(12, color: p.errorText))),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l.hsqApplyTitle, style: AppTypography.display(24, color: p.ink))),
        const SizedBox(height: 4),
        Text(l.hsqApplyPerson(personName), style: AppTypography.body(14, color: p.mut)),
        CapsLabel(l.hsqApplyType, padding: const EdgeInsets.only(top: 18, bottom: 8)),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in vm.types)
              FilterPill(label: qualificationTypeName(l, t), selected: vm.type == t, onTap: () => vm.setType(t)),
          ],
        ),
        if (issues.contains(QualificationFormIssue.type)) error(l.hsqApplyErrType),
        if (vm.needsRate) ...[
          const SizedBox(height: 16),
          AppTextField(
            key: ValueKey('rate-${vm.type}'),
            label: l.hsqApplyRate,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
            errorText: issues.contains(QualificationFormIssue.rate) ? l.hsqApplyErrRate : null,
            onChanged: vm.setRate,
          ),
        ],
        if (vm.relations.isNotEmpty) ...[
          CapsLabel(l.hsqApplyRelation, padding: const EdgeInsets.only(top: 16, bottom: 8)),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in vm.relations)
                FilterPill(label: relationName(l, r), selected: vm.relation == r, onTap: () => vm.setRelation(r)),
            ],
          ),
          if (issues.contains(QualificationFormIssue.relation)) error(l.hsqApplyErrRelation),
        ],
        CapsLabel(l.hsqApplyDocs, padding: const EdgeInsets.only(top: 18, bottom: 6)),
        Text(l.hsqApplyDocsHint, style: AppTypography.body(12, color: p.mut)),
        const SizedBox(height: 8),
        for (final (i, _) in vm.documents.indexed)
          _DocumentRow(label: l.hsqApplyDocName(i + 1), onRemove: () => vm.removeDocument(i)),
        if (vm.canAddDocument)
          AppButton.outline(label: l.hsqApplyAddDoc, icon: AppIcons.plus, onPressed: () => _pick(context, vm)),
        if (issues.contains(QualificationFormIssue.documents)) error(l.hsqApplyErrDocs),
        if (issues.contains(QualificationFormIssue.documentTooLarge)) error(l.hsqApplyErrDocTooLarge),
        const SizedBox(height: 14),
        _ConsentRow(
          label: vm.childId == null ? l.hsqApplyConsent : l.hsqApplyConsentChild,
          value: vm.consent,
          onChanged: vm.setConsent,
        ),
        if (issues.contains(QualificationFormIssue.consent)) error(l.hsqApplyErrConsent),
        if (vm.error case final e?) ...[const SizedBox(height: 12), InlineAlert(qualificationErrorText(context, e))],
        const SizedBox(height: 18),
        AppButton(label: l.hsqApplySubmit, busy: vm.submitting, onPressed: () => _submit(context, vm)),
      ],
    );
  }

  Future<void> _pick(BuildContext context, QualificationApplyViewModel vm) async {
    final picked = await pickDocument(context, files: qualificationExtensions);
    if (picked == null) return;
    final name = picked.name.toLowerCase();
    // Uzantıdan kanonik MIME (merkez PDF, JPEG, PNG kabul eder); kamera ve galeri JPEG verir.
    final mime = name.endsWith('.png') ? 'image/png' : (name.endsWith('.pdf') ? 'application/pdf' : 'image/jpeg');
    vm.addDocument(QualificationDocument(path: picked.path, mime: mime, sizeBytes: picked.sizeBytes));
  }

  Future<void> _submit(BuildContext context, QualificationApplyViewModel vm) async {
    final navigator = Navigator.of(context);
    final ok = await vm.submit();
    if (ok) {
      navigator.pop(const QualificationApplyOutcome(applied: true));
    } else if (vm.blocked case final b?) {
      navigator.pop(QualificationApplyOutcome(blocked: b));
    }
  }
}

class _DocumentRow extends StatelessWidget {
  const _DocumentRow({required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsetsDirectional.only(start: 14),
      decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(AppRadii.md)),
      child: Row(
        children: [
          AppIcon(AppIcons.check, size: 16, color: p.grnT),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink))),
          AppIconButton(icon: AppIcons.close, semanticLabel: context.l10n.hsqApplyRemoveDoc, onPressed: onRemove),
        ],
      ),
    );
  }
}

class _ConsentRow extends StatelessWidget {
  const _ConsentRow({required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MergeSemantics(
      child: Pressable(
        onTap: () => onChanged(!value),
        borderRadius: BorderRadius.circular(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(value: value, onChanged: (v) => onChanged(v ?? false), activeColor: p.teal),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(label, style: AppTypography.body(13, color: p.ink, height: 1.35)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
