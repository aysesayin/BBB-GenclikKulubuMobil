import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/session/child_access_controller.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/services/application.dart';
import '../../../../data/models/services/registration_summary.dart';
import '../../../../data/repositories/application_repository.dart';
import '../../../../data/repositories/invoice_repository.dart';
import '../../../../data/services/cart_payment_launcher.dart';
import '../../../../l10n/l10n.dart';
import '../../../events/widgets/payment_notice.dart';
import '../../sports_school/widgets/sports_filter.dart' show SportsPickerField;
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
        // Çocuk oturumu: salt okunur liste (işlemler veliye ait).
        create: (ctx) => ApplicationsViewModel(
          sl<ApplicationRepository>(),
          payment: sl<PaymentLauncher>(),
          invoices: sl.isRegistered<InvoiceRepository>() ? sl<InvoiceRepository>() : null,
          initialTab: initialTab,
          readOnly: ChildAccessScope.read(ctx).isChild,
        )..load(),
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
    // Derleme sırasında bildirim (ve yükleme) başlamasın: bir sonraki karede. Bağlantı yeni bir olay bildirir (ör.
    // iptal onaylandı): sekme değişir, liste de tazelenir.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final vm = context.read<ApplicationsViewModel>()..setTab(tab);
      unawaited(vm.load());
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
    // Ödeme ekranının üstünde kaydın ayrıntısı (tesis · tarih · saat · kişi).
    final summary = RegistrationSummary(title: app.title, details: app.subtitle, forChild: app.forChild);
    final attempt = await vm.pay(app.id, title: app.title, summary: summary, programId: app.sourceId);
    // Ödemeden çıkıldıysa kayıt listede "ödeme bekliyor" olarak durur; ileti gerekmez.
    if (attempt == null || attempt.kind == PaymentOutcome.cancelled || !context.mounted) return;
    final l = context.l10n;
    if (attempt.kind == PaymentOutcome.success) {
      PaymentNotice.show(context, tone: PaymentNoticeTone.success, title: l.svcPayDoneTitle, body: l.svcPaySuccess);
      return;
    }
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
    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(title: l.svcAppsTitle),
          _Tabs(vm: vm),
          if (vm.showCategoryFilter || vm.showPersonFilter) _Filters(vm: vm),
          Expanded(
            child: ViewStateBuilder<List<Application>>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const _Skeleton(),
              empty: (_) => _Empty(tab: vm.tab),
              builder: (context, _, {required offline}) {
                final visible = vm.visible;
                final offers = vm.offers;
                if (visible.isEmpty && offers.isEmpty && !offline) return _Empty(tab: vm.tab);
                return RefreshIndicator(
                  onRefresh: vm.load,
                  child: ListView(
                    // Her sekme listenin başından açılır (öteki sekmede aşağı kaydırılmışken boş görünmesin).
                    key: ValueKey(vm.tab),
                    padding: EdgeInsets.fromLTRB(20, 16, 20, 24 + AppSpacing.tabBarHeight + MediaQuery.paddingOf(context).bottom),
                    children: [
                      if (offline) const OfflineBanner(margin: EdgeInsets.only(bottom: 12)),
                      if (vm.readOnly) ...[
                        Text(l.childApplicationsReadOnly, style: AppTypography.body(13, color: p.mut, height: 1.4)),
                        const SizedBox(height: 12),
                      ],
                      if (offers.isNotEmpty && !vm.readOnly) ...[
                        Semantics(
                          header: true,
                          child: Text(
                            l.svcOfferSection.toUpperCase(),
                            style: AppTypography.body(13, weight: FontWeight.w900, color: p.mut).copyWith(letterSpacing: .6),
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final o in offers) ...[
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
                      if (visible.isEmpty)
                        _EmptyNote(tab: vm.tab)
                      else
                        for (final a in visible) ...[
                          // Sekme değişince kartın sayaç durumu başka kayda geçmesin.
                          ApplicationCard(
                            key: ValueKey(a.id),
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
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Site gibi sekmeler, sayılı ("Devam eden · 3"); yatay kayar, seçili sekme görünür alana kaydırılır (ör. bildirim
/// İptal ve iadeler'i açınca).
class _Tabs extends StatefulWidget {
  const _Tabs({required this.vm});

  final ApplicationsViewModel vm;

  @override
  State<_Tabs> createState() => _TabsState();
}

class _TabsState extends State<_Tabs> {
  final _keys = {for (final t in ApplicationsTab.values) t: GlobalKey()};
  late ApplicationsTab _shown = widget.vm.tab;

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(_Tabs old) {
    super.didUpdateWidget(old);
    if (widget.vm.tab != _shown) {
      _shown = widget.vm.tab;
      _reveal();
    }
  }

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final target = _keys[_shown]?.currentContext;
    if (mounted && target != null && target.mounted) {
      unawaited(Scrollable.ensureVisible(target, alignment: .5, duration: AppDurations.fast));
    }
  });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final vm = widget.vm;
    final counts = vm.counts;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: l.basvuruTabsLabel,
      child: PillRow(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
        children: [
          for (final t in vm.tabs)
            FilterPill(
              key: _keys[t],
              label: l.basvuruTabCount(_tabLabel(l, t), counts[t] ?? 0),
              selected: vm.tab == t,
              onTap: () => vm.setTab(t),
            ),
        ],
      ),
    );
  }

  static String _tabLabel(AppLocalizations l, ApplicationsTab t) => switch (t) {
    ApplicationsTab.active => l.basvuruTabActive,
    ApplicationsTab.reserve => l.basvuruTabReserve,
    ApplicationsTab.past => l.basvuruTabPast,
    ApplicationsTab.incomplete => l.basvuruTabIncomplete,
    ApplicationsTab.cancelRefund => l.basvuruTabCancelRefund,
  };
}

/// Site gibi hizmet türü ve kişi süzgeci: yalnız en az iki hizmet türü / çocuk adına kayıt varsa. Dokununca alt sayfa.
class _Filters extends StatelessWidget {
  const _Filters({required this.vm});

  final ApplicationsViewModel vm;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final service = !vm.showCategoryFilter
        ? null
        : SportsPickerField(
            field: l.basvuruFilterService,
            caption: l.basvuruFilterService,
            value: vm.category ?? l.basvuruFilterAllServices,
            onTap: () async {
              final picked = await _pick<String>(context, l.basvuruFilterService, vm.category ?? '', [
                ('', l.basvuruFilterAllServices),
                for (final c in vm.categories) (c, c),
              ]);
              if (picked != null) vm.setCategory(picked.isEmpty ? null : picked);
            },
          );
    final person = !vm.showPersonFilter
        ? null
        : SportsPickerField(
            field: l.basvuruFilterPerson,
            caption: l.basvuruFilterPerson,
            value: _personLabel(l, vm.person),
            onTap: () async {
              final picked = await _pick<ApplicationsPerson>(context, l.basvuruFilterPerson, vm.person, [
                for (final p in ApplicationsPerson.values) (p, _personLabel(l, p)),
              ]);
              if (picked != null) vm.setPerson(picked);
            },
          );
    final fields = [?service, ?person];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: context.easyMode || fields.length == 1
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < fields.length; i++) ...[if (i > 0) const SizedBox(height: 8), fields[i]],
              ],
            )
          : Row(
              children: [
                Expanded(flex: 3, child: fields[0]),
                const SizedBox(width: 8),
                Expanded(flex: 2, child: fields[1]),
              ],
            ),
    );
  }

  static String _personLabel(AppLocalizations l, ApplicationsPerson p) => switch (p) {
    ApplicationsPerson.all => l.basvuruFilterEveryone,
    ApplicationsPerson.me => l.basvuruFilterMe,
    ApplicationsPerson.children => l.basvuruFilterChildren,
  };

  /// Seçenekler alt sayfada çip olarak; seçilen değer döner, kapatılırsa null.
  static Future<T?> _pick<T extends Object>(BuildContext context, String title, T selected, List<(T, String)> options) => AppSheet.show<T>(
    context,
    builder: (ctx) {
      final easy = ctx.easyMode;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(title, style: AppTypography.display(24, color: ctx.palette.ink))),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (value, label) in options)
                FilterPill(
                  label: label,
                  selected: value == selected,
                  onTap: () => Navigator.of(ctx).pop(value),
                  height: easy ? 44 : 40,
                  fontSize: easy ? 15 : 14,
                ),
            ],
          ),
        ],
      );
    },
  );
}

String _emptyTitle(AppLocalizations l, ApplicationsTab tab) => switch (tab) {
  ApplicationsTab.active => l.basvuruEmptyActive,
  ApplicationsTab.reserve => l.basvuruEmptyReserve,
  ApplicationsTab.past => l.basvuruEmptyPast,
  ApplicationsTab.incomplete => l.basvuruEmptyIncomplete,
  ApplicationsTab.cancelRefund => l.basvuruEmptyCancelRefund,
};

String _emptyMessage(AppLocalizations l, ApplicationsTab tab) => switch (tab) {
  ApplicationsTab.cancelRefund => l.basvuruEmptyCancelRefundMessage,
  ApplicationsTab.incomplete => l.basvuruEmptyIncompleteMessage,
  _ => l.basvuruEmptyMessage,
};

/// Sekmede kayıt yok (site gibi: sekmeye göre başlık, "Havuzlara göz at").
class _Empty extends StatelessWidget {
  const _Empty({required this.tab});

  final ApplicationsTab tab;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.tabBarHeight),
      child: EmptyState(
        title: _emptyTitle(l, tab),
        message: _emptyMessage(l, tab),
        ctaLabel: l.svcBrowsePools,
        onCta: () => context.go(Routes.pools),
      ),
    );
  }
}

/// Sekmede kayıt yok ama üstte yer teklifi var: maskotsuz kısa not.
class _EmptyNote extends StatelessWidget {
  const _EmptyNote({required this.tab});

  final ApplicationsTab tab;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_emptyTitle(l, tab), style: AppTypography.body(16, weight: FontWeight.w900, color: p.ink)),
          const SizedBox(height: 4),
          Text(_emptyMessage(l, tab), style: AppTypography.body(14, color: p.mut, height: 1.4)),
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
