import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/di/locator.dart';
import '../../../core/network/child_profile_codes.dart';
import '../../../core/router/routes.dart';
import '../../../core/session/child_access_controller.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/child_profile_repository.dart';
import '../../../l10n/l10n.dart';
import '../../profile/widgets/profile_ui.dart' show InlineAlert;
import '../view_model/child_sign_out_view_model.dart';

/// Çocuğun çıkışı (veli bağlamış oturum, `cikisOnayiGerekli`): velinin PIN'i ya da "Velimden iste" (bkz.
/// [ChildSignOutViewModel]). Sunucu onaylayınca yerel oturum silinir ve giriş ekranı açılır. [repository], [session]
/// ve [pinSet] yalnız testte verilir; yoksa DI ve erişim kapsamı (`ChildAccessScope`).
class ChildSignOutView extends StatelessWidget {
  const ChildSignOutView({super.key, this.repository, this.session, this.pinSet, this.now, this.afterSignOut = Routes.login});

  final ChildProfileRepository? repository;
  final SessionController? session;
  final bool? pinSet;
  final DateTime Function()? now;
  final String afterSignOut;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (ctx) {
      final router = GoRouter.maybeOf(ctx);
      final s = session ?? sl<SessionController>();
      return ChildSignOutViewModel(
        repository ?? sl<ChildProfileRepository>(),
        // create dinleyemez (Provider debug assert): erişim bir kez okunur.
        pinSet: pinSet ?? ChildAccessScope.read(ctx).pinSet,
        now: now,
        onSignedOut: () async {
          // Giriş ekranı "Profilden çıkıldı." der (site `/cocuk-girisi?neden=cikis`).
          await s.signOutConfirmed(reason: ChildProfileCodes.leftProfile);
          router?.go(afterSignOut);
        },
      );
    },
    child: const _Body(),
  );
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  final _pin = TextEditingController();
  final _code = TextEditingController();

  /// Geri sayımlar (kilit, isteğin geçerliliği) için saniyede bir yeniden çizim; yalnız sayaç gerekirken.
  Timer? _tick;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Üstüne başka (opak) sayfa açılınca TickerMode kapanır: yoklama durur, dönünce hemen bir kez sorulur.
    context.read<ChildSignOutViewModel>().setVisible(TickerMode.of(context));
  }

  @override
  void dispose() {
    _tick?.cancel();
    _pin.dispose();
    _code.dispose();
    super.dispose();
  }

  void _syncTick(ChildSignOutViewModel vm) {
    final needed = vm.locked || vm.waiting;
    if (needed && _tick == null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!needed) {
      _tick?.cancel();
      _tick = null;
    }
  }

  static String _mmss(Duration d) {
    final s = d.inSeconds;
    return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  }

  Future<void> _submitPin(ChildSignOutViewModel vm) async {
    await vm.submitPin(_pin.text);
    if (mounted && !vm.done) _pin.clear();
  }

  Future<void> _submitCode(ChildSignOutViewModel vm) async {
    await vm.submitCode(_code.text);
    if (mounted && vm.codeWrong) _code.clear();
  }

  Future<void> _askParent(ChildSignOutViewModel vm) async {
    _code.clear();
    await vm.askParent();
  }

  void _leave() => context.canPop() ? context.pop() : context.go(Routes.home);

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ChildSignOutViewModel>();
    _syncTick(vm);
    final p = context.palette;
    final l = context.l10n;
    final general = vm.error == null ? null : errorMessageOf(context, vm.error!);
    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.childSignOutTitle, onBack: vm.busy || vm.done ? () {} : _leave),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + MediaQuery.paddingOf(context).bottom),
              children: [
                Text(
                  vm.pinAvailable ? l.childSignOutIntro : l.childSignOutIntroNoPin,
                  style: AppTypography.body(15, color: p.ink, height: 1.4),
                ),
                if (vm.pinNotSet) ...[const SizedBox(height: 12), InlineAlert(l.childSignOutPinNotSet)],
                const SizedBox(height: 18),
                ...switch (vm.mode) {
                  ChildSignOutMode.pin => _pinSection(vm, l),
                  ChildSignOutMode.parent => _parentSection(vm, l),
                },
                if (general != null) ...[const SizedBox(height: 12), InlineAlert(general)],
                const SizedBox(height: 12),
                AppButton.text(label: l.childSignOutStay, onPressed: vm.busy || vm.done ? null : _leave),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _pinSection(ChildSignOutViewModel vm, AppLocalizations l) {
    final locked = vm.locked;
    final pinError = switch (vm) {
      _ when locked => l.childSignOutPinLocked(_mmss(vm.lockLeft())),
      ChildSignOutViewModel(pinMissing: true) => l.childSignOutPinFormat,
      // Kalan deneme bilinmiyorsa yalnız "PIN yanlış." (0 "Deneme hakkın kalmadı" demektir).
      ChildSignOutViewModel(pinWrong: true) =>
        vm.remainingAttempts == null ? l.childSignOutPinWrongNoCount : l.childSignOutPinWrong(vm.remainingAttempts!),
      _ => null,
    };
    return [
      AppTextField(
        key: const Key('childSignOutPin'),
        label: l.childSignOutPinLabel,
        helper: l.childSignOutPinHint,
        controller: _pin,
        enabled: !vm.busy && !vm.done && !locked,
        obscure: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
        // Velinin PIN'i parola yöneticisine ya da klavye önerisine girmesin.
        autofillHints: const <String>[],
        letterSpacing: 6,
        textInputAction: TextInputAction.done,
        errorText: pinError,
        onChanged: (_) => vm.pinChanged(),
        onSubmitted: (_) => _submitPin(vm),
      ),
      const SizedBox(height: 14),
      AppButton(
        label: l.childSignOutPinAction,
        busy: vm.busy,
        onPressed: vm.busy || vm.done || locked ? null : () => _submitPin(vm),
      ),
      const SizedBox(height: 8),
      AppButton(
        label: l.childSignOutAskParent,
        variant: AppButtonVariant.outlineInk,
        size: AppButtonSize.medium,
        onPressed: vm.busy || vm.done ? null : () => _askParent(vm),
      ),
    ];
  }

  List<Widget> _parentSection(ChildSignOutViewModel vm, AppLocalizations l) {
    final p = context.palette;
    final request = vm.request;
    final back = vm.pinAvailable
        ? [
            const SizedBox(height: 8),
            AppButton(
              label: l.childSignOutUsePin,
              variant: AppButtonVariant.outlineInk,
              size: AppButtonSize.medium,
              onPressed: vm.busy || vm.done ? null : () => vm.showMode(ChildSignOutMode.pin),
            ),
          ]
        : const <Widget>[];
    if (request == null || vm.requestExpired) {
      return [
        if (vm.requestExpired) ...[InlineAlert(l.childSignOutExpired), const SizedBox(height: 14)],
        AppButton(
          label: vm.requestExpired ? l.childSignOutNewRequest : l.childSignOutAskParent,
          busy: vm.busy,
          onPressed: vm.busy || vm.done ? null : () => _askParent(vm),
        ),
        ...back,
      ];
    }
    final codeError = vm.codeMissing ? l.childSignOutCodeFormat : (vm.codeWrong ? l.childSignOutCodeWrong : null);
    return [
      Text(l.childSignOutWaitTitle, style: AppTypography.display(20, color: p.ink)),
      const SizedBox(height: 8),
      Text(l.childSignOutWaitBody, style: AppTypography.body(14, color: p.ink, height: 1.4)),
      const SizedBox(height: 6),
      Semantics(
        liveRegion: false,
        child: Text(
          l.childSignOutWaitLeft(_mmss(vm.requestLeft())),
          style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut),
        ),
      ),
      const SizedBox(height: 18),
      AppTextField(
        key: const Key('childSignOutCode'),
        label: l.childSignOutCodeLabel,
        helper: l.childSignOutCodeHint,
        controller: _code,
        enabled: !vm.busy && !vm.done,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
        autofillHints: const <String>[],
        letterSpacing: 6,
        textInputAction: TextInputAction.done,
        errorText: codeError,
        onChanged: (_) => vm.codeChanged(),
        onSubmitted: (_) => _submitCode(vm),
      ),
      const SizedBox(height: 14),
      AppButton(label: l.childSignOutCodeAction, busy: vm.busy, onPressed: vm.busy || vm.done ? null : () => _submitCode(vm)),
      ...back,
    ];
  }
}
