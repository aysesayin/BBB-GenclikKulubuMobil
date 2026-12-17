import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/di/locator.dart';
import '../../../core/router/routes.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/interests_repository.dart';
import '../../../l10n/l10n.dart';
import '../../onboarding/view_model/permissions_view_model.dart';
import '../../onboarding/widgets/nav_x.dart';
import '../biometric_authenticator.dart';
import '../view_model/login_view_model.dart';
import '../widgets/bursa_hesap_panel.dart';

/// Canlı API'de kayıt ekranı: TC/OTP/MERNİS adımları yok; Bursa Hesabı'nda üye olunur.
class LiveRegisterView extends StatelessWidget {
  const LiveRegisterView({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => LoginViewModel(
      sl<AuthRepository>(),
      sl<SessionController>(),
      sl<BiometricAuthenticator>(),
      interests: sl<InterestsRepository>(),
    ),
    child: Builder(
      builder: (context) {
        final p = context.palette;
        final l = context.l10n;
        return Scaffold(
          backgroundColor: p.bg,
          appBar: AppBar(
            backgroundColor: p.bg,
            leading: AppIconButton(icon: AppIcons.back, semanticLabel: l.commonBack, onPressed: () => context.popOr(Routes.welcome)),
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              // Tasarımdaki gibi: ilk girişte konum izni kartı (Keşfet'te en yakın tesis ve mesafe için), sonra "İlk
              // günün" listesi (tutarlar ve tikler canlı BU'AN görevlerinden; bkz. LiveFirstDay).
              // AppBar'da başlık yok: sayfanın adı panelin "Bursa Hesabı ile üye ol" başlığı (WCAG 2.4.2, 1.3.1).
              child: BursaHesapPanel(
                register: true,
                namesRoute: true,
                // Davet bağlantısıyla doğrudan buraya gelen ilgi alanı seçmemiştir: hesapta da yoksa önce onlar.
                onSuccess: () => context.go(
                  context.read<LoginViewModel>().withInterests(
                    PermissionsViewModel.routeAfterSignIn(shown: sl<SessionController>().permissionsShown, next: Routes.firstDay),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
