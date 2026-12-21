import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/di/locator.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/repositories/child_management_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/profile_ui.dart';
import '../view_model/child_approval_poller.dart';
import '../view_model/child_sign_out_requests_view_model.dart';
import 'child_detail_sections.dart';

/// "Profilden çıkış istekleri" kartı (sitede `CocukCikisIstekleri.vue`): her satırda "{çocuk} · {cihaz}", son
/// geçerlilik saati, çocuğa söylenecek kod ve "Onayla". İstek yoksa hiçbir şey çizilmez. Ekran görünürken
/// [pollEvery]'de bir tazelenir (üstüne sayfa açılınca ya da uygulama arka plandayken durur, öne dönünce hemen sorar).
/// [onApproved]: onaydan sonra (çocuğun ekranı özetini yeniden okur).
class ChildSignOutRequestsCard extends StatelessWidget {
  const ChildSignOutRequestsCard({
    super.key,
    required this.children,
    this.repository,
    this.onApproved,
    this.pollEvery = ChildSignOutRequestsViewModel.pollEvery,
    this.padding = EdgeInsets.zero,
  });

  final List<({String id, String name})> children;
  final ChildManagementRepository? repository;
  final VoidCallback? onApproved;
  final Duration pollEvery;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => ChildSignOutRequestsViewModel(repository ?? sl<ChildManagementRepository>(), children: children)..load(),
    child: _Card(children: children, onApproved: onApproved, pollEvery: pollEvery, padding: padding),
  );
}

class _Card extends StatefulWidget {
  const _Card({required this.children, required this.onApproved, required this.pollEvery, required this.padding});

  final List<({String id, String name})> children;
  final VoidCallback? onApproved;
  final Duration pollEvery;
  final EdgeInsetsGeometry padding;

  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  late final ChildSignOutRequestsViewModel _vm = context.read<ChildSignOutRequestsViewModel>();
  late final ChildApprovalPoller _poller = ChildApprovalPoller(every: widget.pollEvery, onTick: () => unawaited(_vm.load()));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Yalnız ekran görünürken: üstüne başka sayfa açılınca TickerMode kapanır.
    if (TickerMode.of(context)) {
      _poller.start();
    } else {
      _poller.stop();
    }
  }

  @override
  void didUpdateWidget(_Card old) {
    super.didUpdateWidget(old);
    _vm.setChildren(widget.children);
  }

  @override
  void dispose() {
    _poller.dispose();
    super.dispose();
  }

  Future<void> _approve(ChildSignOutRow row) async {
    final l = context.l10n;
    final error = await _vm.approve(row);
    if (!mounted) return;
    if (error != null) {
      showProfileSnack(context, childManagementErrorText(context, error, fallback: l.childRequestFailed));
      return;
    }
    Haptics.medium();
    showProfileSnack(context, l.childRequestApproved(row.childName));
    widget.onApproved?.call();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ChildSignOutRequestsViewModel>();
    if (vm.rows.isEmpty) return const SizedBox.shrink();
    final l = context.l10n;
    final p = context.palette;
    return Padding(
      padding: widget.padding,
      child: Container(
        key: const Key('childSignOutRequests'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: p.yelS, borderRadius: BorderRadius.circular(AppRadii.lg)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(l.childRequestsTitle, style: AppTypography.display(19, color: p.ink))),
            for (final row in vm.rows) ...[const SizedBox(height: 10), _row(context, vm, row)],
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, ChildSignOutRequestsViewModel vm, ChildSignOutRow row) {
    final l = context.l10n;
    final p = context.palette;
    final r = row.request;
    final code = r.code.length == 6 ? '${r.code.substring(0, 3)} ${r.code.substring(3)}' : r.code;
    return Container(
      key: Key('childRequest-${r.id}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l.childRequestRow(row.childName, r.deviceName ?? l.childLinkDeviceUnnamed),
            style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
          ),
          const SizedBox(height: 2),
          Text(l.childRequestValidUntil(childTime(context, r.expiresAt)), style: AppTypography.body(12, color: p.mut)),
          const SizedBox(height: 6),
          Semantics(
            label: '${l.childRequestCodeNote} ${r.code.split('').join(' ')}',
            excludeSemantics: true,
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                Text(l.childRequestCodeNote, style: AppTypography.body(13, color: p.ink)),
                Text(
                  code,
                  key: Key('childRequestCode-${r.id}'),
                  textDirection: TextDirection.ltr,
                  style: AppTypography.display(22, color: p.ink).copyWith(letterSpacing: 2),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          AppButton(
            key: Key('childRequestApprove-${r.id}'),
            label: l.childRequestApprove,
            semanticLabel: l.childRequestApproveSemantics(row.childName),
            size: AppButtonSize.medium,
            busy: vm.approvingId == r.id,
            onPressed: vm.approvingId == null ? () => unawaited(_approve(row)) : null,
          ),
        ],
      ),
    );
  }
}
