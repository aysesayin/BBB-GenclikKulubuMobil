import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/session/child_access_controller.dart';
import '../../../../core/session/session_controller.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/repositories/child_link_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../onboarding/view_model/permissions_view_model.dart';
import '../../../profile/widgets/profile_ui.dart' show InlineAlert;
import '../../child_sign_out_flow.dart';
import '../view_model/child_setup_view_model.dart';
import '../widgets/child_device_list.dart';
import 'child_qr_scan_view.dart';

/// B3 · "Çocuk profili kur" (çocuğun cihazı; giriş ekranından): "QR okut" ya da 6 haneli kod (bkz.
/// [ChildSetupViewModel]). Oturum açıksa önce "Çıkış yap" gösterilir. Bağlanınca Keşfet (canlıda girişteki gibi önce
/// izin kartları). [repository], [session] ve [onLinked] yalnız testte verilir.
class ChildSetupView extends StatelessWidget {
  const ChildSetupView({super.key, this.repository, this.session, this.onLinked});

  final ChildLinkRepository? repository;
  final SessionController? session;
  final void Function(BuildContext context)? onLinked;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => ChildSetupViewModel(repository ?? sl<ChildLinkRepository>(), session: session ?? sl<SessionController>()),
    child: _Body(onLinked: onLinked),
  );
}

class _Body extends StatefulWidget {
  const _Body({this.onLinked});

  final void Function(BuildContext context)? onLinked;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  final _code = TextEditingController();
  late final ChildSetupViewModel _vm;
  bool _left = false;

  @override
  void initState() {
    super.initState();
    _vm = context.read<ChildSetupViewModel>()..addListener(_onChange);
  }

  @override
  void dispose() {
    _vm.removeListener(_onChange);
    _code.dispose();
    super.dispose();
  }

  void _onChange() {
    if (!_vm.done || _left || !mounted) return;
    _left = true;
    if (widget.onLinked case final done?) return done(context);
    final session = sl<SessionController>();
    context.go(
      ApiConfig.isLive ? PermissionsViewModel.routeAfterSignIn(shown: session.permissionsShown, next: Routes.home) : Routes.home,
    );
  }

  Future<void> _scan() async {
    FocusScope.of(context).unfocus();
    _vm.scannerOpened();
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        builder: (_) => ChildQrScanView(onScanned: _vm.onScanned, ignored: () => _vm.scanIgnored, changes: _vm),
      ),
    );
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    await _vm.submitCode(_code.text);
  }

  Future<void> _signOut() => ChildSignOutFlow.signOut(context, afterSignOut: null);

  /// Bu cihazda zaten çocuk oturumu açık: kurulacak bir şey yok, Keşfet (site `/cocuk-girisi` → `/hesabim`).
  void _leaveIfChild(ChildSetupViewModel vm) {
    if (_left || !vm.needsSignOut || !ChildAccessScope.of(context).isChild) return;
    _left = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.go(Routes.home);
    });
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ChildSetupViewModel>();
    _leaveIfChild(vm);
    final l = context.l10n;
    final p = context.palette;
    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.childSetupTitle, onBack: vm.busy ? () {} : () => context.canPop() ? context.pop() : context.go(Routes.login)),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + MediaQuery.paddingOf(context).bottom),
              children: vm.needsSignOut ? _signedIn(vm, l, p) : _entry(vm, l, p),
            ),
          ),
        ],
      ),
    );
  }

  /// Açık oturum (sözleşme §3.2: önce çıkış). Yetişkine "Bu cihazı çocuğa ata" yolu da anlatılır (site
  /// `cocuk-girisi.vue` yetişkin kartı).
  List<Widget> _signedIn(ChildSetupViewModel vm, AppLocalizations l, AppPalette p) {
    final name = vm.signedInName;
    final adult = vm.needsSignOut && !ChildAccessScope.of(context).isChild && name.isNotEmpty;
    return [
      Semantics(
        header: true,
        child: Text(adult ? l.childSetupAdultTitle(name) : l.childSetupSignedInTitle, style: AppTypography.display(22, color: p.ink)),
      ),
      const SizedBox(height: 8),
      Text(adult ? l.childSetupAdultBody : l.childSetupSignedInBody, style: AppTypography.body(15, color: p.ink, height: 1.4)),
      const SizedBox(height: 18),
      AppButton(key: const Key('childSetupSignOut'), label: l.childSetupSignOut, onPressed: () => unawaited(_signOut())),
      if (adult) ...[
        const SizedBox(height: 8),
        AppButton(
          key: const Key('childSetupOpenChildren'),
          label: l.profileMenuChildren,
          variant: AppButtonVariant.outlineInk,
          size: AppButtonSize.medium,
          onPressed: () => context.go(Routes.children),
        ),
      ],
    ];
  }

  List<Widget> _entry(ChildSetupViewModel vm, AppLocalizations l, AppPalette p) {
    final fieldError = switch (vm.issue) {
      ChildSetupIssue.codeFormat => l.childSetupCodeFormat,
      ChildSetupIssue.codeInvalid => l.childSetupCodeInvalid,
      _ => null,
    };
    final limit = vm.deviceLimit;
    final alert = switch (vm.issue) {
      ChildSetupIssue.attemptsExceeded => l.childSetupAttempts,
      ChildSetupIssue.deviceLimit => limit?.limit == null ? l.childSetupDeviceLimitNoCount : l.childSetupDeviceLimit(limit!.limit!),
      ChildSetupIssue.banned => l.childSetupBanned,
      ChildSetupIssue.adult => l.childSetupAdult,
      ChildSetupIssue.rateLimited => l.childSetupRateLimited,
      ChildSetupIssue.outdatedQr => l.childSetupOutdated,
      ChildSetupIssue.other => vm.failure == null ? l.errorMessage : errorMessageOf(context, vm.failure!),
      _ => null,
    };
    final steps = [l.childSetupStep1, l.childSetupStep2];
    return [
      Text(l.childSetupIntro, style: AppTypography.body(15, color: p.ink, height: 1.4)),
      const SizedBox(height: 12),
      // Adımlar (site `cocuk.giris.adim1/2`).
      for (final (i, step) in steps.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 22, child: Text('${i + 1}.', style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink))),
              Expanded(child: Text(step, style: AppTypography.body(15, color: p.ink, height: 1.4))),
            ],
          ),
        ),
      const SizedBox(height: 12),
      AppButton(
        key: const Key('childSetupScan'),
        label: l.childSetupScan,
        icon: AppIcons.qr,
        onPressed: vm.busy ? null : () => unawaited(_scan()),
      ),
      const SizedBox(height: 14),
      Text(l.childSetupOr, textAlign: TextAlign.center, style: AppTypography.body(13, weight: FontWeight.w700, color: p.mut)),
      const SizedBox(height: 10),
      AppTextField(
        key: const Key('childSetupCode'),
        label: l.childSetupCodeLabel,
        helper: l.childSetupCodeHint,
        controller: _code,
        enabled: !vm.busy,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
        autofillHints: const [AutofillHints.oneTimeCode],
        letterSpacing: 6,
        textInputAction: TextInputAction.done,
        errorText: fieldError,
        onChanged: (_) => vm.codeChanged(),
        onSubmitted: (_) => unawaited(_submit()),
      ),
      const SizedBox(height: 14),
      AppButton(
        key: const Key('childSetupSubmit'),
        label: l.childSetupSubmit,
        busy: vm.busy,
        onPressed: vm.busy ? null : () => unawaited(_submit()),
      ),
      if (alert != null) ...[const SizedBox(height: 14), InlineAlert(alert)],
      if (limit != null && limit.devices.isNotEmpty) ...[const SizedBox(height: 12), ChildDeviceList(devices: limit.devices)],
      if (vm.canRetry) ...[
        const SizedBox(height: 12),
        AppButton(
          key: const Key('childSetupRetry'),
          label: l.childSetupRetry,
          variant: AppButtonVariant.outlineInk,
          size: AppButtonSize.medium,
          onPressed: () => unawaited(vm.retry()),
        ),
      ],
    ];
  }
}
