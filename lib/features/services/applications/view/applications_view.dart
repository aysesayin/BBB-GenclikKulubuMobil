import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/application.dart';
import '../../../../data/repositories/application_repository.dart';
import '../../../../data/services/cart_payment_launcher.dart';
import '../../../../l10n/l10n.dart';
import '../view_model/applications_view_model.dart';
import '../widgets/application_card.dart';
import '../widgets/cancel_preview_sheet.dart';
import '../widgets/cancel_request_sheet.dart';
import '../widgets/waitlist_offer_card.dart';

/// H5 · Başvurularım (Profil sekmesi içinde).
class ApplicationsView extends StatelessWidget {
  const ApplicationsView({super.key, this.initialTab = ApplicationsTab.active});

  /// Bağlantının açtığı sekme (`/profil/basvurularim?durum=`, bkz. [ApplicationsTab.fromQuery]).
  final ApplicationsTab initialTab;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (_) =>
            ApplicationsViewModel(sl<ApplicationRepository>(), payment: sl<PaymentLauncher>(), initialTab: initialTab)..load(),
        child: _LinkedTab(tab: initialTab, child: const _Body()),
      );
}

/// Sayfa açıkken gelen bağlantı başka sekme isterse (ör. Başvurularım açıkken iptal bildirimi → Geçmiş) o sekmeye
/// geçer: go_router aynı sayfayı yeniden kullanır, görünüm modeli yeniden kurulmaz ([ApplicationsView.initialTab]
/// yalnız ilk kurulumda okunurdu).
class _LinkedTab extends StatefulWidget {
  const _LinkedTab({required this.tab, required this.child});

  final ApplicationsTab tab;
  final Widget child;

  @override
  State<_LinkedTab> createState() => _LinkedTabState();
}

class _LinkedTabState extends State<_LinkedTab> {
  @override
  void didUpdateWidget(_LinkedTab old) {
    super.didUpdateWidget(old);
    if (widget.tab == old.tab) return;
    final tab = widget.tab;
    // Derleme sırasında yükleme (ve bildirim) başlamasın: bir sonraki karede.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(context.read<ApplicationsViewModel>().setTab(tab));
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Body extends StatelessWidget {
  const _Body();

  /// İptal tek girişten (proje kararı 0014, site Başvurularım ile aynı): önce ön izleme okunur. İade edilmemiş ödeme
  /// varsa (`onayGerekir`) iptal talebi penceresi açılır (açıklama + isteğe bağlı belge); yoksa olağan son onay.
  Future<void> _cancel(BuildContext context, ApplicationsViewModel vm, Application app) async {
    final preview = await vm.cancelPreview(app.id);
    if (!context.mounted) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    if (preview?.needsApproval ?? app.cancelNeedsApproval) {
      if (preview != null && !preview.canRequest) {
        _snack(messenger, preview.pendingRequest != null ? l.kyiReqAlreadyPending : (preview.blockerMessage ?? l.kytCancelBlockedTitle));
        await vm.load();
        return;
      }
      final input = await AppSheet.show<CancelRequestInput>(
        context,
        builder: (ctx) => CancelRequestSheet(preview: preview, fallbackTitle: app.title),
      );
      if (input == null || !context.mounted) return;
      final doc = input.document;
      final error = await vm.requestCancel(app, note: input.note, document: doc == null ? null : (path: doc.path, name: doc.name));
      _snack(messenger, error == null ? l.kyiReqSent : errorMessageFor(l, error));
      return;
    }
    final ok = await AppSheet.show<bool>(
      context,
      builder: (ctx) => preview == null ? _CancelConfirm(title: app.title) : CancelPreviewSheet(preview: preview, fallbackTitle: app.title),
    );
    if (ok != true || !context.mounted) return;
    final error = await vm.cancel(app.id);
    _snack(messenger, error == null ? l.svcCancelDone : errorMessageFor(l, error));
  }

  /// Bekleyen iptal talebini geri çeker (onay sorulur); kayıt değişmez.
  Future<void> _withdraw(BuildContext context, ApplicationsViewModel vm, Application app) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await AppSheet.show<bool>(context, builder: (ctx) => _WithdrawConfirm(title: app.title));
    if (ok != true || !context.mounted) return;
    final error = await vm.withdrawCancelRequest(app.id);
    _snack(messenger, error == null ? l.kyiReqWithdrawn : errorMessageFor(l, error));
  }

  static void _snack(ScaffoldMessengerState messenger, String text) {
    if (!messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Teklif: kabul doğrudan, ret onay ister (bekleme listesinden çıkılır, yer sıradakine geçer).
  Future<void> _respond(BuildContext context, ApplicationsViewModel vm, WaitlistOffer offer, {required bool accept}) async {
    if (!accept) {
      final ok = await AppSheet.show<bool>(context, builder: (ctx) => _OfferRejectConfirm(title: offer.title));
      if (ok != true || !context.mounted) return;
    }
    final error = await vm.respondOffer(offer, accept: accept);
    if (!context.mounted) return;
    final l = context.l10n;
    final text = error != null ? errorMessageOf(context, error) : (accept ? l.svcOfferAccepted : l.svcOfferRejected);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _pay(BuildContext context, ApplicationsViewModel vm, Application app) async {
    final attempt = await vm.pay(app.id, title: app.title);
    // Ödemeden çıkıldıysa kayıt listede "ödeme bekliyor" olarak durur; ileti gerekmez.
    if (attempt == null || attempt.kind == PaymentOutcome.cancelled || !context.mounted) return;
    final l = context.l10n;
    final text = switch (attempt.kind) {
      PaymentOutcome.success => l.svcPaySuccess,
      PaymentOutcome.pending => l.svcPayPending,
      PaymentOutcome.failed || PaymentOutcome.cancelled =>
        attempt.message ?? (attempt.error == null ? l.svcPayFailed : errorMessageOf(context, attempt.error!)),
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _toggleTicket(BuildContext context, ApplicationsViewModel vm, Application app) async {
    final error = await vm.toggleTicket(app.id);
    if (error == null || !context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(errorMessageOf(context, error))));
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ApplicationsViewModel>();
    final p = context.palette;
    final l = context.l10n;
    final active = vm.tab == ApplicationsTab.active;
    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.svcAppsTitle),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            child: SegmentedTabs(
              labels: [l.svcAppsTabActive('${vm.activeCount}'), l.svcAppsTabPast],
              index: vm.tab.index,
              onChanged: (i) => vm.setTab(ApplicationsTab.values[i]),
            ),
          ),
          Expanded(
            child: ViewStateBuilder<List<Application>>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const _Skeleton(),
              empty: (_) => Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.tabBarHeight),
                child: EmptyState(
                  title: active ? l.svcAppsEmptyActiveTitle : l.svcAppsEmptyPastTitle,
                  message: active ? l.svcAppsEmptyActiveMessage : l.svcAppsEmptyPastMessage,
                  ctaLabel: active ? l.svcBrowsePools : null,
                  onCta: active ? () => context.go(Routes.pools) : null,
                ),
              ),
              builder: (context, _, {required offline}) => RefreshIndicator(
                onRefresh: vm.load,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 24 + AppSpacing.tabBarHeight + MediaQuery.paddingOf(context).bottom),
                  children: [
                    if (offline) const OfflineBanner(margin: EdgeInsets.only(bottom: 12)),
                    if (vm.offers.isNotEmpty) ...[
                      Semantics(
                        header: true,
                        child: Text(
                          l.svcOfferSection.toUpperCase(),
                          style: AppTypography.body(13, weight: FontWeight.w900, color: p.mut).copyWith(letterSpacing: .6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final o in vm.offers) ...[
                        WaitlistOfferCard(
                          offer: o,
                          now: vm.now(),
                          busy: vm.isBusy(o.id),
                          onAccept: () => _respond(context, vm, o, accept: true),
                          onReject: () => _respond(context, vm, o, accept: false),
                        ),
                        const SizedBox(height: 14),
                      ],
                    ],
                    for (final a in vm.visible) ...[
                      ApplicationCard(
                        app: a,
                        vm: vm,
                        onCancel: () => _cancel(context, vm, a),
                        onWithdrawRequest: () => _withdraw(context, vm, a),
                        onPay: () => _pay(context, vm, a),
                        onToggleTicket: () => _toggleTicket(context, vm, a),
                      ),
                      const SizedBox(height: 14),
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
}

class _OfferRejectConfirm extends StatelessWidget {
  const _OfferRejectConfirm({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l.svcOfferRejectTitle, style: AppTypography.display(24, color: p.ink))),
        const SizedBox(height: 10),
        Text(l.svcOfferRejectBody(title), style: AppTypography.body(15, color: p.mut, height: 1.4)),
        const SizedBox(height: 20),
        AppButton(label: l.svcOfferRejectYes, onPressed: () => Navigator.of(context).pop(true)),
        const SizedBox(height: 8),
        AppButton.text(label: l.svcCancelKeep, onPressed: () => Navigator.of(context).pop(false)),
      ],
    );
  }
}

class _CancelConfirm extends StatelessWidget {
  const _CancelConfirm({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l.svcCancelConfirmTitle, style: AppTypography.display(24, color: p.ink))),
        const SizedBox(height: 10),
        Text(l.svcCancelConfirmBody(title), style: AppTypography.body(15, color: p.mut, height: 1.4)),
        const SizedBox(height: 20),
        AppButton(label: l.svcCancelConfirmYes, onPressed: () => Navigator.of(context).pop(true)),
        const SizedBox(height: 8),
        AppButton.text(label: l.svcCancelKeep, onPressed: () => Navigator.of(context).pop(false)),
      ],
    );
  }
}

class _WithdrawConfirm extends StatelessWidget {
  const _WithdrawConfirm({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(l.kyiReqWithdraw, style: AppTypography.display(24, color: p.ink))),
        const SizedBox(height: 10),
        Text(l.kyiReqWithdrawBody(title), style: AppTypography.body(15, color: p.mut, height: 1.4)),
        const SizedBox(height: 20),
        AppButton(label: l.kyiReqWithdraw, onPressed: () => Navigator.of(context).pop(true)),
        const SizedBox(height: 8),
        AppButton.text(label: l.svcCancelKeep, onPressed: () => Navigator.of(context).pop(false)),
      ],
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => Shimmer(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          children: [for (var i = 0; i < 3; i++) const Padding(padding: EdgeInsets.only(bottom: 14), child: SkeletonBox(height: 150, radius: 24))],
        ),
      );
}
