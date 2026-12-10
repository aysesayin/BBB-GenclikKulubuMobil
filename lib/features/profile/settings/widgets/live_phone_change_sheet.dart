import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/repositories/contact_change_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../hesap_reconnect.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/live_contact_flow.dart';
import '../view_model/live_phone_change_view_model.dart';
import 'contact_change_texts.dart';
import 'live_contact_parts.dart';

/// Canlı telefon değişimi sheet'i (tasarımdaki iletişim sheet'inin dili). true → telefon değişti.
Future<bool> showLivePhoneChangeSheet(BuildContext context) async {
  final result = await AppSheet.show<bool>(
    context,
    builder: (_) => ChangeNotifierProvider(
      create: (_) => LivePhoneChangeViewModel(sl<ContactChangeRepository>(), reconnect: reconnectBursaHesap),
      child: const _PhoneBody(),
    ),
  );
  return result ?? false;
}

class _PhoneBody extends StatefulWidget {
  const _PhoneBody();

  @override
  State<_PhoneBody> createState() => _PhoneBodyState();
}

class _PhoneBodyState extends State<_PhoneBody> {
  final _phone = TextEditingController();
  final _oldCode = TextEditingController();
  final _newCode = TextEditingController();
  final _totp = TextEditingController();

  @override
  void dispose() {
    for (final c in [_phone, _oldCode, _newCode, _totp]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _complete(LivePhoneChangeViewModel vm) async {
    final ok = await vm.complete(oldCode: _oldCode.text, newCode: _newCode.text, totp: _totp.text);
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _resend(LivePhoneChangeViewModel vm) async {
    final l = context.l10n;
    if (await vm.resend() && mounted) showProfileSnack(context, l.profileOtpResent);
  }

  Widget _codeField(LivePhoneChangeViewModel vm, String label, TextEditingController c, ContactField f, {bool last = false}) =>
      AppTextField(
        label: label,
        controller: c,
        keyboardType: TextInputType.number,
        autofillHints: const [AutofillHints.oneTimeCode],
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
        letterSpacing: 6,
        textInputAction: last ? TextInputAction.done : TextInputAction.next,
        errorText: contactFieldError(context.l10n, vm, f),
        onSubmitted: last ? (_) => _complete(vm) : null,
      );

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<LivePhoneChangeViewModel>();
    final l = context.l10n;
    if (vm.block case final block?) {
      return ContactBlockBody(
        block: block,
        busy: vm.busy,
        onReconnect: vm.reconnect,
        error: contactGeneralError(l, vm),
      );
    }
    final codes = vm.step == PhoneChangeStep.codes;
    final start = vm.start;
    final general = contactGeneralError(l, vm);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ContactSheetTitle(l.contactChgPhoneTitle),
        const SizedBox(height: 10),
        if (!codes) ...[
          ContactSheetNote(l.contactChgPhoneIntro),
          const SizedBox(height: 12),
          AppTextField(
            label: l.profileContactNewPhone,
            controller: _phone,
            hint: l.profilePhoneHint,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(11)],
            textInputAction: TextInputAction.done,
            errorText: contactFieldError(l, vm, ContactField.phone),
            onSubmitted: (_) => vm.sendCode(_phone.text),
          ),
        ] else ...[
          ContactSheetNote(l.contactChgPhoneCodesIntro(start?.oldMasked ?? '', start?.newMasked ?? '')),
          const SizedBox(height: 12),
          _codeField(vm, l.contactChgOldCode, _oldCode, ContactField.oldCode),
          const SizedBox(height: 12),
          _codeField(vm, l.contactChgNewCode, _newCode, ContactField.newCode, last: !vm.totpRequired),
          if (vm.totpRequired) ...[
            const SizedBox(height: 12),
            ContactSheetNote(l.contactChgTotpHint, size: 13),
            const SizedBox(height: 8),
            _codeField(vm, l.contactChgTotp, _totp, ContactField.totp, last: true),
          ],
        ],
        if (general != null) ...[const SizedBox(height: 12), InlineAlert(general)],
        const SizedBox(height: 18),
        AppButton(
          label: codes ? l.contactChgPhoneConfirm : l.profileContactSendCode,
          busy: vm.busy,
          onPressed: () => codes ? _complete(vm) : vm.sendCode(_phone.text),
        ),
        if (codes) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: ContactResendButton(secondsLeft: vm.resendIn, enabled: !vm.busy, onPressed: () => _resend(vm)),
              ),
              Expanded(
                child: AppButton.text(label: l.contactChgEditNumber, onPressed: vm.busy ? null : vm.editNumber),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
