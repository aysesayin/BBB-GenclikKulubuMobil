import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/cached_qr.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/repositories/child_link_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../content/widgets/safe_html_text.dart';
import '../../../profile/widgets/confirm_sheet.dart';
import '../../../profile/widgets/profile_ui.dart' show InlineAlert;
import '../../child_sign_out_flow.dart';
import '../view_model/child_device_link_view_model.dart';
import '../widgets/child_device_list.dart';

/// Ekran kapanırken çocuk listesine dönen istek.
abstract final class ChildDeviceLinkResult {
  /// 422 `cocuk.merkez_hesabi_gerekli`: liste "Çocukları yenile" ile eşitlensin.
  static const syncChildren = 'sync';

  /// 409 `cocuk.cihaz_siniri`: veli "Cihaz kaldır" dedi; çocuğun ekranı cihaz listesini açar.
  static const manageDevices = 'devices';
}

/// B3 · Veli: "Cihaz bağla" (kod + QR, geri sayım, "Yeni kod al") ya da "Bu cihazı çocuğa ata" (güçlü onaydan sonra;
/// başarıda Keşfet çocuk profiliyle açılır). Aydınlatma metni uçtan gelir, beyan işaretlenmeden istek gitmez.
/// [repository], [now] ve [tick] yalnız testte verilir.
class ChildDeviceLinkView extends StatelessWidget {
  const ChildDeviceLinkView({
    super.key,
    required this.childId,
    this.mode = ChildDeviceLinkMode.code,
    this.repository,
    this.now,
    this.tick = const Duration(seconds: 1),
  });

  final String childId;
  final ChildDeviceLinkMode mode;
  final ChildLinkRepository? repository;
  final DateTime Function()? now;
  final Duration tick;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) =>
        ChildDeviceLinkViewModel(repository ?? sl<ChildLinkRepository>(), childId: childId, mode: mode, now: now)..load(),
    child: _Body(tick: tick),
  );
}

class _Body extends StatefulWidget {
  const _Body({required this.tick});

  final Duration tick;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  late final ChildDeviceLinkViewModel _vm;
  Timer? _timer;
  bool _left = false;

  @override
  void initState() {
    super.initState();
    _vm = context.read<ChildDeviceLinkViewModel>()..addListener(_onChange);
  }

  @override
  void dispose() {
    _vm.removeListener(_onChange);
    _timer?.cancel();
    super.dispose();
  }

  /// Geri sayım yalnız geçerli kod ekrandayken çalışır.
  void _onChange() {
    if (_vm.assigned && !_left && mounted) {
      _left = true;
      context.go(Routes.home);
      return;
    }
    final counting = _vm.code != null && !_vm.expired;
    if (counting && _timer == null) {
      _timer = Timer.periodic(widget.tick, (_) {
        if (!mounted) return;
        setState(() {});
        if (_vm.expired) {
          _timer?.cancel();
          _timer = null;
        }
      });
    } else if (!counting) {
      _timer?.cancel();
      _timer = null;
    }
  }

  static String _mmss(Duration d) {
    final s = d.inSeconds;
    return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  }

  Future<void> _assign() async {
    final l = context.l10n;
    if (!_vm.declared) return _vm.assign(); // beyan uyarısını VM gösterir
    final ok = await showConfirmSheet(
      context,
      title: l.childLinkAssignConfirmTitle,
      message: l.childLinkAssignConfirmBody,
      confirmLabel: l.childLinkAssignConfirm,
      destructive: true,
    );
    if (ok && mounted) await _vm.assign();
  }

  void _leave([String? result]) {
    if (context.canPop()) return context.pop(result);
    // Doğrudan açıldıysa (bildirim, bağlantı) "Cihaz kaldır" çocuğun ekranına, öbürleri listeye.
    final vm = context.read<ChildDeviceLinkViewModel>();
    context.go(result == ChildDeviceLinkResult.manageDevices ? Routes.childDetail(vm.childId) : Routes.children);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ChildDeviceLinkViewModel>();
    final l = context.l10n;
    final p = context.palette;
    final assign = vm.mode == ChildDeviceLinkMode.assign;
    final List<Widget> children;
    if (vm.loading && vm.text == null) {
      children = const [SkeletonBox(height: 18), SizedBox(height: 10), SkeletonBox(height: 120), SizedBox(height: 10), SkeletonBox(height: 48)];
    } else if (vm.unavailable) {
      children = [Text(l.childLinkUnavailable, style: AppTypography.body(15, color: p.ink, height: 1.4))];
    } else if (vm.text == null) {
      children = [
        InlineAlert(vm.loadError == null ? l.errorMessage : errorMessageOf(context, vm.loadError!)),
        const SizedBox(height: 12),
        AppButton(label: l.commonRetry, onPressed: () => unawaited(vm.load())),
      ];
    } else if (vm.code != null && !assign) {
      children = _codeSection(vm, l, p);
    } else {
      children = _consentSection(vm, l, p, assign: assign);
    }
    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: assign ? l.childLinkAssignTitle : l.childLinkTitle, onBack: vm.busy ? () {} : _leave),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + MediaQuery.paddingOf(context).bottom),
              children: children,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _consentSection(ChildDeviceLinkViewModel vm, AppLocalizations l, AppPalette p, {required bool assign}) {
    final text = vm.text!;
    final limit = vm.deviceLimit;
    final alert = switch (vm.issue) {
      ChildDeviceLinkIssue.textUpdated => l.childLinkTextUpdated,
      ChildDeviceLinkIssue.centralAccountRequired => l.childLinkCentralRequired,
      ChildDeviceLinkIssue.adult => l.childLinkAdult,
      ChildDeviceLinkIssue.notFound => l.childLinkNotFound,
      ChildDeviceLinkIssue.deviceLimit => limit?.limit == null ? l.childLinkDeviceLimitNoCount : l.childLinkDeviceLimit(limit!.limit!),
      ChildDeviceLinkIssue.parentSessionInvalid => l.childLinkParentSessionInvalid,
      ChildDeviceLinkIssue.other => vm.failure == null ? l.errorMessage : errorMessageOf(context, vm.failure!),
      _ => null,
    };
    return [
      if (assign) ...[Text(l.childLinkAssignIntro, style: AppTypography.body(15, color: p.ink, height: 1.4)), const SizedBox(height: 14)],
      Semantics(
        header: true,
        child: Text(text.title.isEmpty ? l.childLinkConsentHeading : text.title, style: AppTypography.display(20, color: p.ink)),
      ),
      const SizedBox(height: 10),
      // Metin panelden gelir (karar 0048); öteki onay metinleri gibi temizlenmiş HTML (backend 0.44.0).
      Container(
        key: const Key('childLinkConsentBody'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.md)),
        child: SafeHtmlText(text.body, weight: FontWeight.w400, color: p.ink),
      ),
      const SizedBox(height: 12),
      _DeclarationRow(
        value: vm.declared,
        missing: vm.issue == ChildDeviceLinkIssue.declarationMissing,
        onChanged: vm.busy ? null : vm.setDeclared,
      ),
      if (alert != null) ...[const SizedBox(height: 12), InlineAlert(alert)],
      if (limit != null && limit.devices.isNotEmpty) ...[const SizedBox(height: 12), ChildDeviceList(devices: limit.devices)],
      // Veli tarafı: dolu sınırda cihaz kaldırmak için çocuğun cihaz listesi.
      if (vm.issue == ChildDeviceLinkIssue.deviceLimit) ...[
        const SizedBox(height: 12),
        AppButton.outline(
          key: const Key('childLinkManageDevices'),
          label: l.childLinkManageDevices,
          onPressed: () => _leave(ChildDeviceLinkResult.manageDevices),
        ),
      ],
      const SizedBox(height: 16),
      if (vm.issue == ChildDeviceLinkIssue.centralAccountRequired)
        AppButton(label: l.childLinkSyncChildren, onPressed: () => _leave(ChildDeviceLinkResult.syncChildren))
      else if (vm.issue == ChildDeviceLinkIssue.parentSessionInvalid)
        AppButton(
          label: l.childLinkSignInAgain,
          onPressed: () => unawaited(ChildSignOutFlow.signOut(context, afterSignOut: Routes.login)),
        )
      else
        AppButton(
          key: const Key('childLinkSubmit'),
          label: assign ? l.childLinkAssignConfirm : l.childLinkGetCode,
          busy: vm.busy,
          onPressed: vm.busy ? null : () => unawaited(assign ? _assign() : vm.requestCode()),
        ),
    ];
  }

  List<Widget> _codeSection(ChildDeviceLinkViewModel vm, AppLocalizations l, AppPalette p) {
    final code = vm.code!;
    final expired = vm.expired;
    final spaced = code.code.length == 6 ? '${code.code.substring(0, 3)} ${code.code.substring(3)}' : code.code;
    return [
      Text(l.childLinkCodeIntro, style: AppTypography.body(15, color: p.ink, height: 1.4)),
      const SizedBox(height: 20),
      Center(
        child: Opacity(
          opacity: expired ? .25 : 1,
          child: Semantics(
            label: l.childLinkQrSemantics,
            image: true,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(AppRadii.md)),
              child: CachedQr(data: code.qrPayload, size: 220, background: Colors.white),
            ),
          ),
        ),
      ),
      const SizedBox(height: 18),
      Semantics(
        label: l.childLinkCodeSemantics(code.code.split('').join(' ')),
        excludeSemantics: true,
        child: Text(
          spaced,
          key: const Key('childLinkCode'),
          textAlign: TextAlign.center,
          style: AppTypography.display(44, color: expired ? p.mut : p.ink).copyWith(letterSpacing: 4),
        ),
      ),
      const SizedBox(height: 8),
      Semantics(
        liveRegion: expired,
        child: Text(
          expired ? l.childLinkExpired : l.childLinkExpiresIn(_mmss(vm.remaining())),
          key: const Key('childLinkCountdown'),
          textAlign: TextAlign.center,
          style: AppTypography.body(14, weight: FontWeight.w800, color: expired ? p.errorText : p.mut),
        ),
      ),
      if (vm.issue != null && vm.issue != ChildDeviceLinkIssue.declarationMissing) ...[
        const SizedBox(height: 12),
        InlineAlert(vm.failure == null ? l.errorMessage : errorMessageOf(context, vm.failure!)),
      ],
      const SizedBox(height: 20),
      AppButton(
        key: const Key('childLinkNewCode'),
        label: l.childLinkNewCode,
        busy: vm.busy,
        variant: expired ? AppButtonVariant.cta : AppButtonVariant.outlineInk,
        onPressed: vm.busy ? null : () => unawaited(vm.requestCode()),
      ),
    ];
  }
}

/// Veli beyanı (zorunlu): işaretlenmeden istek gitmez.
class _DeclarationRow extends StatelessWidget {
  const _DeclarationRow({required this.value, required this.missing, required this.onChanged});

  final bool value, missing;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final change = onChanged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Pressable(
          key: const Key('childLinkDeclaration'),
          onTap: change == null ? null : () => change(!value),
          haptic: PressHaptic.selection,
          borderRadius: BorderRadius.circular(12),
          semanticLabel: l.childLinkDeclaration,
          checked: value,
          child: ExcludeSemantics(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(value: value, onChanged: change == null ? null : (v) => change(v ?? false), activeColor: p.teal),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(l.childLinkDeclaration, style: AppTypography.body(13, color: change == null ? p.mut : p.ink, height: 1.35)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (missing)
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 2),
            child: Semantics(
              liveRegion: true,
              child: Text(l.childLinkDeclarationRequired, style: AppTypography.body(12, color: p.errorText)),
            ),
          ),
      ],
    );
  }
}
