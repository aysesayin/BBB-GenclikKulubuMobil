import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/child_approval.dart';
import '../../../../data/repositories/profile_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../settings/widgets/live_contact_parts.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/child_approval_view_model.dart';

/// Veli onayı sheet'i (hesap karar 0005): ekleme `409 cocuk_ekleme.veli_onayi_gerekli` dönünce açılır. Adımlar: veli
/// seç → "Onay iste" → velinin kodunu gir ya da velinin hesabından onaylamasını bekle. Akış bitince sonuçla kapanır;
/// kişi sheet'i kapatırsa `null` (istek Bursa Hesabı'nda 24 saat açık kalır, onaylanınca liste eşitlenir).
Future<ChildApprovalResult?> showChildApprovalSheet(BuildContext context, List<ChildApprovalParent> parents) => AppSheet.show(
  context,
  builder: (_) => ChangeNotifierProvider(
    create: (_) => ChildApprovalViewModel(sl<ProfileRepository>(), parents: parents),
    child: const _ApprovalBody(),
  ),
);

/// Akış sonucunun kullanıcıya bildirimi (snack); onaylanınca eklenen çocuğun adıyla.
String? childApprovalOutcomeText(AppLocalizations l, ChildApprovalResult r) => switch (r.outcome) {
  ChildApprovalOutcome.approved => switch (r.request?.added) {
    final added? => l.profileChildAdded(added.displayName),
    null => l.profileChildAddedPending,
  },
  ChildApprovalOutcome.rejected => l.childAprRejected,
  ChildApprovalOutcome.expired => l.childAprExpired,
  ChildApprovalOutcome.closed => l.childAprClosed,
  ChildApprovalOutcome.cancelled => l.childAprCancelled,
  ChildApprovalOutcome.selectionExpired => l.childAprSelectionExpired,
  ChildApprovalOutcome.alreadyLinked => l.profileChildAlreadyAdded,
  // Ekleme kartı "Yeniden giriş yap" biçimine geçer; ayrıca bildirim yok.
  ChildApprovalOutcome.reconnect => null,
};

/// Onay isteyenin genel hata metni (kodu bilinenler yerelleştirilir; akışı bitirenler sonuç olarak döner).
String childApprovalErrorText(BuildContext context, AppException e) {
  final l = context.l10n;
  return switch (e) {
    RateLimitException(:final retryAfterSeconds?) => l.profileChildRateLimited(retryAfterSeconds),
    AppException(code: ChildApprovalCodes.parentLimit) => l.childAprParentLimit,
    NetworkException() => errorMessageOf(context, e),
    _ => l.childAprFailed,
  };
}

class _ApprovalBody extends StatefulWidget {
  const _ApprovalBody();

  @override
  State<_ApprovalBody> createState() => _ApprovalBodyState();
}

class _ApprovalBodyState extends State<_ApprovalBody> {
  final _code = TextEditingController();
  late final ChildApprovalViewModel _vm;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _vm = context.read<ChildApprovalViewModel>()..addListener(_onChange);
  }

  @override
  void dispose() {
    _vm.removeListener(_onChange);
    _code.dispose();
    super.dispose();
  }

  /// Akış bittiyse (kod, durum yoklaması, iptal) sheet sonuçla kapanır.
  void _onChange() {
    final result = _vm.result;
    if (result == null || _closing) return;
    _closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(result);
    });
  }

  Future<void> _submitCode() async {
    FocusScope.of(context).unfocus();
    await _vm.submitCode(_code.text);
    // Kod ekranda kalmaz (yanlışsa da yeniden yazılır).
    if (mounted) _code.clear();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ChildApprovalViewModel>();
    final l = context.l10n;
    final name = vm.parentName ?? l.childAprUnnamedParent;
    final general = vm.error == null ? null : childApprovalErrorText(context, vm.error!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...switch (vm.step) {
          ChildApprovalStep.pick => _pick(vm, l),
          ChildApprovalStep.code => _codeStep(vm, l, name),
          ChildApprovalStep.waiting => _waiting(vm, l, name),
        },
        if (general != null) ...[const SizedBox(height: 12), InlineAlert(general)],
        const SizedBox(height: 18),
        ..._actions(vm, l),
      ],
    );
  }

  List<Widget> _pick(ChildApprovalViewModel vm, AppLocalizations l) => [
    ContactSheetTitle(l.childAprPickTitle),
    const SizedBox(height: 10),
    ContactSheetNote(l.childAprPickBody),
    const SizedBox(height: 16),
    CapsLabel(l.childAprPickLabel),
    const SizedBox(height: 8),
    for (final parent in vm.parents) ...[
      _ParentOption(
        parent: parent,
        selected: parent.selectionId == vm.selectedId,
        onTap: vm.anyBusy ? null : () => vm.select(parent.selectionId),
      ),
      const SizedBox(height: 8),
    ],
  ];

  List<Widget> _codeStep(ChildApprovalViewModel vm, AppLocalizations l, String name) {
    final p = context.palette;
    return [
      ContactSheetTitle(l.childAprCodeTitle),
      const SizedBox(height: 10),
      ContactSheetNote(vm.codeChannel == 'eposta' ? l.childAprCodeBodyEmail(name) : l.childAprCodeBodySms(name)),
      const SizedBox(height: 14),
      AppTextField(
        label: l.childAprCodeLabel,
        controller: _code,
        enabled: !vm.anyBusy,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
        letterSpacing: 6,
        textInputAction: TextInputAction.done,
        errorText: _codeErrorText(vm, l),
        onChanged: (_) => vm.codeChanged(),
        onSubmitted: (_) => _submitCode(),
      ),
      if (vm.note == ChildApprovalNote.codeResent) ...[
        const SizedBox(height: 8),
        Semantics(
          liveRegion: true,
          child: Text(l.childAprCodeResent, style: AppTypography.body(13, weight: FontWeight.w800, color: p.successText)),
        ),
      ],
      const SizedBox(height: 12),
      ContactSheetNote(l.childAprAlsoFromAccount(name), size: 13),
    ];
  }

  List<Widget> _waiting(ChildApprovalViewModel vm, AppLocalizations l, String name) => [
    ContactSheetTitle(l.childAprWaitTitle),
    const SizedBox(height: 10),
    ContactSheetNote(l.childAprWaitBody(name)),
    const SizedBox(height: 8),
    ContactSheetNote(l.childAprValidity, size: 13),
    if (vm.note case final note? when note != ChildApprovalNote.codeResent) ...[
      const SizedBox(height: 12),
      Semantics(
        liveRegion: true,
        child: Text(
          note == ChildApprovalNote.noCode ? l.childAprNoCode : l.childAprStillPending,
          style: AppTypography.body(13, weight: FontWeight.w800, color: context.palette.accentText, height: 1.4),
        ),
      ),
    ],
  ];

  List<Widget> _actions(ChildApprovalViewModel vm, AppLocalizations l) => switch (vm.step) {
    ChildApprovalStep.pick => [
      AppButton(label: l.childAprRequestAction, busy: vm.busy, onPressed: vm.selectedId == null ? null : vm.requestApproval),
      const SizedBox(height: 8),
      AppButton(
        label: l.commonCancel,
        variant: AppButtonVariant.outlineLine,
        size: AppButtonSize.medium,
        onPressed: vm.busy ? null : () => Navigator.of(context).pop(),
      ),
    ],
    ChildApprovalStep.code => [
      AppButton(label: l.childAprCodeConfirm, busy: vm.busy, onPressed: vm.anyBusy ? null : _submitCode),
      const SizedBox(height: 4),
      ContactResendButton(secondsLeft: vm.resendIn, enabled: !vm.anyBusy, onPressed: vm.resend),
      _SecondaryRow(vm: vm),
    ],
    ChildApprovalStep.waiting => [
      AppButton.outline(label: l.childAprRefreshStatus, busy: vm.checking, onPressed: vm.anyBusy ? null : vm.checkStatus),
      if (vm.codeChannel != null) ...[
        const SizedBox(height: 4),
        AppButton.text(label: l.childAprEnterCodeAction, onPressed: vm.anyBusy ? null : vm.enterCode),
      ],
      const SizedBox(height: 4),
      AppButton.text(label: l.childAprCancelRequest, busy: vm.cancelling, onPressed: vm.anyBusy ? null : vm.cancel),
    ],
  };

  String? _codeErrorText(ChildApprovalViewModel vm, AppLocalizations l) {
    if (vm.codeMissing) return l.childAprCodeRequired;
    final e = vm.codeError;
    if (e == null) return null;
    return switch (e.code) {
      ChildApprovalCodes.codeInvalid => switch (e.extras[ChildApprovalCodes.remainingTriesExtra]) {
        final num n => '${l.childAprCodeInvalid} ${l.contactChgRemainingTries(n.toInt())}',
        _ => l.childAprCodeInvalid,
      },
      ChildApprovalCodes.codeExpired => l.childAprCodeExpired,
      ChildApprovalCodes.triesExhausted => l.childAprTriesExhausted,
      _ => l.childAprCodeRequired,
    };
  }
}

/// Kod adımının ikincil eylemleri: durumu sor (veli hesabından onaylamış olabilir) ve isteği iptal et.
class _SecondaryRow extends StatelessWidget {
  const _SecondaryRow({required this.vm});

  final ChildApprovalViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Row(
      children: [
        Expanded(
          child: AppButton.text(label: l.childAprRefreshStatus, busy: vm.checking, onPressed: vm.anyBusy ? null : vm.checkStatus),
        ),
        Expanded(
          child: AppButton.text(label: l.childAprCancelRequest, busy: vm.cancelling, onPressed: vm.anyBusy ? null : vm.cancel),
        ),
      ],
    );
  }
}

/// Bağlı veli seçeneği: maskeli ad + kodun gideceği yer. Tek seçim (ekran okuyucuya grup içinde seçili/değil).
class _ParentOption extends StatelessWidget {
  const _ParentOption({required this.parent, required this.selected, required this.onTap});

  final ChildApprovalParent parent;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    // Site ile aynı: SMS → telefonun son iki hanesi, e-posta → velinin adresi, kanal yok → yalnız hesabından.
    final sub = switch (parent) {
      ChildApprovalParent(codeChannel: 'sms', phoneEnding: final last?) => l.childAprPhoneEnding(last),
      ChildApprovalParent(codeChannel: 'eposta') => l.childAprCodeByEmail,
      _ => l.childAprAccountOnly,
    };
    final radius = BorderRadius.circular(AppRadii.lg);
    final tap = onTap;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      child: Material(
        color: selected ? p.tealS : p.sf2,
        borderRadius: radius,
        child: InkWell(
          onTap: tap == null
              ? null
              : () {
                  Haptics.selection();
                  tap();
                },
          borderRadius: radius,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: selected ? p.teal : p.line, width: 2),
            ),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? p.teal : null,
                      border: Border.all(color: selected ? p.teal : p.borderStrong, width: 2),
                    ),
                    alignment: Alignment.center,
                    child: selected ? AppIcon(AppIcons.check, size: 13, color: p.sf, strokeWidth: 3.2) : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: TitleSubtitle(title: parent.maskedName ?? l.childAprUnnamedParent, subtitle: sub)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
