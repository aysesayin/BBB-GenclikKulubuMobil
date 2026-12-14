import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/network/app_exception.dart';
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

/// Canlı: telefon ve e-posta satırları. `AccountOps.profileEdit`'e göre: açık → değiştirme sheet'i (GK API'si),
/// yeniden bağlan → yeniden giriş sheet'i, kapalı → yalnız değer (düğme yok). Şifre Bursa Hesabı'nın; GK API'sinde
/// değiştirme ucu olmadığından satırı yok.
List<Widget> liveContactRows(BuildContext context, UserProfile user) {
  final l = context.l10n;
  final ops = context.select<SettingsViewModel, AccountOps?>((v) => v.ops);

  Widget row(String title, String value, ContactKind kind) => switch (ops?.profileEdit) {
    // Durum okunana kadar ya da değişim sunucuda kapalıyken satır yalnız değeri gösterir.
    null || AccountOpState.soon => SettingsInfoRow(title: title, value: value),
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
