import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/services/oidc_browser_flow.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../view_model/login_view_model.dart';

/// Canlı mod giriş sayfası: TC/parola yerine tek yol — Bursa Hesabı (hesap.bursa.bel.tr).
/// Giriş ve üye olma aynı OIDC turudur (`kayit` bayrağı merkezde kayıt sekmesini açar).
class BursaHesapPanel extends StatelessWidget {
  const BursaHesapPanel({super.key, required this.onSuccess, this.register = false, this.namesRoute = false});

  final VoidCallback onSuccess;

  /// true → merkezde "Üye ol" ile başlar.
  final bool register;

  /// true → başlık sayfanın adıdır (ekran okuyucu sayfa açılınca okur); panel sayfanın tek başlığıyken verin.
  final bool namesRoute;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<LoginViewModel>();

    Future<void> go({required bool register}) async {
      final ok = await vm.bursaHesapLogin(register: register);
      if (ok && context.mounted) onSuccess();
    }

    final failure = vm.failure;
    final error = switch (failure) {
      null => null,
      CancelledException() => l.authBursaHesapCancelled,
      _ when failure.code == oidcUnsafeRedirectCode => l.authBursaHesapUnsafeAddress,
      NetworkException() => l.offlineTitle,
      _ => failure.serverMessage ?? l.errorMessage,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 20),
        Semantics(
          header: true,
          namesRoute: namesRoute ? true : null,
          child: Text(register ? l.authBursaHesapRegisterTitle : l.authBursaHesapTitle, style: AppTypography.display(24, color: p.ink)),
        ),
        const SizedBox(height: 8),
        Text(l.authBursaHesapHint, style: AppTypography.body(15, color: p.mut)),
        const SizedBox(height: 20),
        AppButton(
          label: vm.busy ? l.authBursaHesapRedirecting : (register ? l.authBursaHesapRegister : l.authBursaHesapLogin),
          busy: vm.busy,
          onPressed: vm.busy ? null : () => go(register: register),
        ),
        if (error != null) ...[
          const SizedBox(height: 10),
          // Giriş hatası odak almadan belirir: ekran okuyucu kendiliğinden okur (WCAG 4.1.3).
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: AppTypography.body(13, weight: FontWeight.w800, color: p.errorText),
              textAlign: TextAlign.center,
            ),
          ),
        ],
        const SizedBox(height: 12),
        TextButton(
          onPressed: vm.busy ? null : () => go(register: !register),
          child: Text(
            register ? l.authBursaHesapHaveAccount : l.authBursaHesapNoAccount,
            style: AppTypography.body(14, weight: FontWeight.w900, color: p.teal),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          l.authBursaHesapPrivacy,
          style: AppTypography.body(12, color: p.mut),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
