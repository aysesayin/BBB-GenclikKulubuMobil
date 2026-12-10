import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/account_ops.dart';
import '../../../../data/models/profile/account_settings.dart';
import '../../../../data/models/profile/user_profile.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/settings_view_model.dart';
import 'live_contact_parts.dart';
import 'live_email_change_sheet.dart';
import 'live_phone_change_sheet.dart';
import 'settings_rows.dart';

/// Canlı: telefon, e-posta ve şifre satırları tasarımdaki yerinde. Telefon/e-posta `AccountOps.profileEdit`'e göre:
/// açık → değiştirme sheet'i (GK API'si), yeniden bağlan → yeniden giriş sheet'i, yakında → "Yakında" hapı.
/// Şifre değişiminin API'si yok → hep "Yakında". hesap.bursa.bel.tr'ye bağlantı yok.
List<Widget> liveContactRows(BuildContext context, UserProfile user) {
  final l = context.l10n;
  final ops = context.select<SettingsViewModel, AccountOps?>((v) => v.ops);
  final hide = ApiConfig.hideComingSoon;

  Widget row(String title, String value, ContactKind kind) => switch (ops?.profileEdit) {
    // Durum okunana kadar satır yalnız değeri gösterir.
    null => SettingsInfoRow(title: title, value: value),
    AccountOpState.soon => SettingsInfoRow(
      title: title,
      value: value,
      trailing: hide ? null : const _SoonPill(),
      trailingLabel: hide ? null : l.commonComingSoon,
    ),
    AccountOpState.open || AccountOpState.reconnect => SettingsActionRow(
      title: title,
      value: value,
      action: l.profileChange,
      onTap: () => _change(context, kind),
    ),
  };

  return [
    row(l.profilePhone, user.phoneMasked, ContactKind.phone),
    row(l.profileEmail, user.emailMasked, ContactKind.email),
    if (!hide)
      SettingsInfoRow(
        title: l.profilePassword,
        value: l.contactChgPasswordValue,
        trailing: const _SoonPill(),
        trailingLabel: l.commonComingSoon,
      ),
  ];
}

Future<void> _change(BuildContext context, ContactKind kind) async {
  final vm = context.read<SettingsViewModel>();
  final l = context.l10n;
  if (vm.ops?.profileEdit == AccountOpState.reconnect) {
    if (!await showContactReconnectSheet(context)) return;
    final error = await vm.reconnect();
    if (!context.mounted) return;
    if (error != null && error is! CancelledException) showProfileSnack(context, errorMessageFor(l, error));
    // Yenilenen oturumla işlem açıldıysa kişi kaldığı yerden sürer.
    if (error != null || vm.ops?.profileEdit != AccountOpState.open) return;
  }
  if (!context.mounted) return;
  final changed = await (kind == ContactKind.phone ? showLivePhoneChangeSheet(context) : showLiveEmailChangeSheet(context));
  // Sheet içinde yeniden giriş ya da "kapalı" yanıtı olmuş olabilir: durum her kapanışta tazelenir.
  await vm.loadOps();
  if (!changed || !context.mounted) return;
  showProfileSnack(context, l.profileContactUpdated);
  await vm.refreshUser();
}

class _SoonPill extends StatelessWidget {
  const _SoonPill();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return StatusPill(label: context.l10n.commonComingSoon, icon: AppIcons.clock, background: p.purS, foreground: p.purT, fontSize: 11);
  }
}
