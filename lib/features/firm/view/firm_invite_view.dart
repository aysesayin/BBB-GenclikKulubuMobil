import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/di/locator.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/firm_repository.dart';
import '../../../l10n/l10n.dart';
import '../view_model/firm_invite_view_model.dart';

/// Firma yetkiliği daveti (`/firma/davet`, sitedeki `#k=` bağlantısıyla aynı yol): bağlantı açılınca davet bilgisi,
/// kabul edilince firma paneli. Bağlantı yoksa kişi aldığı bağlantıyı ya da kodu yapıştırır.
class FirmInviteView extends StatelessWidget {
  const FirmInviteView({super.key, this.code});

  /// Bağlantıdaki kod (`k`); yoksa elle girilir.
  final String? code;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => FirmInviteViewModel(sl<FirmRepository>(), code: code)..start(),
    child: const _Body(),
  );
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  ({String title, String message}) _failure(AppLocalizations l, AppException? e) => switch (e?.code) {
    FirmInviteViewModel.invalidCode => (title: l.frmInviteInvalidTitle, message: l.frmInviteInvalidMessage),
    FirmInviteViewModel.expired => (title: l.frmInviteExpiredTitle, message: l.frmInviteExpiredMessage),
    _ when e is NotFoundException => (title: l.frmInviteInvalidTitle, message: l.frmInviteInvalidMessage),
    _ => (title: l.frmInviteFailedTitle, message: l.frmInviteFailedMessage),
  };

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<FirmInviteViewModel>();
    final l = context.l10n;
    final p = context.palette;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final Widget body = switch (vm.step) {
      FirmInviteStep.loading => const Center(child: CircularProgressIndicator()),
      FirmInviteStep.enterCode => _codeForm(vm, l),
      FirmInviteStep.ready || FirmInviteStep.accepting => _inviteCard(vm, l, p),
      FirmInviteStep.done => EmptyState(
        title: vm.alreadyMemberResult ? l.frmInviteAlreadyTitle : l.frmInviteAccepted(vm.firm?.name ?? vm.invite?.firmName ?? ''),
        message: vm.alreadyMemberResult ? l.frmInviteAlreadyMessage : l.frmPanelSummary,
        mood: MascotMood.celebrate,
        ctaLabel: l.frmInviteGoPanel,
        onCta: () => context.pushReplacement(vm.firm == null ? Routes.firmPanel : Routes.firmPanelOf(vm.firm!.id)),
      ),
      FirmInviteStep.failed => () {
        final f = _failure(l, vm.error);
        return EmptyState(title: f.title, message: f.message, ctaLabel: l.frmInviteRetry, onCta: vm.reset);
      }(),
    };
    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        children: [
          AppBackHeader(title: l.frmInviteTitle),
          Expanded(
            child: Padding(padding: EdgeInsets.only(bottom: bottom), child: body),
          ),
        ],
      ),
    );
  }

  Widget _codeForm(FirmInviteViewModel vm, AppLocalizations l) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Text(l.frmInviteEnterIntro, style: AppTypography.body(14, weight: FontWeight.w600, color: context.palette.mut)),
      const SizedBox(height: 14),
      AppTextField(
        label: l.frmInviteCodeLabel,
        controller: _input,
        hint: l.frmInviteCodeHint,
        textInputAction: TextInputAction.done,
        onSubmitted: vm.submit,
      ),
      const SizedBox(height: 16),
      AppButton(label: l.frmInviteContinue, onPressed: () => vm.submit(_input.text)),
    ],
  );

  Widget _inviteCard(FirmInviteViewModel vm, AppLocalizations l, AppPalette p) {
    final invite = vm.invite;
    final until = invite?.expiresAt;
    final locale = Localizations.localeOf(context).languageCode;
    final accepting = vm.step == FirmInviteStep.accepting;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(header: true, child: Text(invite?.firmName ?? '', style: AppTypography.display(24, color: p.ink))),
              const SizedBox(height: 8),
              Text(
                l.frmInviteMessage(invite?.personName ?? '', invite?.firmName ?? ''),
                style: AppTypography.body(15, weight: FontWeight.w600, color: p.ink),
              ),
              if (until != null) ...[
                const SizedBox(height: 8),
                Text(
                  l.frmInviteValidUntil('${Fmt.fullDate(until, locale)} ${Fmt.time(until, locale)}'),
                  style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut),
                ),
              ],
              const SizedBox(height: 16),
              AppButton(label: l.frmInviteAccept, busy: accepting, onPressed: accepting ? null : vm.accept),
            ],
          ),
        ),
      ],
    );
  }
}
