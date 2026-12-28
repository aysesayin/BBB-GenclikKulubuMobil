import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/locator.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/app_repository.dart';
import '../../../l10n/l10n.dart';
import '../settings/widgets/appearance_card.dart';
import 'app_info_footer.dart';
import 'legal_links.dart';
import 'profile_header.dart';
import 'profile_icons.dart';
import 'profile_layout.dart';
import 'profile_menu.dart';
import 'profile_ui.dart';
import 'theme_mode_selector.dart';

/// Misafir profili: kayıt / giriş çağrısı + herkese açık öğeler (anketler, yasal metinler, tema).
// TODO(varsayım): Tasarımda misafir profil varyantı yok; AuthGate sheet'inin dili ve renkleriyle kuruldu.
class GuestProfileBody extends StatelessWidget {
  const GuestProfileBody({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final bonus = sl<AppRepository>().current.welcomeBonus;
    return Scaffold(
      body: ProfileBackdrop(
        child: ListView(
          padding: profileTabPadding(context),
          children: [
            const ProfileTopBar(),
            const Center(
              child: ProfileAvatar(initials: '', icon: AppIcons.user),
            ),
            const SizedBox(height: 12),
            Semantics(
              header: true,
              child: UnbrokenText(
                l.profileGuestTitle,
                textAlign: TextAlign.center,
                style: AppTypography.display(28, height: 1.05, color: p.ink),
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                ApiConfig.isLive ? l.profileGuestMessageLive : l.profileGuestMessage,
                textAlign: TextAlign.center,
                style: AppTypography.body(15, color: p.mut, height: 1.4),
              ),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: AppSpacing.screenPadding,
              child: Column(
                children: [
                  AppButton(label: guestRegisterLabel(l, bonus), onPressed: () => context.push(Routes.interests)),
                  const SizedBox(height: 8),
                  // S2 duvarındaki "Giriş yap" ile aynı: 2 px `line` çerçeve, ink yazı.
                  AppButton(
                    label: l.guestLogin,
                    variant: AppButtonVariant.outlineLine,
                    size: AppButtonSize.medium,
                    onPressed: () => context.push(Routes.login),
                  ),
                ],
              ),
            ),
            CapsLabel(l.profileGuestSection, padding: const EdgeInsets.fromLTRB(24, 24, 24, 8)),
            ProfileMenu(
              label: l.profileMenuLabel,
              margin: AppSpacing.screenPadding,
              items: [
                // Canlıda memnuniyet anketleri (oturum ister → karşılama ekranı); mock tasarımda quiz.
                ProfileMenuItem(
                  label: l.profileMenuSurveys,
                  icon: AppIcons.poll,
                  tile: p.tile2,
                  onTap: () => context.push(ApiConfig.isLive ? Routes.surveys : Routes.quiz),
                ),
                ProfileMenuItem(
                  label: l.profileMenuLegalGuest,
                  icon: ProfileIcons.document,
                  tile: p.sf2,
                  iconColor: p.ink,
                  onTap: () => AppSheet.show<void>(context, builder: (_) => const LegalLinksCard()),
                ),
              ],
            ),
            CapsLabel(l.profileSectionAppearanceGuest, padding: const EdgeInsets.fromLTRB(24, 22, 24, 8)),
            // Ekran görünümü (Normal / Kolay) misafire de açık: ilk açılıştaki seçim buradan yeniden açılır
            // (ayarlar sayfası oturum ister).
            const DividedCard(
              margin: EdgeInsets.fromLTRB(20, 0, 20, 20),
              children: [
                AppearanceModeRow(),
                Padding(padding: EdgeInsets.all(16), child: ThemeModeSelector()),
              ],
            ),
            const AppInfoFooter(margin: EdgeInsets.fromLTRB(20, 0, 20, 28)),
          ],
        ),
      ),
    );
  }
}
