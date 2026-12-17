import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/active_session.dart';
import '../../../../data/repositories/profile_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/confirm_sheet.dart';
import '../../widgets/list_skeleton.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/sessions_view_model.dart';

/// Ayarlar › Açık oturumlar (`/profil/oturumlar`).
class SessionsView extends StatelessWidget {
  const SessionsView({super.key});

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider(create: (_) => SessionsViewModel(sl<ProfileRepository>())..load(), child: const _Body());
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SessionsViewModel>();
    final l = context.l10n;
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        children: [
          AppBackHeader(title: l.profileSessionsTitle),
          Expanded(
            child: ViewStateBuilder<List<ActiveSession>>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(),
              empty: (_) => EmptyState(title: l.profileSessionsEmpty, message: ''),
              builder: (context, items, {required offline}) => RefreshIndicator(
                onRefresh: vm.refresh,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.paddingOf(context).bottom + 24),
                  children: [
                    if (offline) const OfflineBanner(),
                    Text(l.profileSessionsIntro, style: AppTypography.body(13, color: context.palette.mut)),
                    const SizedBox(height: 12),
                    for (final s in items) _SessionTile(session: s),
                    if (vm.error case final e?) ...[const SizedBox(height: 12), InlineAlert(errorMessageOf(context, e))],
                    if (vm.hasOthers) ...[
                      const SizedBox(height: 16),
                      AppButton.outline(
                        label: l.profileSessionsCloseOthers,
                        busy: vm.busy == '*',
                        onPressed: vm.busy != null ? null : () => _closeOthers(context),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _closeOthers(BuildContext context) async {
    final l = context.l10n;
    final vm = context.read<SessionsViewModel>();
    final ok = await showConfirmSheet(
      context,
      title: l.profileSessionsCloseOthers,
      message: l.profileSessionsCloseOthersConfirm,
      confirmLabel: l.profileSessionsCloseOthers,
      destructive: true,
    );
    if (!ok) return;
    // Kapanan satırlar sessizce kalkar; sonucu ekran okuyucuya söyle (WCAG 4.1.3).
    if (await vm.closeOthers() && context.mounted) context.announce(l.a11yProfileSessionsOthersClosed);
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({required this.session});

  final ActiveSession session;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final vm = context.watch<SessionsViewModel>();
    final locale = Localizations.localeOf(context).languageCode;
    final mobile = session.deviceType.toUpperCase() == 'MOBIL';
    final name = (session.deviceName?.isNotEmpty ?? false)
        ? session.deviceName!
        : (mobile ? l.profileSessionsMobile : l.profileSessionsWeb);
    final last = session.lastUsed?.toLocal();
    final detail = [
      if (last != null) l.profileSessionsLastUsed('${Fmt.dayMonth(last, locale)} ${Fmt.time(last, locale)}'),
      ?session.ipAddress,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.tile)),
      child: Row(
        children: [
          AppIcon(mobile ? AppIcons.phone : AppIcons.globe, color: p.ink),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(name, style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink)),
                    if (session.isCurrent) TagBadge(label: l.profileSessionsThisDevice, fontSize: 11),
                  ],
                ),
                if (detail.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(detail, style: AppTypography.body(12, color: p.mut)),
                ],
              ],
            ),
          ),
          if (!session.isCurrent)
            AppButton.text(
              label: l.profileSessionsClose,
              // Her satırın düğmesi hangi oturumu kapattığını söyler: "Kapat: iPhone 15" (WCAG 2.4.6 / 2.5.3).
              semanticLabel: l.a11yProfileLabelValue(l.profileSessionsClose, name),
              expand: false,
              busy: vm.busy == session.id,
              onPressed: vm.busy != null
                  ? null
                  : () async {
                      // Kapanan satır ağaçtan çıkar: duyuru sayfanın (gezginin) bağlamıyla yapılır (WCAG 4.1.3).
                      final page = Navigator.of(context).context;
                      if (await vm.close(session.id) && page.mounted) page.announce(l.a11yProfileSessionClosed(name));
                    },
            ),
        ],
      ),
    );
  }
}
