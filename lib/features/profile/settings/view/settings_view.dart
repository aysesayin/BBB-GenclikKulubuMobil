import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/session/child_access_controller.dart';
import '../../../../core/storage/cache_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/locale_controller.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/account_settings.dart';
import '../../../../data/repositories/profile_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../content/widgets/active_languages.dart';
import '../../../tour/app_tour.dart';
import '../../hesap_reconnect.dart';
import '../../widgets/delete_account_section.dart';
import '../../widgets/list_skeleton.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/biometric_login.dart';
import '../view_model/settings_view_model.dart';
import '../widgets/appearance_card.dart';
import '../widgets/contact_change_sheet.dart';
import '../widgets/live_contact_rows.dart';
import '../widgets/login_links_section.dart';
import '../widgets/password_change_sheet.dart';
import '../widgets/personal_info_card.dart';
import '../widgets/settings_rows.dart';

/// I2 · Hesap ayarları (tam ekran). Kolay Mod'da dört sade bölüm (İletişim, Bildirimler,
/// Görünüm, Hesap) ve 64 px satırlar; içerik aynıdır.
class SettingsView extends StatelessWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) {
      final vm = SettingsViewModel(sl<ProfileRepository>(), LocalBiometricLogin(sl<CacheStore>()), reconnect: reconnectBursaHesap)..load();
      if (ApiConfig.isLive) unawaited(vm.loadOps());
      return vm;
    },
    child: const _Body(),
  );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SettingsViewModel>();
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: context.l10n.profileSettingsTitle),
          Expanded(
            child: ViewStateBuilder<SettingsData>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(),
              builder: (context, data, {required offline}) => _Content(data: data, offline: offline),
            ),
          ),
        ],
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.data, required this.offline});

  final SettingsData data;
  final bool offline;

  void _report(BuildContext context, AppException? error) {
    if (error != null) showProfileSnack(context, errorMessageOf(context, error));
  }

  Future<void> _changeContact(BuildContext context, ContactKind kind) async {
    final vm = context.read<SettingsViewModel>();
    final l = context.l10n;
    if (!await showContactChangeSheet(context, kind) || !context.mounted) return;
    showProfileSnack(context, l.profileContactUpdated);
    await vm.refreshUser();
  }

  Future<void> _changePassword(BuildContext context) async {
    final vm = context.read<SettingsViewModel>();
    final l = context.l10n;
    if (!await showPasswordChangeSheet(context) || !context.mounted) return;
    showProfileSnack(context, l.profilePasswordUpdated);
    await vm.refreshUser();
  }

  Future<void> _toggleBiometric(BuildContext context, bool on) async {
    final vm = context.read<SettingsViewModel>();
    final l = context.l10n;
    final result = await vm.toggleBiometric(on: on, reason: l.profileBiometricReason);
    if (!context.mounted) return;
    if (result == BiometricToggleResult.failed) showProfileSnack(context, l.profileBiometricFailed);
    if (result == BiometricToggleResult.unavailable) showProfileSnack(context, l.profileBiometricUnavailable);
  }

  /// Tur ana sayfadaki öğeleri gösterir: ayarlar kapanıp ana sayfaya geçilir, tur orada açılır.
  void _replayTour(BuildContext context) {
    AppTour.replay();
    context.go(Routes.home);
  }

  String _passwordSubtitle(AppLocalizations l) {
    final at = data.user.passwordChangedAt?.toLocal();
    if (at == null) return l.profilePasswordNeverChanged;
    final now = DateTime.now();
    var months = (now.year - at.year) * 12 + now.month - at.month;
    if (now.day < at.day) months--;
    return l.profilePasswordChangedMonths(months < 0 ? 0 : months);
  }

  String _biometricTitle(AppLocalizations l, BiometricKind? kind) => switch (kind) {
    BiometricKind.face => l.profileBiometricFace,
    BiometricKind.fingerprint => l.profileBiometricFingerprint,
    _ => l.profileBiometricGeneric,
  };

  @override
  Widget build(BuildContext context) {
    final vm = context.read<SettingsViewModel>();
    final l = context.l10n;
    final easy = context.easyMode;
    final prefs = data.prefs;
    final bioOn = context.select<SettingsViewModel, bool>((v) => v.biometricEnabled);
    final bioKind = context.select<SettingsViewModel, BiometricKind?>((v) => v.biometricKind);
    final live = ApiConfig.isLive;
    // Çocuk oturumu: iletişim, oturumlar, onaylar, bildirim tercihleri ve hesap silme veliye ait (sunucu 403
    // `cocuk.veli_gerekli`); yalnız kişisel bilgiler (okunur) ve görünüm/dil kalır.
    final child = ChildAccessScope.of(context).isChild;

    Widget toggle(String title, String sub, bool value, NotificationPrefs Function(NotificationPrefs, bool) apply) => SettingsSwitchRow(
      title: title,
      subtitle: sub,
      value: value,
      onChanged: (v) => vm.updatePrefs((pr) => apply(pr, v)).then((e) {
        if (context.mounted) _report(context, e);
      }),
    );

    Widget channel(
      String title,
      String? sub,
      bool value,
      NotificationChannels Function(NotificationChannels, bool) apply, {
      bool enabled = true,
    }) => SettingsSwitchRow(
      title: title,
      subtitle: sub,
      value: value,
      onChanged: !enabled
          ? null
          : (v) => vm.updatePrefs((pr) => pr.copyWith(channels: apply(pr.channels ?? const NotificationChannels(), v))).then((e) {
              if (context.mounted) _report(context, e);
            }),
    );

    Widget section(String label, {bool first = false}) =>
        CapsLabel(label, padding: EdgeInsets.fromLTRB(24, first ? 18 : (easy ? 28 : 22), 24, easy ? 10 : 8));

    return ListView(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 32),
      children: [
        if (offline) const OfflineBanner(),
        // Nüfus kaydındaki bilgiler (yalnız okunur): site "Hesap bilgileri" ile aynı.
        section(l.profileSectionPersonal, first: true),
        PersonalInfoCard(user: data.user),
        if (!child) ...[
          section(easy ? l.profileSectionContactEasy : l.profileSectionContact),
          // Canlı: telefon/e-posta GK API'si üzerinden (live_contact_rows.dart); giriş OIDC ile yapıldığından biyometrik
          // giriş satırı yoktur.
          DividedCard(
            children: live
                ? liveContactRows(context, data.user)
                : [
                    SettingsActionRow(
                      title: l.profilePhone,
                      value: data.user.phoneMasked,
                      action: l.profileChange,
                      onTap: () => _changeContact(context, ContactKind.phone),
                    ),
                    SettingsActionRow(
                      title: l.profileEmail,
                      value: data.user.emailMasked,
                      action: l.profileChange,
                      onTap: () => _changeContact(context, ContactKind.email),
                    ),
                    SettingsActionRow(
                      title: l.profilePassword,
                      value: _passwordSubtitle(l),
                      action: l.profileUpdate,
                      onTap: () => _changePassword(context),
                    ),
                    SettingsSwitchRow(
                      title: _biometricTitle(l, bioKind),
                      subtitle: bioKind == null ? l.profileBiometricUnavailable : null,
                      value: bioOn,
                      onChanged: bioKind == null ? null : (v) => _toggleBiometric(context, v),
                    ),
                  ],
          ),
          // Açık oturumlar: hem canlıda hem mock'ta.
          DividedCard(
            children: [
              SettingsActionRow(
                title: l.profileSessionsTitle,
                value: l.profileSessionsRowValue,
                action: l.profileSessionsRowAction,
                onTap: () => context.push(Routes.activeSessions),
              ),
              // Gençlik Kulübü onay metinleri (`profil/onaylar`); eksikse program kaydı reddedilir.
              if (live)
                SettingsActionRow(
                  title: l.hspConsentsTitle,
                  value: l.hspConsentsRowValue,
                  action: l.hspConsentsRowAction,
                  onTap: () => context.push(Routes.consents),
                ),
            ],
          ),
          // Bağlı dış giriş yöntemleri (`profil/giris-baglantilari`); merkezi girişte çoğunlukla boş → bölüm gizli.
          if (live) LoginLinksSection(label: section(l.hsqLinksSection)),
          section(l.profileSectionNotifications),
          // Canlı: sunucu tercihi kanal bazlı ve yalnız ticari iletiyi etkiler → ana izin + kanallar (izin kapalıyken pasif).
          if (prefs.channels case final ch?) ...[
            // Program duyuruları (`duyuruAcik`) ticari izinden bağımsızdır; sunucu alanı döndürmediyse satır yok.
            if (ch.programAnnouncements case final on?) ...[
              DividedCard(
                children: [
                  channel(l.hspNotifProgramAnnouncements, l.hspNotifProgramAnnouncementsSub, on, (c, v) => c.copyWith(programAnnouncements: v)),
                ],
              ),
              const SizedBox(height: 12),
            ],
            DividedCard(
              children: [
                channel(l.profileNotifCommercial, l.profileNotifCommercialSub, ch.commercial, (c, v) => c.copyWith(commercial: v)),
                channel(l.profileNotifChannelPush, null, ch.push, (c, v) => c.copyWith(push: v), enabled: ch.commercial),
                channel(l.profileNotifChannelSms, null, ch.sms, (c, v) => c.copyWith(sms: v), enabled: ch.commercial),
                channel(l.profileNotifChannelEmail, null, ch.email, (c, v) => c.copyWith(email: v), enabled: ch.commercial),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
              child: Text(l.profileNotifTransactionalNote, style: AppTypography.body(12, color: context.palette.mut)),
            ),
          ] else
            DividedCard(
              children: [
                toggle(
                  l.profileNotifOpportunities,
                  l.profileNotifOpportunitiesSub,
                  prefs.opportunities,
                  (pr, v) => pr.copyWith(opportunities: v),
                ),
                toggle(l.profileNotifEvents, l.profileNotifEventsSub, prefs.events, (pr, v) => pr.copyWith(events: v)),
                toggle(l.profileNotifStreak, l.profileNotifStreakSub, prefs.streakReminder, (pr, v) => pr.copyWith(streakReminder: v)),
                toggle(
                  l.profileNotifAnnouncements,
                  l.profileNotifAnnouncementsSub,
                  prefs.announcements,
                  (pr, v) => pr.copyWith(announcements: v),
                ),
                toggle(l.profileNotifAchievements, l.profileNotifAchievementsSub, prefs.achievements, (pr, v) => pr.copyWith(achievements: v)),
              ],
            ),
        ],
        section(easy ? l.profileSectionAppearanceEasy : l.profileSectionAppearance),
        // Arayüz dili cihazda hemen değişir; sunucudaki tercih (canlı `profil/dil`) arkadan yazılır, hatası dili geri almaz.
        // Yalnız sunucuda etkin diller (`diller`); tek dil kalırsa çipler gizli.
        ActiveLanguagesBuilder(
          current: context.watch<LocaleController>().code,
          builder: (context, offered) => AppearanceCard(
            languages: offered,
            language: context.watch<LocaleController>().code,
            onLanguage: (code) {
              unawaited(context.read<LocaleController>().setCode(code));
              unawaited(vm.setLanguage(code));
            },
          ),
        ),
        const SizedBox(height: 12),
        DividedCard(
          children: [
            SettingsActionRow(
              title: l.tourReplayTitle,
              value: l.tourReplayValue,
              action: l.tourReplayAction,
              onTap: () => _replayTour(context),
            ),
          ],
        ),
        if (!child) ...[
          section(l.profileSectionAccount),
          Padding(
            padding: AppSpacing.screenPadding,
            // Canlı: silme talebi destek kaydı olarak açılır (site de böyle).
            child: DeleteAccountSection(onRequest: vm.requestDeletion),
          ),
        ],
      ],
    );
  }
}
