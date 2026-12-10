import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/contact_change.dart';
import '../../../../data/repositories/contact_change_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../hesap_reconnect.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/live_contact_flow.dart';
import '../view_model/live_email_change_view_model.dart';
import 'contact_change_texts.dart';
import 'live_contact_parts.dart';

/// Canlı e-posta değişimi sheet'i (site ile aynı üç adım). true → adres değişti.
Future<bool> showLiveEmailChangeSheet(BuildContext context) async {
  final result = await AppSheet.show<bool>(
    context,
    builder: (_) => ChangeNotifierProvider(
      create: (_) => LiveEmailChangeViewModel(sl<ContactChangeRepository>(), reconnect: reconnectBursaHesap),
      child: const _EmailBody(),
    ),
  );
  return result ?? false;
}

class _EmailBody extends StatefulWidget {
  const _EmailBody();

  @override
  State<_EmailBody> createState() => _EmailBodyState();
}

class _EmailBodyState extends State<_EmailBody> {
  final _code = TextEditingController();
  final _email = TextEditingController();
  final _totp = TextEditingController();
  final _addressCode = TextEditingController();

  @override
  void dispose() {
    for (final c in [_code, _email, _totp, _addressCode]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send(LiveEmailChangeViewModel vm, {bool resend = false}) async {
    final l = context.l10n;
    _code.clear();
    if (await vm.sendCode() && resend && mounted) showProfileSnack(context, l.profileOtpResent);
  }

  Future<void> _submit(LiveEmailChangeViewModel vm) async {
    if (await vm.submit(code: _code.text, email: _email.text, totp: _totp.text)) {
      _code.clear();
      _totp.clear();
    }
  }

  Future<void> _verify(LiveEmailChangeViewModel vm) async {
    final ok = await vm.verify(_addressCode.text);
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _cancel(LiveEmailChangeViewModel vm) async {
    final l = context.l10n;
    if (await vm.cancel() && mounted) {
      _addressCode.clear();
      showProfileSnack(context, l.contactChgCancelled);
    }
  }

  Widget _codeField(LiveEmailChangeViewModel vm, String label, TextEditingController c, ContactField f, VoidCallback? submit) =>
      AppTextField(
        label: label,
        controller: c,
        keyboardType: TextInputType.number,
        autofillHints: const [AutofillHints.oneTimeCode],
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
        letterSpacing: 6,
        textInputAction: submit == null ? TextInputAction.next : TextInputAction.done,
        errorText: contactFieldError(context.l10n, vm, f),
        onSubmitted: submit == null ? null : (_) => submit(),
      );

  List<Widget> _codeStep(LiveEmailChangeViewModel vm, AppLocalizations l) {
    final start = vm.start!;
    return [
      ContactSheetNote(
        start.channel == EmailCodeChannel.email ? l.contactChgEmailCodeEmail(start.target) : l.contactChgEmailCodeSms(start.target),
      ),
      const SizedBox(height: 12),
      _codeField(vm, l.contactChgCode, _code, ContactField.code, null),
      const SizedBox(height: 12),
      AppTextField(
        label: l.profileContactNewEmail,
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
        textInputAction: vm.totpRequired ? TextInputAction.next : TextInputAction.done,
        errorText: contactFieldError(l, vm, ContactField.email),
        onSubmitted: vm.totpRequired ? null : (_) => _submit(vm),
      ),
      if (vm.totpRequired) ...[
        const SizedBox(height: 12),
        ContactSheetNote(l.contactChgTotpHint, size: 13),
        const SizedBox(height: 8),
        _codeField(vm, l.contactChgTotp, _totp, ContactField.totp, () => _submit(vm)),
      ],
    ];
  }

  List<Widget> _addressStep(LiveEmailChangeViewModel vm, AppLocalizations l) {
    final pending = vm.pending!;
    final until = pending.expiresAt?.toLocal();
    // Hata kendi `kalanDeneme`'sini taşıyorsa metninde yazar; yoksa başarı yanıtındaki değer gösterilir.
    final error = vm.error;
    final tries = error != null && ContactChangeCodes.remainingTries(error) != null ? null : pending.remainingTries;
    final locale = Localizations.localeOf(context).languageCode;
    return [
      ContactSheetNote(l.contactChgAddressSent(pending.masked)),
      if (until != null) ContactSheetNote(l.contactChgAddressValidUntil(Fmt.fullDate(until, locale), Fmt.time(until, locale))),
      if (tries != null) ContactSheetNote(l.contactChgRemainingTries(tries)),
      const SizedBox(height: 12),
      _codeField(vm, l.contactChgAddressCode, _addressCode, ContactField.code, () => _verify(vm)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<LiveEmailChangeViewModel>();
    final l = context.l10n;
    final general = contactGeneralError(l, vm);
    if (vm.block case final block?) {
      return ContactBlockBody(block: block, busy: vm.busy, onReconnect: vm.reconnect, error: general);
    }
    final step = vm.step;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ContactSheetTitle(l.contactChgEmailTitle),
        const SizedBox(height: 10),
        ...switch (step) {
          EmailChangeStep.start => [ContactSheetNote(l.contactChgEmailIntro)],
          EmailChangeStep.code => _codeStep(vm, l),
          EmailChangeStep.address => _addressStep(vm, l),
        },
        if (general != null) ...[const SizedBox(height: 12), InlineAlert(general)],
        const SizedBox(height: 18),
        AppButton(
          label: switch (step) {
            EmailChangeStep.start => l.profileContactSendCode,
            EmailChangeStep.code => l.contactChgContinue,
            EmailChangeStep.address => l.contactChgEmailConfirm,
          },
          busy: vm.busy,
          onPressed: () => switch (step) {
            EmailChangeStep.start => _send(vm),
            EmailChangeStep.code => _submit(vm),
            EmailChangeStep.address => _verify(vm),
          },
        ),
        if (step == EmailChangeStep.code) ...[
          const SizedBox(height: 4),
          ContactResendButton(secondsLeft: vm.resendIn, enabled: !vm.busy, onPressed: () => _send(vm, resend: true)),
        ],
        if (step == EmailChangeStep.address) ...[
          const SizedBox(height: 4),
          AppButton.text(label: l.contactChgCancelPending, onPressed: vm.busy ? null : () => _cancel(vm)),
        ],
      ],
    );
  }
}
