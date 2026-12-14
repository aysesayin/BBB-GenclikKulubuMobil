import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/account_extras.dart';
import '../../../../data/models/profile/account_ops.dart';
import '../../../../data/repositories/account_extras_repository.dart';
import '../../../../data/repositories/profile_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/confirm_sheet.dart';
import '../../widgets/list_skeleton.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/qualifications_view_model.dart';
import '../widgets/qualification_apply_sheet.dart';
import '../widgets/qualification_texts.dart';
import '../widgets/qualification_tile.dart';

/// Profil › Niteliklerim (`/profil/niteliklerim`, yalnız canlı).
class QualificationsView extends StatelessWidget {
  const QualificationsView({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => QualificationsViewModel(sl<AccountExtrasRepository>(), sl<ProfileRepository>())..load(),
    child: const _Body(),
  );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<QualificationsViewModel>();
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        children: [
          AppBackHeader(title: context.l10n.hsqQualTitle),
          Expanded(
            child: ViewStateBuilder<QualificationList>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(),
              builder: (context, data, {required offline}) => RefreshIndicator(
                onRefresh: vm.refresh,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.paddingOf(context).bottom + 24),
                  children: [
                    if (offline) const OfflineBanner(),
                    Text(context.l10n.hsqQualIntro, style: AppTypography.body(13, color: context.palette.mut, height: 1.4)),
                    const SizedBox(height: 14),
                    ...switch (vm.opState) {
                      AccountOpState.open => _open(context, vm, data),
                      AccountOpState.reconnect => [_ReconnectCard(vm: vm)],
                      // Başvuru sunucuda kapalı: yalnız var olan başvurular, yeni başvuru düğmesi yok ("Yakında" yok).
                      AccountOpState.soon => _closed(context, data),
                    },
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _closed(BuildContext context, QualificationList data) => [
    for (final q in data.items) QualificationTile(item: q),
  ];

  List<Widget> _open(BuildContext context, QualificationsViewModel vm, QualificationList data) {
    final l = context.l10n;
    return [
      if (vm.children.isNotEmpty) ...[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilterPill(label: l.hsqQualSelf, selected: vm.childId == null, onTap: () => vm.selectPerson(null)),
            for (final c in vm.children)
              FilterPill(label: c.displayName, selected: vm.childId == c.id, onTap: () => vm.selectPerson(c.id)),
          ],
        ),
        const SizedBox(height: 14),
      ],
      if (vm.notice case final n?) ...[
        _NoticeBox(n == QualificationNotice.received ? l.hsqQualReceived : l.hsqQualWithdrawn),
        const SizedBox(height: 12),
      ],
      if (vm.error case final e?) ...[InlineAlert(qualificationErrorText(context, e)), const SizedBox(height: 12)],
      if (data.items.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(l.hsqQualEmpty, style: AppTypography.body(14, color: context.palette.mut)),
        )
      else
        for (final q in data.items)
          QualificationTile(
            item: q,
            busy: vm.withdrawingId == q.id,
            onWithdraw: q.withdrawable && vm.withdrawingId == null ? () => _withdraw(context, vm, q) : null,
          ),
      if (vm.canApply) ...[
        const SizedBox(height: 16),
        AppButton(label: l.hsqQualApply, onPressed: () => _apply(context, vm, data)),
      ],
    ];
  }

  Future<void> _withdraw(BuildContext context, QualificationsViewModel vm, Qualification q) async {
    final l = context.l10n;
    final ok = await showConfirmSheet(
      context,
      title: l.hsqQualWithdraw,
      message: l.hsqQualWithdrawConfirm,
      confirmLabel: l.hsqQualWithdraw,
      destructive: true,
    );
    if (ok) await vm.withdraw(q);
  }

  Future<void> _apply(BuildContext context, QualificationsViewModel vm, QualificationList data) async {
    final name = vm.childName ?? context.l10n.hsqQualSelf;
    final outcome = await showQualificationApplySheet(context, types: data.applicableTypes, childId: vm.childId, personName: name);
    switch (outcome) {
      case QualificationApplyOutcome(applied: true):
        await vm.applied();
      case QualificationApplyOutcome(:final blocked?):
        vm.block(blocked);
      default:
        break;
    }
  }
}

class _NoticeBox extends StatelessWidget {
  const _NoticeBox(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: p.grnS, borderRadius: BorderRadius.circular(16)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppIcon(AppIcons.check, size: 18, color: p.grnT, strokeWidth: 2.6),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: AppTypography.body(13, weight: FontWeight.w800, color: p.grnT, height: 1.4))),
          ],
        ),
      ),
    );
  }
}

class _ReconnectCard extends StatelessWidget {
  const _ReconnectCard({required this.vm});

  final QualificationsViewModel vm;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.hsqQualReconnectBody, style: AppTypography.body(14, color: p.mut, height: 1.4)),
          if (vm.error case final e?) ...[const SizedBox(height: 12), InlineAlert(errorMessageOf(context, e))],
          const SizedBox(height: 16),
          AppButton.outline(label: l.hsqQualReconnectAction, busy: vm.reconnecting, onPressed: vm.reconnect),
        ],
      ),
    );
  }
}
