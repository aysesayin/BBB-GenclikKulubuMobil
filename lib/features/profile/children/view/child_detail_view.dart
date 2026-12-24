import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/network/child_profile_codes.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/profile/child_access.dart';
import '../../../../data/models/profile/child_link.dart';
import '../../../../data/repositories/child_link_repository.dart';
import '../../../../data/repositories/child_management_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../child_profile/link/view/child_device_link_view.dart';
import '../../../child_profile/link/widgets/child_link_entries.dart';
import '../../picture/widgets/child_picture_section.dart';
import '../../widgets/confirm_sheet.dart';
import '../../widgets/list_skeleton.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/child_detail_view_model.dart';
import '../widgets/child_detail_sections.dart';
import '../widgets/child_pin_sheet.dart';
import '../widgets/child_sign_out_requests_card.dart';

/// Listeden açılışta taşınanlar (`extra`). Doğrudan adresle açılınca boş: başlık özetten gelir.
class ChildDetailArgs {
  const ChildDetailArgs({this.name});

  /// Listedeki ad (özet gelene kadar başlık).
  final String? name;
}

/// Ekran kapanırken çocuk listesine dönen istek.
abstract final class ChildDetailResult {
  /// 404 `cocuk.bulunamadi`: liste eskidi, yeniden okunsun.
  static const stale = 'stale';

  /// Bağlama ekranı ya da 422 `merkez_hesabi_gerekli`: liste "Çocukları yenile" ile eşitlensin.
  static const syncChildren = ChildDeviceLinkResult.syncChildren;
}

/// B4 · Velinin çocuk ekranı (sitede `hesabim/cocuk-profili/[id].vue`, aynı sıra): özet, bekleyen çıkış istekleri
/// (10 sn'de bir yoklanır), izinler, bağlı cihazlar (kaldır; "Cihaz bağla", PIN, "Bu cihazı çocuğa ata").
/// [repository], [linkRepository], [now] ve [pollEvery] yalnız testte verilir.
class ChildDetailView extends StatelessWidget {
  const ChildDetailView({
    super.key,
    required this.childId,
    this.args = const ChildDetailArgs(),
    this.repository,
    this.linkRepository,
    this.now,
    this.pollEvery = const Duration(seconds: 10),
  });

  final String childId;
  final ChildDetailArgs args;
  final ChildManagementRepository? repository;
  final ChildLinkRepository? linkRepository;
  final DateTime Function()? now;
  final Duration pollEvery;

  @override
  Widget build(BuildContext context) {
    final repo = repository ?? sl<ChildManagementRepository>();
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ChildDetailViewModel(repo, childId: childId, now: now)..load()),
        // B3: cihaz bağlama açık mı (aydınlatma metni yayımlanmadıysa "bağlama kapalı" notu).
        ChangeNotifierProvider(
          create: (_) =>
              ChildLinkAvailability(linkRepository ?? (sl.isRegistered<ChildLinkRepository>() ? sl<ChildLinkRepository>() : null))
                ..load(),
        ),
      ],
      child: _Body(args: args, repository: repo, pollEvery: pollEvery),
    );
  }
}

class _Body extends StatefulWidget {
  const _Body({required this.args, required this.repository, required this.pollEvery});

  final ChildDetailArgs args;
  final ChildManagementRepository repository;
  final Duration pollEvery;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  late final ChildDetailViewModel _vm;
  final _devicesKey = GlobalKey();
  bool _left = false;
  String? _permissionError;

  @override
  void initState() {
    super.initState();
    _vm = context.read<ChildDetailViewModel>()..addListener(_onChange);
  }

  @override
  void dispose() {
    _vm.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (_vm.notFound && !_left && mounted) {
      _left = true;
      showProfileSnack(context, context.l10n.childErrorNotFound);
      _leave(ChildDetailResult.stale);
    }
  }

  void _leave([String? result]) {
    if (context.canPop()) {
      context.pop(result);
    } else {
      context.go(Routes.children);
    }
  }

  String get _name => _vm.summary?.name ?? widget.args.name ?? '';

  Future<void> _remove(ChildLinkedDevice d) async {
    final l = context.l10n;
    final name = d.deviceName ?? l.childLinkDeviceUnnamed;
    final ok = await showConfirmSheet(
      context,
      title: name,
      message: l.childDeviceRemoveConfirm,
      confirmLabel: l.childDeviceRemove,
      destructive: true,
    );
    if (!ok || !mounted) return;
    final error = await _vm.removeDevice(d.sessionId);
    if (!mounted || _vm.notFound) return;
    if (error != null) return showProfileSnack(context, childManagementErrorText(context, error));
    Haptics.medium();
    showProfileSnack(context, l.childDeviceRemoved(name));
  }

  Future<void> _toggle(ChildPermission p, bool value) async {
    final l = context.l10n;
    setState(() => _permissionError = null);
    final error = await _vm.setPermission(p, value);
    if (!mounted || _vm.notFound) return;
    if (error != null) {
      setState(() => _permissionError = childManagementErrorText(context, error));
      return;
    }
    final (section, _) = childPermissionText(l, p);
    context.announce(value ? l.childPermissionsOn(section) : l.childPermissionsOff(section));
  }

  Future<void> _pin() async {
    final l = context.l10n;
    final saved = await showChildPinSheet(context, _vm, name: _name, change: _vm.pinSet);
    if (!saved || !mounted || _vm.notFound) return;
    Haptics.medium();
    showProfileSnack(context, l.childPinSaved);
  }

  Future<void> _link({required bool assign}) async {
    final result = await context.push<String>(Routes.childDeviceLink(_vm.childId, assign: assign, name: _name));
    if (!mounted) return;
    if (result == ChildDeviceLinkResult.syncChildren) return _leave(ChildDetailResult.syncChildren);
    unawaited(_vm.load());
    // "Cihaz kaldır" (cihaz sınırı 409'u): cihaz listesi gösterilir.
    if (result == ChildDeviceLinkResult.manageDevices) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _devicesKey.currentContext;
        if (target != null && target.mounted) unawaited(Scrollable.ensureVisible(target, duration: AppDurations.sheet));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ChildDetailViewModel>();
    final l = context.l10n;
    final p = context.palette;
    final link = context.watch<ChildLinkAvailability>();
    final name = vm.summary?.name ?? widget.args.name;
    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: name == null ? l.childDetailDefaultTitle : l.childDetailTitle(name), onBack: _leave),
          Expanded(child: _content(context, vm, link)),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, ChildDetailViewModel vm, ChildLinkAvailability link) {
    final l = context.l10n;
    final summary = vm.summary;
    final error = vm.error;
    if (summary == null) {
      if (vm.loading) return const ProfileListSkeleton(blocks: [140, 120, 240, 200]);
      if (error != null && error.code == ChildProfileCodes.centralAccountRequired) {
        // Sitedeki "Önce listeyi yenile" kartı: eylem Çocuk İşlemleri'ne döner ve eşitler.
        return EmptyState(
          title: l.childDetailCentralTitle,
          message: l.childErrorCentralRequired,
          ctaLabel: l.childDetailCentralAction,
          onCta: () => _leave(ChildDetailResult.syncChildren),
        );
      }
      if (error != null && !vm.notFound) return ErrorStateView(error: error, onRetry: vm.load);
      return const SizedBox.shrink();
    }
    return RefreshIndicator(
      onRefresh: vm.load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          if (error is NetworkException) const OfflineBanner(),
          // Görsel ve "Avatarı değiştir" (yalnız avatar); uç yoksa bölüm yok.
          ChildPictureSection(childId: vm.childId, name: summary.name ?? widget.args.name ?? ''),
          ChildSummaryCard(summary: summary),
          ChildSignOutRequestsCard(
            children: [(id: vm.childId, name: summary.name ?? widget.args.name ?? '')],
            repository: widget.repository,
            pollEvery: widget.pollEvery,
            padding: const EdgeInsets.only(top: 16),
            onApproved: () => unawaited(vm.load()),
          ),
          ChildPermissionsCard(vm: vm, onToggle: (perm, v) => unawaited(_toggle(perm, v)), error: _permissionError),
          KeyedSubtree(
            key: _devicesKey,
            child: ChildDevicesCard(
              vm: vm,
              linkAvailable: link.loaded ? link.available : null,
              onRemove: (d) => unawaited(_remove(d)),
              onLink: () => unawaited(_link(assign: false)),
              onPin: () => unawaited(_pin()),
              onAssign: () => unawaited(_link(assign: true)),
            ),
          ),
        ],
      ),
    );
  }
}
