import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/account_ops.dart';
import '../../../../data/models/profile/child_profile.dart';
import '../../../../data/repositories/profile_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/bottom_cta_bar.dart';
import '../../widgets/list_skeleton.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/children_view_model.dart';
import '../widgets/child_add_card.dart';
import '../widgets/child_remove_flow.dart';
import '../widgets/child_tile.dart';

/// I4 · Çocuk İşlemleri (tam ekran).
class ChildrenView extends StatelessWidget {
  const ChildrenView({super.key});

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider(create: (_) => ChildrenViewModel(sl<ProfileRepository>())..load(), child: const _Body());
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  final _tckn = TextEditingController();
  final _birth = TextEditingController();

  @override
  void dispose() {
    _tckn.dispose();
    _birth.dispose();
    super.dispose();
  }

  Future<void> _sync() async {
    final vm = context.read<ChildrenViewModel>();
    final l = context.l10n;
    final error = await vm.sync();
    if (error == null || !mounted) return;
    if (!ChildrenViewModel.needsReconnect(error)) {
      showProfileSnack(context, errorMessageOf(context, error));
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l.childrenSyncReconnect),
          action: SnackBarAction(label: l.profileChildReloginAction, onPressed: () => unawaited(_reconnect())),
        ),
      );
  }

  /// Uygulama içi Bursa Hesabı girişi; kişi pencereyi kapattıysa sessiz.
  Future<void> _reconnect() async {
    final error = await context.read<ChildrenViewModel>().reconnect();
    if (error != null && mounted) showProfileSnack(context, errorMessageOf(context, error));
  }

  Future<void> _submit() async {
    final vm = context.read<ChildrenViewModel>();
    final l = context.l10n;
    FocusScope.of(context).unfocus();
    final result = await vm.add(tckn: _tckn.text, birthDate: _birth.text);
    if (!mounted) return;
    // KVKK: başarıdan sonra ya da form kapanınca TCKN alanda bile kalmaz.
    if (result != null || !vm.canAdd) {
      _tckn.clear();
      _birth.clear();
    }
    if (result == null) return;
    Haptics.medium();
    final added = result.added;
    showProfileSnack(context, added == null ? l.profileChildAddedPending : l.profileChildAdded(added.displayName));
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ChildrenViewModel>();
    final l = context.l10n;
    final hasData = vm.state.dataOrNull != null;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.profileChildrenTitle),
          Expanded(
            child: ViewStateBuilder<List<ChildProfile>>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const ProfileListSkeleton(blocks: [76, 76, 320]),
              builder: (context, kids, {required offline}) => _content(context, vm, kids, offline: offline),
            ),
          ),
          // CTA yalnız ekleme açıkken (yeniden bağlan / yakında kartında gönderim yok).
          if (hasData && vm.canAdd)
            BottomCtaBar(
              child: AppButton(label: l.profileChildSubmit, busy: vm.submitting, onPressed: _submit),
            ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, ChildrenViewModel vm, List<ChildProfile> kids, {required bool offline}) {
    final p = context.palette;
    final l = context.l10n;
    // Kaldırma kapalıysa ("yakında") satır dokunulmaz; görünüm değişmez.
    final removable = vm.removeState != AccountOpState.soon;
    final showAddCard = vm.addState != AccountOpState.soon || !ApiConfig.hideComingSoon;
    return RefreshIndicator(
      onRefresh: _sync,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (offline) const OfflineBanner(),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: Text(l.profileChildrenIntro, style: AppTypography.body(14, color: p.mut)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (kids.isEmpty) Text(l.profileChildrenEmpty, style: AppTypography.body(14, color: p.mut)),
                for (var i = 0; i < kids.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  ChildTile(
                    child: kids[i],
                    index: i,
                    onTap: removable && vm.removingId == null
                        ? () => unawaited(openChildRemoveSheet(context, vm, kids[i], onReconnect: _reconnect))
                        : null,
                  ),
                ],
              ],
            ),
          ),
          if (showAddCard)
            ChildAddCard(vm: vm, tckn: _tckn, birth: _birth, onSubmit: _submit, onReconnect: () => unawaited(_reconnect()))
          else
            const SizedBox(height: 24),
        ],
      ),
    );
  }
}
