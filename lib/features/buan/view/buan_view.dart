import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/base/base_view.dart';
import '../../../core/content/slider_paths.dart';
import '../../../core/di/locator.dart';
import '../../../core/router/routes.dart';
import '../../../core/session/child_access_controller.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/repositories/buan_repository.dart';
import '../../../l10n/l10n.dart';
import '../../content/widgets/page_top_slider.dart';
import '../../content/widgets/popup_host.dart';
import '../market/widgets/gift_market_entry.dart';
import '../points/buan_pending_notice.dart';
import '../points/buan_points_store.dart';
import '../view_model/buan_view_model.dart';
import '../widgets/buan_hero.dart';
import '../widgets/buan_skeleton.dart';
import '../widgets/buan_tabs_header.dart';
import '../widgets/streak_strip.dart';
import '../widgets/task_card.dart';
import 'buan_easy_body.dart';

/// E1 · BUAN ana ekranı + Kazan sekmesi.
class BuanView extends StatelessWidget {
  const BuanView({super.key});

  @override
  Widget build(BuildContext context) {
    // Sekme kabukta canlı kalır: giriş / çıkışta ekran baştan yüklenir (misafirde puan, seviye ve seri yok).
    final guest = isBuanGuest(context);
    return ChangeNotifierProvider(
      key: ValueKey(guest),
      create: (_) => BuanViewModel(sl<BuanRepository>(), points: BuanPointsStore.shared)..load(),
      child: const PopupHost(screen: 'buan', child: _Body()),
    );
  }
}

/// Misafir mi? (Oturum sağlayıcısı yoksa üye sayılır.) Misafirde puan yerine giriş çağrısı, "Geçmiş" yok.
bool isBuanGuest(BuildContext context) => context.select<SessionController?, bool>((s) => s?.isGuest ?? false);

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<BuanViewModel>();
    final l = context.l10n;
    final easy = context.easyMode;
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: ViewStateBuilder<BuanHomeData>(
        state: vm.state,
        onRetry: vm.load,
        skeleton: (_) => const BuanSkeleton(heroHeight: 250, rows: 6),
        empty: (_) => EmptyState(title: l.buanEarnEmptyTitle, message: l.buanEarnEmptyMessage),
        builder: (context, data, {required offline}) => easy
            ? BuanEasyBody(data: data, balance: vm.balance, offline: offline)
            : _Content(data: data, balance: vm.balance, offline: offline),
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.data, required this.balance, required this.offline});

  final BuanHomeData data;
  final int? balance;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final vm = context.read<BuanViewModel>();
    // Yalnız kenar boşlukları dinlenir: sekme gizliyken de ağaçta durur, klavye açılırken her karede yeniden kurulmasın.
    final padding = MediaQuery.paddingOf(context);
    final bottom = AppSpacing.tabBarHeight + padding.bottom;
    final l = context.l10n;
    final access = ChildAccessScope.of(context); // çocukta davet ve anket görevleri yok
    final st = data.streak;
    return RefreshIndicator(
      onRefresh: vm.refresh,
      edgeOffset: padding.top,
      child: CustomScrollView(
        slivers: [
          // Tasarım E · BUAN: hero (puan + seviye) → seri kartı → Kazan / Pazar / Lig / Rozet → görev bölümleri.
          SliverToBoxAdapter(
            child: BuanHero(
              balance: balance,
              level: data.level,
              guest: isBuanGuest(context),
              onHistory: () => context.push(Routes.history),
              summary: vm.summary,
              summaryFailed: vm.summaryFailed,
              onRetrySummary: vm.retrySummary,
            ),
          ),
          const SliverToBoxAdapter(child: PageTopSlider(SliderPaths.buan)),
          // Kazanılmış ama hesaba henüz yüklenmemiş puan: üstteki sayı eksik görünebilir.
          if (!isBuanGuest(context) && vm.pendingPoints > 0)
            SliverToBoxAdapter(
              child: BuanPendingNotice(
                amount: vm.pendingPoints,
                items: vm.pendingItems,
                onTap: () => context.push(Routes.points),
                margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              ),
            ),
          if (offline) const SliverToBoxAdapter(child: OfflineBanner(margin: EdgeInsets.fromLTRB(20, 12, 20, 0))),
          if (st != null)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              sliver: SliverToBoxAdapter(child: StreakStrip(streak: st)),
            ),
          // Kazan / Pazar / Lig / Rozet. Pazar sekmesi yalnız hediye pazarı açıkken.
          if (data.showSections)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              sliver: SliverToBoxAdapter(
                child: Semantics(
                  container: true,
                  label: l.buanHomeSectionsLabel,
                  child: SegmentedTabs(
                    labels: [l.buanTabEarn, if (giftMarketVisible(context, shown: data.showMarket)) l.buanTabMarket, l.buanTabLeague, l.buanTabBadges],
                    index: 0,
                    onChanged: (i) {
                      final routes = [null, if (giftMarketVisible(context, shown: data.showMarket)) Routes.market, Routes.league, Routes.badges];
                      final r = routes[i];
                      if (r != null) context.push(r);
                    },
                  ),
                ),
              ),
            )
          else
            const SliverToBoxAdapter(child: GiftMarketEntry(padding: EdgeInsets.fromLTRB(20, 12, 20, 0))),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(20, 6, 20, 28 + bottom),
            sliver: SliverList.list(
              children: [
                for (final s in data.earnSections)
                  if (s.tasks.where((t) => BuanViewModel.visibleFor(access, t)).toList() case final tasks when tasks.isNotEmpty) ...[
                  BuanGroupHeader(title: s.group?.title ?? buanSectionTitle(l, s.id), note: s.group?.note ?? ''),
                  for (final t in tasks)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      // Ekran sekme kabuğunda canlı kalır: görevden dönünce liste ve puan tazelenir.
                      child: TaskCard(task: t, onTap: () => vm.openTask(() => context.push(BuanViewModel.routeFor(t)))),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
