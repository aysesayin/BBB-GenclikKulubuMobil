import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/view_state.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/account_ops.dart';
import '../../../../data/models/profile/child_approval.dart';
import '../../../../data/models/profile/child_profile.dart';
import '../../../../data/repositories/profile_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../profile/children/view_model/child_approval_types.dart';
import '../../../profile/children/view_model/children_view_model.dart';
import '../../../profile/children/widgets/child_add_card.dart';
import '../../../profile/children/widgets/child_approval_sheet.dart';
import '../../../profile/children/widgets/child_input_formatters.dart';
import '../../../profile/widgets/profile_ui.dart';
import '../view_model/program_fit_rule.dart';
import 'fit_parts.dart';

/// Başvurudan çocuk ekleme sonucu: eklendi ([child] adı henüz gelmemiş olabilir) ya da eklenmedi.
class AddChildOutcome {
  const AddChildOutcome({this.child});

  final ChildProfile? child;
}

/// U8 · Başvuru ekranında "Çocuğunu ekle": T.C. kimlik no, doğum tarihi (yazarken programa uyup uymadığı görünür), veli
/// beyanı; MERNİS ile doğrulanınca döner. Çocuk başka veliye bağlıysa veli onayı akışı açılır. Kapatılırsa null.
Future<AddChildOutcome?> addChildForProgram(BuildContext context, ProgramFitInfo program) async {
  final result = await AppSheet.show<Object>(
    context,
    builder: (_) => ChangeNotifierProvider(
      create: (_) => ChildrenViewModel(sl<ProfileRepository>())..load(),
      child: _AddBody(program: program),
    ),
  );
  if (result is AddChildOutcome) return result;
  if (result is! List<ChildApprovalParent> || !context.mounted) return null;
  // Çocuk başka veliye bağlı: veli onayı (veli seç → kod ya da velinin hesabından onay).
  final approval = await showChildApprovalSheet(context, result);
  if (approval == null || !context.mounted) return null;
  final text = childApprovalOutcomeText(context.l10n, approval);
  if (approval.outcome != ChildApprovalOutcome.approved) {
    if (text != null) showProfileSnack(context, text);
    return null;
  }
  Haptics.medium();
  return AddChildOutcome(child: approval.request?.added);
}

class _AddBody extends StatefulWidget {
  const _AddBody({required this.program});

  final ProgramFitInfo program;

  @override
  State<_AddBody> createState() => _AddBodyState();
}

class _AddBodyState extends State<_AddBody> {
  final _tckn = TextEditingController();
  final _birth = TextEditingController();

  @override
  void initState() {
    super.initState();
    _birth.addListener(_onBirth);
  }

  void _onBirth() => setState(() {});

  @override
  void dispose() {
    _birth.removeListener(_onBirth);
    _tckn.dispose();
    _birth.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final vm = context.read<ChildrenViewModel>();
    FocusScope.of(context).unfocus();
    final result = await vm.add(tckn: _tckn.text, birthDate: _birth.text);
    if (!mounted) return;
    final parents = result == null ? vm.takeApprovalParents() : null;
    // KVKK: başarıdan sonra ya da veli onayına geçerken T.C. alanda kalmaz.
    if (result != null || parents != null) {
      _tckn.clear();
      _birth.clear();
    }
    if (parents != null) {
      Navigator.of(context).pop(parents);
      return;
    }
    if (result == null) return;
    Haptics.medium();
    Navigator.of(context).pop(AddChildOutcome(child: result.added));
  }

  Future<void> _reconnect() async {
    final error = await context.read<ChildrenViewModel>().reconnect();
    if (error != null && mounted) showProfileSnack(context, errorMessageOf(context, error));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<ChildrenViewModel>();
    final e = widget.program;
    final loading = vm.state is ViewLoading || vm.state is ViewIdle;
    final state = vm.addState;
    final enabled = loading || state == AccountOpState.open;
    final dateError = vm.dateInvalid ? l.profileErrDate : (vm.dateFuture ? l.profileChildFutureDate : null);
    final alert = ChildAddCard.alertText(context, vm);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Flexible(
              child: Semantics(
                header: true,
                child: Text(l.pbAddChild, style: AppTypography.display(22, color: p.ink)),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: TagBadge(
                label: l.pbForProgram(
                  e.sport.isEmpty ? e.categoryLabel : l.coverSportName(e.sport.replaceAll('-', '_')),
                ),
                background: p.tealS,
                foreground: p.ink,
                fontSize: 12,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          ApiConfig.isLive ? l.profileChildNoteLive : l.profileChildNote,
          style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut, height: 1.4),
        ),
        const SizedBox(height: 16),
        if (!loading && state == AccountOpState.reconnect) ...[
          Text(l.childrenAddReconnectBody, style: AppTypography.body(14, color: p.ink, height: 1.4)),
          const SizedBox(height: 16),
          AppButton.outline(
            label: l.profileChildReloginAction,
            busy: vm.reconnecting,
            onPressed: () => unawaited(_reconnect()),
          ),
        ] else ...[
          AppTextField(
            label: l.profileChildTckn,
            controller: _tckn,
            enabled: enabled,
            keyboardType: TextInputType.number,
            inputFormatters: const [
              GroupedDigitsFormatter([3, 3, 3, 2]),
            ],
            letterSpacing: 1,
            textInputAction: TextInputAction.next,
            errorText: vm.tcknIssue == null ? null : validationText(l, vm.tcknIssue!),
            onChanged: (_) => vm.clearIssues(),
          ),
          const SizedBox(height: 14),
          AppTextField(
            label: l.profileChildBirth,
            controller: _birth,
            enabled: enabled,
            hint: l.profileChildBirthHint,
            keyboardType: TextInputType.number,
            inputFormatters: const [DateDotsFormatter()],
            textInputAction: TextInputAction.done,
            errorText: dateError,
            onChanged: (_) => vm.clearIssues(),
            onSubmitted: (_) => unawaited(_submit()),
          ),
          _FitPreview(program: e, birth: _birth.text),
          const SizedBox(height: 10),
          ChildDeclarationRow(
            value: vm.declared,
            missing: vm.declarationMissing,
            onChanged: enabled ? vm.setDeclared : null,
          ),
          if (alert != null) ...[const SizedBox(height: 12), InlineAlert(alert)],
          const SizedBox(height: 16),
          AppButton(
            label: l.profileChildSubmit,
            busy: vm.submitting || loading,
            onPressed: state == AccountOpState.open ? () => unawaited(_submit()) : null,
          ),
          const SizedBox(height: 10),
          Text(
            l.pbBackWithChild,
            textAlign: TextAlign.center,
            style: AppTypography.body(12, weight: FontWeight.w700, color: p.mut),
          ),
        ],
      ],
    );
  }
}

/// Doğum tarihi tamamlanınca: "9 yaş · 7–9 yaş seansına uygun" (yeşil) ya da "16 yaş · yaş sınırı 7–15" (kırmızı).
class _FitPreview extends StatelessWidget {
  const _FitPreview({required this.program, required this.birth});

  final ProgramFitInfo program;
  final String birth;

  @override
  Widget build(BuildContext context) {
    final date = ChildrenViewModel.parseDate(birth);
    final age = ProgramAgeRule.ageOn(date, DateTime.now());
    final limited = program.ageMin != null || program.ageMax != null || program.groups.isNotEmpty;
    if (age == null || !limited) return const SizedBox.shrink();
    final p = context.palette;
    final l = context.l10n;
    final fit = ProgramAgeRule.of(program, ApplyPerson(id: '', name: '', age: age, child: true));
    final ok = fit.ok;
    final labels = fit.groups.map((g) => groupShort(l, g)).toSet();
    final text = !ok
        ? l.pbChildNotFit(age, ageSpan(l, fit.min, fit.max))
        : labels.length == 1
        ? l.pbChildFitsGroup(age, labels.single)
        : l.pbChildFits(age);
    final (bg, fg) = ok ? (p.successSoft, p.successText) : (p.errorSoft, p.errorText);
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(top: 12),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        clipBehavior: Clip.antiAlias,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 5, color: fg),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Row(
                    children: [
                      AppIcon(ok ? AppIcons.check : AppIcons.close, size: 16, color: fg, strokeWidth: 3),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          text,
                          style: AppTypography.body(14, weight: FontWeight.w900, color: fg),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
