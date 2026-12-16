import 'package:flutter/material.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/account_ops.dart';
import '../../../../data/models/profile/child_approval.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/children_view_model.dart';
import 'child_input_formatters.dart';

/// I4 "Çocuk ekle" kartı, işlem durumuna göre tasarımdaki yerinde: açık → form; yeniden bağlan → kısa açıklama +
/// "Yeniden giriş yap"; yakında → aynı alanlar kapalı + "Yakında" hapı (dış bağlantı yok).
class ChildAddCard extends StatelessWidget {
  const ChildAddCard({
    super.key,
    required this.vm,
    required this.tckn,
    required this.birth,
    required this.onSubmit,
    required this.onReconnect,
  });

  final ChildrenViewModel vm;
  final TextEditingController tckn, birth;
  final VoidCallback onSubmit, onReconnect;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final state = vm.addState;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 18, 20, 24),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(l.profileChildAddTitle, style: AppTypography.display(20, color: p.ink)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (state == AccountOpState.reconnect) ...[
            Text(l.childrenAddReconnectBody, style: AppTypography.body(14, color: p.mut, height: 1.4)),
            const SizedBox(height: 16),
            AppButton.outline(label: l.profileChildReloginAction, busy: vm.reconnecting, onPressed: onReconnect),
          ] else
            ..._fields(context, enabled: state == AccountOpState.open),
        ],
      ),
    );
  }

  /// Formun altındaki uyarı (MERNİS, zaten ekli, reşit, sunucu hatası); yoksa null. Başvurudaki ekleme penceresi de
  /// kullanır.
  static String? alertText(BuildContext context, ChildrenViewModel vm) {
    final l = context.l10n;
    return switch (vm.issue) {
      ChildFormIssue.overAge => l.profileChildOverAge,
      ChildFormIssue.mernisFailed => l.profileChildMernisFailed,
      ChildFormIssue.alreadyAdded => l.profileChildAlreadyAdded,
      null => switch (vm.error) {
        null => null,
        RateLimitException(:final retryAfterSeconds?) => l.profileChildRateLimited(retryAfterSeconds),
        AppException(code: 'cocuk_ekleme.eklenemedi') => l.childrenAddFailed,
        // Veli onayı gerekli ama seçilebilecek veli gelmedi; ya da çocuğun veli sayısı sınırda (en çok 4).
        AppException(code: ChildApprovalCodes.needed) => l.childAprNeeded,
        AppException(code: ChildApprovalCodes.parentLimit) => l.childAprParentLimit,
        final e => errorMessageOf(context, e),
      },
    };
  }

  List<Widget> _fields(BuildContext context, {required bool enabled}) {
    final p = context.palette;
    final l = context.l10n;
    final tcknIssue = vm.tcknIssue;
    final dateError = vm.dateInvalid ? l.profileErrDate : (vm.dateFuture ? l.profileChildFutureDate : null);
    final alert = alertText(context, vm);
    return [
      AppTextField(
        label: l.profileChildTckn,
        controller: tckn,
        enabled: enabled,
        keyboardType: TextInputType.number,
        inputFormatters: const [
          GroupedDigitsFormatter([3, 3, 3, 2]),
        ],
        letterSpacing: 1,
        textInputAction: TextInputAction.next,
        errorText: tcknIssue == null ? null : validationText(l, tcknIssue),
        onChanged: (_) => vm.clearIssues(),
      ),
      const SizedBox(height: 14),
      AppTextField(
        label: l.profileChildBirth,
        controller: birth,
        enabled: enabled,
        hint: l.profileChildBirthHint,
        keyboardType: TextInputType.number,
        inputFormatters: const [DateDotsFormatter()],
        textInputAction: TextInputAction.done,
        errorText: dateError,
        onChanged: (_) => vm.clearIssues(),
        onSubmitted: (_) => onSubmit(),
      ),
      const SizedBox(height: 10),
      ChildDeclarationRow(value: vm.declared, missing: vm.declarationMissing, onChanged: enabled ? vm.setDeclared : null),
      if (alert != null) ...[const SizedBox(height: 14), InlineAlert(alert)],
      const SizedBox(height: 14),
      Text(ApiConfig.isLive ? l.profileChildNoteLive : l.profileChildNote, style: AppTypography.body(12, color: p.mut)),
    ];
  }
}

/// Veli beyanı: işaretlenmeden gönderilmez (sunucu da `sorumlulukBeyani` ister). [onChanged] null → kapalı.
class ChildDeclarationRow extends StatelessWidget {
  const ChildDeclarationRow({super.key, required this.value, required this.missing, required this.onChanged});

  final bool value, missing;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final change = onChanged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Pressable(
          onTap: change == null ? null : () => change(!value),
          haptic: PressHaptic.selection,
          borderRadius: BorderRadius.circular(12),
          semanticLabel: l.profileChildDeclaration,
          child: Semantics(
            checked: value,
            excludeSemantics: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(value: value, onChanged: change == null ? null : (v) => change(v ?? false), activeColor: p.teal),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        l.profileChildDeclaration,
                        style: AppTypography.body(13, color: change == null ? p.mut : p.ink, height: 1.35),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (missing)
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 2),
            child: Text(l.profileChildDeclarationRequired, style: AppTypography.body(12, color: p.errorText)),
          ),
      ],
    );
  }
}
