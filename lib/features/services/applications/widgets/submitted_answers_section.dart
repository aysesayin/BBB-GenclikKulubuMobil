import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/network/api_result.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/application.dart';
import '../../../../data/models/services/program_application.dart';
import '../../../../data/repositories/application_repository.dart';
import '../../../../data/repositories/facility_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../apply/widgets/apply_parts.dart';
import '../view_model/submitted_answers_view_model.dart';

/// Başvuru ayrıntısında "Başvuru bilgilerin": gönderilen yanıtlar ve (kayıt sürüyorsa) düzenleme. Yanıt yoksa ya da
/// alınamazsa bölüm çizilmez.
class SubmittedAnswersSection extends StatelessWidget {
  const SubmittedAnswersSection({super.key, required this.app});

  final Application app;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    key: ValueKey('answers-${app.id}'),
    create: (_) => SubmittedAnswersViewModel(
      sl<ApplicationRepository>(),
      (id) => sl<FacilityRepository>().programApplication(id),
      registrationId: app.id,
      programId: app.sourceId,
      editable: app.isActive,
    )..load(),
    child: const _Body(),
  );
}

class _Body extends StatelessWidget {
  const _Body();

  Future<void> _edit(BuildContext context, SubmittedAnswersViewModel vm) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final fields = await vm.editFields();
    if (!context.mounted) return;
    if (fields case Failure()) {
      messenger.showSnackBar(SnackBar(content: Text(l.kytAnswersFormFailed)));
      return;
    }
    final list = fields.dataOrNull ?? const <ApplicationField>[];
    final answers = await AppSheet.show<Map<String, String>>(
      context,
      builder: (_) => AnswersEditSheet(fields: list, initial: vm.initialValues()),
    );
    if (answers == null || !context.mounted) return;
    final error = await vm.save(answers);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error == null ? l.kytAnswersSaved : errorMessageFor(l, error))));
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SubmittedAnswersViewModel>();
    final data = vm.state.dataOrNull;
    if (data == null) return const SizedBox.shrink();
    final p = context.palette;
    final l = context.l10n;
    final health = data.healthNote ?? '';
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(header: true, child: Text(l.kytAnswersTitle, style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink))),
              ),
              if (vm.canEdit)
                AppButton.text(label: l.kytAnswersEdit, expand: false, busy: vm.saving, onPressed: () => _edit(context, vm)),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.card), boxShadow: p.cardShadow),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final a in data.answers) _AnswerLine(label: a.label.isEmpty ? a.key : a.label, value: a.value),
                if (health.isNotEmpty) _AnswerLine(label: l.kytAnswersHealth, value: health),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AnswerLine extends StatelessWidget {
  const _AnswerLine({required this.label, required this.value});

  final String label, value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut)),
          const SizedBox(height: 2),
          Text(value, style: AppTypography.body(14, color: p.ink)),
        ],
      ),
    );
  }
}

/// Başvuru bilgilerini düzenleme alt sayfası: programın güncel formu, gönderilen değerlerle dolu. Kaydet hep açık;
/// zorunlu alan boşsa basınca alanın altında hata görünür ve eksikler söylenir (WCAG 3.3.1). Kaydette bütün
/// değerlerle döner (tam değiştirme).
class AnswersEditSheet extends StatefulWidget {
  const AnswersEditSheet({super.key, required this.fields, required this.initial});

  final List<ApplicationField> fields;
  final Map<String, String> initial;

  @override
  State<AnswersEditSheet> createState() => _AnswersEditSheetState();
}

class _AnswersEditSheetState extends State<AnswersEditSheet> {
  late final Map<String, String> _values = {
    for (final f in widget.fields) f.key: widget.initial[f.key] ?? '',
  };

  /// Kaydet'e basıldıktan sonra boş zorunlu alanlar hata gösterir.
  bool _tried = false;

  bool _missing(ApplicationField f) => f.required && (_values[f.key] ?? '').trim().isEmpty;

  void _set(String key, String v) => setState(() => _values[key] = v);

  void _save() {
    final missing = widget.fields.where(_missing).toList();
    if (missing.isEmpty) {
      Navigator.of(context).pop(Map.of(_values));
      return;
    }
    setState(() => _tried = true);
    context.announce(context.l10n.a11yServicesFormMissing(missing.map((f) => f.label).join(', ')));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l.kytAnswersEditTitle, style: AppTypography.display(22, color: p.ink))),
        const SizedBox(height: 6),
        Text(l.kytAnswersEditHint, style: AppTypography.body(13, color: p.mut, height: 1.4)),
        if (widget.fields.any((f) => f.required)) const RequiredLegend(padding: EdgeInsets.only(top: 6)),
        const SizedBox(height: 16),
        for (final f in widget.fields) _field(context, f),
        const SizedBox(height: 8),
        AppButton(label: l.kytAnswersSave, onPressed: _save),
        const SizedBox(height: 8),
        AppButton.text(label: l.commonCancel, onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }

  Widget _field(BuildContext context, ApplicationField f) {
    final l = context.l10n;
    final label = f.required ? l.svcApplyRequired(f.label) : f.label;
    final a11y = f.required ? requiredFieldSemantics(l, f.label) : null;
    final error = _tried && _missing(f) ? l.a11yServicesFieldRequiredError : null;
    final value = _values[f.key] ?? '';
    return switch (f.type) {
      ApplicationFieldType.text => ApplyTextAnswer(
          label: label,
          semanticLabel: a11y,
          errorText: error,
          initial: value,
          maxLength: f.maxLength,
          onChanged: (v) => _set(f.key, v),
        ),
      ApplicationFieldType.choice => ApplyChoice(
          label: label,
          semanticLabel: a11y,
          errorText: error,
          options: f.options,
          value: value,
          onChanged: (v) => _set(f.key, v),
        ),
      ApplicationFieldType.yesNo => ApplyChoice(
          label: label,
          semanticLabel: a11y,
          errorText: error,
          options: const ['EVET', 'HAYIR'],
          labels: [l.svcApplyYes, l.svcApplyNo],
          value: value,
          onChanged: (v) => _set(f.key, v),
        ),
    };
  }
}
