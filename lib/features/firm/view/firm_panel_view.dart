import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/base/base_view.dart';
import '../../../core/di/locator.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/firm/firm.dart';
import '../../../data/repositories/firm_repository.dart';
import '../../../l10n/l10n.dart';
import '../view_model/firm_legacy_code_view_model.dart';
import '../view_model/firm_panel_view_model.dart';
import '../widgets/firm_legacy_code_card.dart';
import '../widgets/firm_panel_widgets.dart';

/// Firma paneli (`/firma`, canlı `firma/*`): iş ortağı yetkilisi kasada fırsatın dönen QR'ını gösterir, günün
/// kullanımlarını izler, eski kodları doğrular. Yetkili değilse davet bilgisi.
class FirmPanelView extends StatelessWidget {
  const FirmPanelView({super.key, this.firmId});

  /// Açılacak firma (davet kabulünden); yoksa ilk firma.
  final String? firmId;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => FirmPanelViewModel(sl<FirmRepository>(), initialFirmId: firmId)..load(),
    child: const _Body(),
  );
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> with WidgetsBindingObserver {
  late final FirmPanelViewModel _vm = context.read<FirmPanelViewModel>();
  bool _resumed = true;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Üstte QR (ya da davet) ekranı açıkken yönlendirici bu sayfayı TickerMode(false) ile sarar: yoklama durur.
    _visible = TickerMode.of(context);
    _vm.setActive(_visible && _resumed);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    _resumed = s == AppLifecycleState.resumed;
    _vm.setActive(_visible && _resumed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vm.setActive(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<FirmPanelViewModel>();
    final l = context.l10n;
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        children: [
          AppBackHeader(title: l.frmPanelTitle),
          Expanded(
            child: ViewStateBuilder<FirmPanel>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) => const Padding(
                padding: EdgeInsets.all(20),
                child: Column(children: [SkeletonBox(height: 88), SizedBox(height: 16), SkeletonBox(height: 140)]),
              ),
              empty: (_) => EmptyState(
                title: l.frmNotMemberTitle,
                message: l.frmNotMemberMessage,
                ctaLabel: l.frmInviteEnter,
                onCta: () => context.push(Routes.firmInvite),
              ),
              builder: (context, panel, {required offline}) => _Content(panel: panel, offline: offline),
            ),
          ),
        ],
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.panel, required this.offline});

  final FirmPanel panel;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final vm = context.read<FirmPanelViewModel>();
    final firms = context.select<FirmPanelViewModel, List<FirmSummary>>((v) => v.firms);
    final usages = context.select<FirmPanelViewModel, List<FirmUsage>?>((v) => v.usages);
    final usagesFailed = context.select<FirmPanelViewModel, bool>((v) => v.usagesFailed);
    final paused = context.select<FirmPanelViewModel, bool>((v) => v.paused);
    final p = context.palette;
    final l = context.l10n;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final firm = panel.firm;
    return RefreshIndicator(
      onRefresh: vm.refresh,
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, 12, 20, bottom + 24),
        children: [
          if (offline) const OfflineBanner(margin: EdgeInsets.only(bottom: 12)),
          if (firms.length > 1) ...[
            PillRow(
              padding: EdgeInsets.zero,
              children: [
                for (final f in firms)
                  FilterPill(label: f.name, selected: f.id == firm.id, onTap: () => vm.selectFirm(f.id)),
              ],
            ),
            const SizedBox(height: 12),
          ],
          FirmHeader(firm: firm),
          FirmSectionTitle(l.frmOffersTitle),
          if (panel.offers.isEmpty)
            Text(l.frmOffersEmpty, style: AppTypography.body(14, weight: FontWeight.w600, color: p.mut))
          else
            for (final o in panel.offers)
              FirmOfferCard(
                offer: o,
                onShowQr: () => context.push(Routes.firmQr(firm.id, o.id), extra: o.title),
              ),
          // Liste 5 sn'de bir kendiliğinden yenilenir: yanında durdur / sürdür düğmesi (WCAG 2.2.2).
          Row(
            children: [
              Expanded(child: FirmSectionTitle(l.frmUsagesTitle)),
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: AppIconButton(
                  icon: paused ? AppIcons.play : AppIcons.pause,
                  semanticLabel: l.a11yProfileFirmAutoRefresh,
                  toggled: !paused,
                  color: p.teal,
                  onPressed: () => vm.setPaused(!paused),
                ),
              ),
            ],
          ),
          if (paused)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 4, bottom: 8),
              child: Text(l.a11yProfileFirmPaused, style: AppTypography.body(13, weight: FontWeight.w600, color: p.mut)),
            ),
          if (usagesFailed && usages == null)
            Semantics(
              liveRegion: true,
              child: Text(l.frmUsagesError, style: AppTypography.body(14, weight: FontWeight.w700, color: p.errorText)),
            )
          else if (usages == null)
            const SkeletonBox(height: 56)
          else if (usages.isEmpty)
            Text(l.frmUsagesEmpty, style: AppTypography.body(14, weight: FontWeight.w600, color: p.mut))
          else
            for (final u in usages) FirmUsageRow(key: ValueKey(u.requestId), usage: u),
          if (panel.legacyCodes) ...[
            FirmSectionTitle(l.frmLegacyTitle),
            ChangeNotifierProvider(
              key: ValueKey(firm.id),
              create: (_) => FirmLegacyCodeViewModel(sl<FirmRepository>(), firmId: firm.id, onUsed: vm.loadUsages),
              child: FirmLegacyCodeCard(offers: panel.offers),
            ),
          ],
          const SizedBox(height: 16),
          AppButton.text(label: l.frmInviteEnter, onPressed: () => context.push(Routes.firmInvite)),
        ],
      ),
    );
  }
}
