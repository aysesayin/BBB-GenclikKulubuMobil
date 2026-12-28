import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
      // Üç alan da zorunlu: görünür yıldız + not, ekran okuyucuda "…, zorunlu" (WCAG 3.3.2).
      const RequiredLegend(),
      const SizedBox(height: 10),
      _RequiredField(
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
      _RequiredField(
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
      ChildDeclarationRow(
        value: vm.declared,
        missing: vm.declarationMissing,
        markRequired: true,
        onChanged: enabled ? vm.setDeclared : null,
      ),
      if (alert != null) ...[const SizedBox(height: 14), InlineAlert(alert)],
      const SizedBox(height: 14),
      Text(ApiConfig.isLive ? l.profileChildNoteLive : l.profileChildNote, style: AppTypography.body(12, color: p.mut)),
    ];
  }
}

/// [AppTextField] görünümünde zorunlu alan: etiketin sonunda " *", alanın adı "Etiket, zorunlu".
class _RequiredField extends StatelessWidget {
  const _RequiredField({
    required this.label,
    required this.controller,
    required this.enabled,
    required this.keyboardType,
    required this.inputFormatters,
    required this.textInputAction,
    required this.errorText,
    required this.onChanged,
    this.hint,
    this.letterSpacing,
    this.onSubmitted,
  });

  final String label;
  final String? hint, errorText;
  final TextEditingController controller;
  final bool enabled;
  final TextInputType keyboardType;
  final List<TextInputFormatter> inputFormatters;
  final TextInputAction textInputAction;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final double? letterSpacing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FieldLabel(label, required: true),
        const SizedBox(height: 6),
        Semantics(
          label: fieldSemanticName(context.l10n, label, required: true),
          child: TextField(
            controller: controller,
            enabled: enabled,
            keyboardType: keyboardType,
            inputFormatters: inputFormatters,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            textInputAction: textInputAction,
            style: AppTypography.body(17, color: p.ink).copyWith(letterSpacing: letterSpacing),
            decoration: InputDecoration(hintText: hint, errorText: errorText, constraints: const BoxConstraints(minHeight: 52)),
          ),
        ),
      ],
    );
  }
}

/// Veli beyanı: işaretlenmeden gönderilmez (sunucu da `sorumlulukBeyani` ister). [onChanged] null → kapalı.
/// [markRequired] → metnin sonunda " *" ve adda "zorunlu" (formda zorunlu alan notu varken).
class ChildDeclarationRow extends StatelessWidget {
  const ChildDeclarationRow({
    super.key,
    required this.value,
    required this.missing,
    required this.onChanged,
    this.markRequired = false,
  });

  final bool value, missing, markRequired;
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
          semanticLabel: fieldSemanticName(l, l.profileChildDeclaration, required: markRequired),
          checked: value,
          child: ExcludeSemantics(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppSpacing.minTouch),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(value: value, onChanged: change == null ? null : (v) => change(v ?? false), activeColor: p.teal),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: FieldLabel(
                        l.profileChildDeclaration,
                        required: markRequired,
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
            padding: const EdgeInsetsDirectional.only(start: 12, top: 2),
            // Gönderince beliren uyarı ekran okuyucuda da okunur (WCAG 3.3.1 / 4.1.3).
            child: Semantics(
              liveRegion: true,
              child: Text(l.profileChildDeclarationRequired, style: AppTypography.body(12, color: p.errorText)),
            ),
          ),
      ],
    );
  }
}
