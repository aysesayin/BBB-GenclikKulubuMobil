import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/account_ops.dart';
import '../../../../data/models/profile/child_approval.dart';
import '../../../../data/models/profile/child_profile.dart';
import '../../../../data/repositories/child_management_repository.dart';
import '../../../../data/repositories/profile_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/bottom_cta_bar.dart';
import '../../widgets/list_skeleton.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/child_approval_inbox_view_model.dart';
import '../view_model/child_approval_view_model.dart';
import '../view_model/children_view_model.dart';
import '../widgets/child_add_card.dart';
import '../widgets/child_approval_inbox_card.dart';
import '../widgets/child_approval_sheet.dart';
import '../widgets/child_remove_flow.dart';
import '../widgets/child_sign_out_requests_card.dart';
import '../widgets/child_tile.dart';
import 'child_detail_view.dart';

/// I4 · Çocuk İşlemleri (tam ekran). Sitedeki gibi başta bekleyen çıkış istekleri; her satırın altında "Çocuk profili
/// ve cihazlar" (B4). [openSingle]: `COCUK_*` bildiriminden gelindi; listede tek çocuk varsa doğrudan onun ekranı
/// açılır (bildirimde çocuk kimliği yok).
class ChildrenView extends StatelessWidget {
  const ChildrenView({super.key, this.openSingle = false});

  final bool openSingle;

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => ChildrenViewModel(sl<ProfileRepository>())..load()),
      // Gelen veli onayı istekleri: ekleme açık olduğu anlaşılınca okunur ([_BodyState._loadInbox]).
      ChangeNotifierProvider(create: (_) => ChildApprovalInboxViewModel(sl<ProfileRepository>())),
    ],
    child: _Body(openSingle: openSingle),
  );
}

class _Body extends StatefulWidget {
  const _Body({required this.openSingle});

  final bool openSingle;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  final _tckn = TextEditingController();
  final _birth = TextEditingController();
  final _refresh = GlobalKey<RefreshIndicatorState>();
  late final ChildrenViewModel _vm;
  late bool _openSingle = widget.openSingle;

  @override
  void initState() {
    super.initState();
    _vm = context.read<ChildrenViewModel>()
      ..addListener(_loadInbox)
      ..addListener(_maybeOpenSingle);
  }

  @override
  void dispose() {
    _vm
      ..removeListener(_loadInbox)
      ..removeListener(_maybeOpenSingle);
    _tckn.dispose();
    _birth.dispose();
    super.dispose();
  }

  /// Bildirimden gelindiyse ve tek çocuk varsa onun ekranı bir kez açılır (geri liste).
  void _maybeOpenSingle() {
    if (!_openSingle) return;
    final kids = _vm.state.dataOrNull;
    if (kids == null) return;
    _openSingle = false;
    if (kids.length != 1) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_openDetail(kids.single));
    });
  }

  /// Çocuğun ekranı; dönüşteki isteğe göre liste yeniden okunur ya da eşitlenir.
  Future<void> _openDetail(ChildProfile child) async {
    final vm = context.read<ChildrenViewModel>();
    final result = await context.push<String>(Routes.childDetail(child.id), extra: ChildDetailArgs(name: child.displayName));
    if (!mounted) return;
    switch (result) {
      case ChildDetailResult.stale:
        unawaited(vm.load());
      case ChildDetailResult.syncChildren:
        unawaited(_refresh.currentState?.show());
      default:
        // Çocuğun görseli ekranında değiştirilmiş olabilir.
        unawaited(vm.reloadQuietly());
    }
  }

  /// Gelen onay istekleri yalnız ekleme açıkken okunur (uç velinin `cocuklar.yaz` iznini ister; site de öyle).
  void _loadInbox() {
    if (_vm.canAdd) context.read<ChildApprovalInboxViewModel>().ensureLoaded();
  }

  Future<void> _sync() async {
    final vm = context.read<ChildrenViewModel>();
    final l = context.l10n;
    if (vm.canAdd) unawaited(context.read<ChildApprovalInboxViewModel>().load());
    final error = await vm.sync();
    if (!mounted) return;
    // Eşitleme sessizce biter: ekran okuyucuya sonucu söyle (WCAG 4.1.3).
    if (error == null) {
      context.announce(l.a11yProfileChildrenSynced);
      return;
    }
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
          // Eylemli snackbar süre dolunca kapanır, çarpıyla da kapatılır; ekran okuyucu, Kolay Mod ya da "Mesajlar
          // kendiliğinden kapanmasın" ayarında açık kalır (WCAG 2.2.1).
          persist: context.keepMessagesOpen,
          showCloseIcon: true,
          duration: const Duration(seconds: 6),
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
    final parents = result == null ? vm.takeApprovalParents() : null;
    if (result != null || !vm.canAdd || parents != null) {
      _tckn.clear();
      _birth.clear();
    }
    // Çocuk başka veliye bağlı: veli onayı akışı (veli seç → kod ya da velinin hesabından onay).
    if (parents != null) return _requestApproval(parents);
    if (result == null) return;
    Haptics.medium();
    final added = result.added;
    showProfileSnack(context, added == null ? l.profileChildAddedPending : l.profileChildAdded(added.displayName));
  }

  Future<void> _requestApproval(List<ChildApprovalParent> parents) async {
    final vm = context.read<ChildrenViewModel>();
    final l = context.l10n;
    final result = await showChildApprovalSheet(context, parents);
    // Sheet kapatıldıysa istek Bursa Hesabı'nda açık kalır; onaylanınca liste eşitlemeyle gelir.
    if (result == null || !mounted) return;
    vm.finishApproval(result);
    if (result.outcome == ChildApprovalOutcome.approved) Haptics.medium();
    if (childApprovalOutcomeText(l, result) case final text?) showProfileSnack(context, text);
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
          AppBackHeader(
            title: l.profileChildrenTitle,
            // Eşitleme yalnız aşağı çekmeyle değil, düğmeyle de yapılabilir (WCAG 2.5.7 / 2.1.1); göstergeyi de açar.
            trailing: [
              AppIconButton(
                icon: AppIcons.refresh,
                semanticLabel: l.a11yProfileChildrenSync,
                onPressed: hasData ? () => _refresh.currentState?.show() : null,
              ),
            ],
          ),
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
    // Ekleme sunucuda kapalıysa kart çizilmez ("Yakında" yok).
    final showAddCard = vm.addState != AccountOpState.soon;
    return RefreshIndicator(
      key: _refresh,
      onRefresh: _sync,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (offline) const OfflineBanner(),
          // Sitedeki gibi sayfanın başında: bütün çocukların bekleyen çıkış istekleri (10 sn'de bir yoklanır).
          if (kids.isNotEmpty && sl.isRegistered<ChildManagementRepository>())
            ChildSignOutRequestsCard(
              children: [for (final k in kids) (id: k.id, name: k.displayName)],
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            ),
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
                  // B4 (sitedeki gibi): çocuğun ekranı (özet, çıkış istekleri, izinler, cihazlar, PIN).
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: AppButton.outline(
                        key: Key('childProfile-${kids[i].id}'),
                        label: l.childListProfile,
                        semanticLabel: l.childListProfileSemantics(kids[i].displayName),
                        icon: AppIcons.phone,
                        size: AppButtonSize.small,
                        expand: false,
                        onPressed: () => unawaited(_openDetail(kids[i])),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          // Bu veliye gelen onay istekleri (boşsa ya da okunamadıysa çizilmez).
          if (vm.canAdd) const ChildApprovalInboxCard(),
          if (showAddCard)
            ChildAddCard(vm: vm, tckn: _tckn, birth: _birth, onSubmit: _submit, onReconnect: () => unawaited(_reconnect()))
          else
            const SizedBox(height: 24),
        ],
      ),
    );
  }
}
