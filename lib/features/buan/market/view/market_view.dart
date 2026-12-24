import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_reward.dart';
import '../../../../data/repositories/buan_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../points/buan_pending_notice.dart';
import '../../points/buan_points_builder.dart';
import '../../widgets/buan_icons.dart';
import '../../widgets/buan_skeleton.dart';
import '../view_model/market_view_model.dart';
import '../widgets/market_hero.dart';
import '../widgets/reward_card.dart';

/// E2 · BUAN Pazar.
class MarketView extends StatelessWidget {
  const MarketView({super.key});

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider(create: (_) => MarketViewModel(sl<BuanRepository>())..load(), child: const _Body());
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MarketViewModel>();
    final l = context.l10n;
    // Hediye pazarı kapalıysa sayfa açık durmaz ("Yakında" yok).
    return LeaveWhenUnavailable(
      unavailable: vm.soon,
      fallback: Routes.buan,
      child: Scaffold(
        backgroundColor: context.palette.bg,
        body: Column(
          children: [
            AppBackHeader(
              title: l.buanMarketTitle,
              titleSize: 28,
              trailing: [
                // Canlıda hediye bakiyesi okunmadan "0" gösterilmez.
                if (!ApiConfig.isLive || vm.hasBalance) BuanBalanceChip(balance: vm.balance),
              ],
            ),
            Expanded(
              child: ViewStateBuilder<BuanMarket>(
                state: vm.state,
                onRetry: vm.load,
                skeleton: (_) => const _MarketSkeleton(),
                builder: (context, _, {required offline}) => _Content(offline: offline),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MarketSkeleton extends StatelessWidget {
  const _MarketSkeleton();

  @override
  Widget build(BuildContext context) =>
      MediaQuery.removePadding(context: context, removeTop: true, child: const BuanSkeleton(rows: 4, rowHeight: 200, grid: true));
}

class _Content extends StatelessWidget {
  const _Content({required this.offline});

  final bool offline;

  void _open(BuildContext context, BuanReward r) => context.push(Routes.reward(r.id));

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MarketViewModel>();
    final l = context.l10n;
    final featured = vm.featured;
    final items = vm.visibleItems;
    final bottom = AppSpacing.tabBarHeight + MediaQuery.paddingOf(context).bottom;
    final easy = context.easyMode;
    return _FilterAnnouncer(
      filter: (vm.categoryId, vm.affordableOnly),
      count: items.length,
      child: RefreshIndicator(
        onRefresh: vm.refresh,
        child: ListView(
          padding: EdgeInsets.only(bottom: bottom + 24),
          children: [
            // Hesaba henüz yüklenmemiş puan harcanamaz: bakiyenin neden eksik göründüğü burada da yazar. Listeyle
            // kayar; sabit başlık altında dursa büyük yazıda ekrana sığmaz.
            BuanPointsBuilder(
              builder: (context, points) => BuanPendingNotice(
                amount: points.pending,
                items: points.items,
                onTap: () => context.push(Routes.points),
                margin: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              ),
            ),
            if (offline) const OfflineBanner(margin: EdgeInsets.fromLTRB(20, 12, 20, 0)),
            if (featured != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: MarketHero(reward: featured, onTap: () => _open(context, featured)),
              ),
            const SizedBox(height: 16),
            Semantics(
              container: true,
              label: l.buanMarketCategories,
              child: PillRow(
                children: [
                  FilterPill(label: l.commonAll, selected: vm.categoryId == null, onTap: () => vm.selectCategory(null)),
                  for (final c in vm.categories)
                    FilterPill(label: c.label, selected: vm.categoryId == c.id, onTap: () => vm.selectCategory(c.id)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: _AffordableSwitch(value: vm.affordableOnly, onChanged: vm.setAffordableOnly),
            ),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: EmptyState(
                  title: l.buanMarketEmptyTitle,
                  message: l.buanMarketEmptyMessage,
                  ctaLabel: l.buanMarketEmptyCta,
                  onCta: vm.clearFilters,
                ),
              )
            else if (easy)
              // Kolay Mod: tek sütun, büyük kartlar.
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Column(
                  children: [
                    for (final r in items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        // En az 230; büyük yazıda başlık, fiyat ve stok notu kesilmesin diye içeriğe göre uzar.
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 230),
                          child: IntrinsicHeight(child: _card(context, vm, r)),
                        ),
                      ),
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Column(
                  children: [
                    for (var i = 0; i < items.length; i += 2)
                      Padding(
                        padding: EdgeInsets.only(bottom: i + 2 < items.length ? 12 : 0),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: _card(context, vm, items[i])),
                              const SizedBox(width: 12),
                              Expanded(child: i + 1 < items.length ? _card(context, vm, items[i + 1]) : const SizedBox.shrink()),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            // Canlı: alınan hediyeler (talepler) Bursa Hesabı'nda. Giriş tasarımın üst yerleşimini (başlık, büyük ödül,
            // filtreler, ızgara) bozmasın diye listenin sonunda; başlıkta 360 px'te yer yok.
            if (ApiConfig.isLive)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: AppButton.outline(label: l.buanMyGifts, icon: BuanIcons.bag, onPressed: () => context.push(Routes.myGifts)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _card(BuildContext context, MarketViewModel vm, BuanReward r) =>
      RewardCard(reward: r, affordable: vm.canAfford(r), missing: (r.price - vm.balance).clamp(0, r.price), onTap: () => _open(context, r));
}

/// Süzgeç değişince sonuç sayısı ekran okuyucuya söylenir; boş kalırsa boş durum başlığı (WCAG 4.1.3).
class _FilterAnnouncer extends StatefulWidget {
  const _FilterAnnouncer({required this.filter, required this.count, required this.child});

  final Object? filter;
  final int count;
  final Widget child;

  @override
  State<_FilterAnnouncer> createState() => _FilterAnnouncerState();
}

class _FilterAnnouncerState extends State<_FilterAnnouncer> {
  @override
  void didUpdateWidget(_FilterAnnouncer old) {
    super.didUpdateWidget(old);
    if (old.filter == widget.filter) return;
    final l = context.l10n;
    final message = widget.count == 0 ? l.buanMarketEmptyTitle : l.a11yBuanMarketCount(widget.count);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.announce(message);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _AffordableSwitch extends StatelessWidget {
  const _AffordableSwitch({required this.value, required this.onChanged});

  final bool value;

  /// null → kapalı: anahtar çizilir ama değiştirilemez.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final change = onChanged;
    final toggle = change == null
        ? null
        : () {
            Haptics.selection();
            change(!value);
          };

    // Titreşim [toggle]'da: satıra da anahtara da dokununca aynı.
    return MergeSemantics(
      child: Pressable(
        onTap: toggle,
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: DecoratedBox(
          decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.md)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  AppIcon(AppIcons.filter, size: 20, color: p.teal, strokeWidth: 2.4),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.l10n.buanMarketAffordable,
                      style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink),
                    ),
                  ),
                  Switch(
                    value: value,
                    onChanged: toggle == null ? null : (_) => toggle(),
                    activeTrackColor: p.teal,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
