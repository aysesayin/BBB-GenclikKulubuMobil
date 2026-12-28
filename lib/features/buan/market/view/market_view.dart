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
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_reward.dart';
import '../../../../data/repositories/buan_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../points/buan_pending_notice.dart';
import '../../points/buan_points_builder.dart';
import '../../widgets/buan_icons.dart';
import '../../widgets/buan_skeleton.dart';
import '../view_model/gift_goal_store.dart';
import '../view_model/market_view_model.dart';
import '../widgets/gift_look.dart';
import '../widgets/market_goal_card.dart';
import '../widgets/reward_card.dart';

/// E2 · BUAN Pazar (A tasarımı, 18 Ara 2026): hedef kartı, kategori süzgeci (birden çok kategori varsa), fiyat basamakları.
/// Teslim türü (Elden teslim · Kargo) süzgeci 28 Ara 2026'da kaldırıldı.
class MarketView extends StatelessWidget {
  const MarketView({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => MarketViewModel(sl<BuanRepository>(), goals: sl<GiftGoalStore>())..load(),
    child: const _Body(),
  );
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

  static void _open(BuildContext context, BuanReward r) => context.push(Routes.reward(r.id));

  Future<void> _changeGoal(BuildContext context) async {
    final vm = context.read<MarketViewModel>();
    final l = context.l10n;
    final id = await pickGiftGoal(context, vm.goalChoices, vm.goal?.id);
    if (id == null || !context.mounted) return;
    await vm.setGoal(id);
    final goal = vm.goal;
    if (context.mounted && goal != null) context.announce(l.buanGoalSetDone(goal.title));
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MarketViewModel>();
    final bands = vm.bands;
    final goal = vm.goal;
    final bottom = AppSpacing.tabBarHeight + MediaQuery.paddingOf(context).bottom;
    return _FilterAnnouncer(
      filter: vm.categoryId,
      count: vm.visibleItems.length,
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
            // Canlıda bakiye okunmadan "0 / 20.000" yazılmaz.
            if (goal != null && (!ApiConfig.isLive || vm.hasBalance))
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: MarketGoalCard(
                  reward: goal,
                  balance: vm.balance,
                  daysToGoal: vm.daysToGoal,
                  onOpen: () => _open(context, goal),
                  onChange: vm.goalChoices.length > 1 ? () => _changeGoal(context) : null,
                  onEarn: () => context.go(Routes.buan),
                ),
              ),
            const _Filters(),
            if (bands.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: EmptyState(
                  title: context.l10n.buanMarketEmptyTitle,
                  message: context.l10n.buanMarketEmptyMessage,
                  ctaLabel: context.l10n.buanMarketEmptyCta,
                  onCta: vm.clearFilters,
                ),
              )
            else
              for (final band in bands) _BandSection(band: band, balance: vm.balance, onOpen: (r) => _open(context, r)),
            // Canlı: alınan hediyeler (talepler) Bursa Hesabı'nda; listenin sonunda.
            if (ApiConfig.isLive)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                child: AppButton.outline(label: context.l10n.buanMyGifts, icon: BuanIcons.bag, onPressed: () => context.push(Routes.myGifts)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Kategori çipleri; birden az kategori varsa satır yok (canlıda hediyelerin kategorisi boş, çip çıkmaz).
class _Filters extends StatelessWidget {
  const _Filters();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MarketViewModel>();
    final l = context.l10n;
    if (vm.categories.length < 2) return const SizedBox(height: 4);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Semantics(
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
    );
  }
}

/// Fiyat basamağı: başlık ("İlk hedefler", "20 bin–80 bin · 5 hediye") ve yatay kart şeridi; Kolay Modda tek sütun.
class _BandSection extends StatelessWidget {
  const _BandSection({required this.band, required this.balance, required this.onOpen});

  final MarketBand band;
  final int balance;
  final ValueChanged<BuanReward> onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final title = switch (band.kind) {
      MarketBandKind.first => l.buanMarketBandFirst,
      MarketBandKind.middle => l.buanMarketBandMiddle,
      MarketBandKind.big => l.buanMarketBandBig,
      MarketBandKind.all => l.buanMarketBandAll,
    };
    final count = band.items.length;
    final sub = band.minPrice == band.maxPrice
        ? l.buanMarketBandSingle(giftCompact(l, band.minPrice), count)
        : l.buanMarketBandRange(giftCompact(l, band.minPrice), giftCompact(l, band.maxPrice), count);
    final easy = context.easyMode;
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, style: AppTypography.display(21, height: 1.1, color: p.ink)),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    sub,
                    textAlign: TextAlign.end,
                    style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut),
                  ),
                ),
              ],
            ),
          ),
          if (easy)
            // Kolay Mod: tek sütun, büyük kartlar; büyük yazıda içerik kesilmesin diye karta göre uzar.
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Column(
                children: [
                  for (final r in band.items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 230),
                        child: IntrinsicHeight(
                          child: RewardCard(reward: r, balance: balance, large: true, onTap: () => onOpen(r)),
                        ),
                      ),
                    ),
                ],
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < band.items.length; i++) ...[
                      if (i > 0) const SizedBox(width: 12),
                      SizedBox(
                        width: 156,
                        child: RewardCard(reward: band.items[i], balance: balance, onTap: () => onOpen(band.items[i])),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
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
