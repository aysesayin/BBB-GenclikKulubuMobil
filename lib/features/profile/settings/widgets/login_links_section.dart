import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/account_extras.dart';
import '../../../../data/repositories/account_extras_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/confirm_sheet.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/login_links_view_model.dart';

/// Ayarlar › "Bağlı giriş yöntemleri" (yalnız canlı). Liste boşsa hiçbir şey çizmez.
class LoginLinksSection extends StatelessWidget {
  const LoginLinksSection({super.key, required this.label});

  /// Bölüm başlığı (ayarlar ekranının bölüm etiketi biçimiyle).
  final Widget label;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => LoginLinksViewModel(sl<AccountExtrasRepository>())..load(),
    child: _Body(label: label),
  );
}

String loginMethodName(AppLocalizations l, String method) => switch (method) {
  'EDEVLET' => l.hsqLinksEdevlet,
  'GOOGLE_OAUTH' => l.hsqLinksGoogle,
  'APPLE_OAUTH' => l.hsqLinksApple,
  'MICROSOFT_OAUTH' => l.hsqLinksMicrosoft,
  'KLASIK_SMS' => l.hsqLinksSms,
  _ => l.hsqLinksOther,
};

class _Body extends StatelessWidget {
  const _Body({required this.label});

  final Widget label;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<LoginLinksViewModel>();
    if (vm.items.isEmpty) return const SizedBox.shrink();
    final l = context.l10n;
    final error = switch (vm.error) {
      null => null,
      ValidationException() => l.hsqLinksLastMethod,
      final e => errorMessageOf(context, e),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        label,
        DividedCard(children: [for (final link in vm.items) _LinkRow(link: link)]),
        if (error != null) Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 0), child: InlineAlert(error)),
      ],
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({required this.link});

  final LoginLink link;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<LoginLinksViewModel>();
    final l = context.l10n;
    final name = loginMethodName(l, link.method);
    final linked = link.linkedAt;
    final subtitle = [?link.displayName, if (linked != null) l.hsqLinksLinkedOn(ProfileFmt.dmy(linked))].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Expanded(child: TitleSubtitle(title: name, subtitle: subtitle)),
          AppButton.text(
            label: l.hsqLinksRemove,
            expand: false,
            busy: vm.removingId == link.id,
            onPressed: vm.removingId != null ? null : () => _remove(context, vm, name),
          ),
        ],
      ),
    );
  }

  Future<void> _remove(BuildContext context, LoginLinksViewModel vm, String name) async {
    final l = context.l10n;
    final ok = await showConfirmSheet(
      context,
      title: l.hsqLinksRemoveTitle,
      message: l.hsqLinksRemoveConfirm(name),
      confirmLabel: l.hsqLinksRemove,
      destructive: true,
    );
    if (ok) await vm.remove(link.id);
  }
}
