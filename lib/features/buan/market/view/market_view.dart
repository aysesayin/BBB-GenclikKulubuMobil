import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/utils/a11y.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_reward.dart';
import '../../../../data/repositories/buan_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/buan_icons.dart';
import '../../widgets/buan_skeleton.dart';
import '../view_model/gift_goal_store.dart';
import '../view_model/market_view_model.dart';
import '../widgets/gift_look.dart';
import '../widgets/market_gift_card.dart';
import '../widgets/market_goal_card.dart';
import '../widgets/market_tones.dart';

/// E2 · BUAN Pazar (M2 tasarımı, 29 Ara 2026): üstte baştan başa canlı mor bant (ortada büyük bakiye, son 7 gün ve
/// günlük kazanç) ve banda binen hedef kartı; altta sıralama ve iki sütun büyük ürün kartları, sonra büyük ödüller
/// şeridi. Kategori süzgeci yalnız birden çok kategori varsa. Teslim türü (Elden teslim · Kargo) süzgeci 28 Ara
/// 2026'da kaldırıldı; geri eklenmez.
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
    final p = context.palette;
    final l = context.l10n;
    // Hediye pazarı kapalıysa sayfa açık durmaz ("Yakında" yok).
    return LeaveWhenUnavailable(
      unavailable: vm.soon,
      fallback: Routes.buan,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        // Bant iki temada da mor: durum çubuğu simgeleri açık.
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: p.bg,
          body: Column(
            children: [
              DecoratedBox(
                decoration: const BoxDecoration(
                  color: marketPurple,
                  // Kesirli pikselde başlıkla bant arasında ince çizgi kalmasın.
                  boxShadow: [BoxShadow(color: marketPurple, offset: Offset(0, 1))],
                ),
                child: AppBackHeader(
                  title: l.buanMarketTitle,
                  titleSize: 28,
                  color: p.onBuan,
                  trailing: [
                    // Canlı: alınan hediyeler (talepler) Bursa Hesabı'nda.
                    if (ApiConfig.isLive)
                      AppIconButton(
                        icon: BuanIcons.bag,
                        semanticLabel: l.buanMyGifts,
                        color: p.onBuan,
                        iconSize: 24,
                        onPressed: () => context.push(Routes.myGifts),
                      ),
                  ],
                ),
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
      ),
    );
  }
}

class _MarketSkeleton extends StatelessWidget {
  const _MarketSkeleton();

  @override
  Widget build(BuildContext context) =>
      MediaQuery.removePadding(context: context, removeTop: true, child: const BuanSkeleton(rows: 3, rowHeight: 210, grid: true));
}

class _Content extends StatelessWidget {
  const _Content({required this.offline});

  final bool offline;

  /// Hedef kartının banda binen kısmı.
  static const _overlap = 40.0;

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
    final l = context.l10n;
    final goal = vm.goal;
    // Canlıda bakiye okunmadan "0" ve "0 / 20.000" yazılmaz.
    final knowBalance = !ApiConfig.isLive || vm.hasBalance;
    final showGoal = goal != null && knowBalance;
    final all = vm.sorted;
    // "Sana en yakın"da ilk 6 hediye, kalanı "Bütün hediyeler" ile; Kolay Modda kısaltma yok.
    final collapsed = vm.collapsed && !context.easyMode;
    final items = collapsed ? all.take(MarketViewModel.nearCount).toList() : all;
    final big = collapsed ? vm.bigPrizes : const <BuanReward>[];
    final bottom = AppSpacing.tabBarHeight + MediaQuery.paddingOf(context).bottom;
    return _FilterAnnouncer(
      filter: (vm.categoryId, vm.sort, vm.collapsed),
      count: all.length,
      child: RefreshIndicator(
        onRefresh: vm.refresh,
        child: ListView(
          padding: EdgeInsets.only(bottom: bottom + 24),
          children: [
            _WalletBand(offline: offline, showBalance: knowBalance, goalBelow: showGoal),
            if (showGoal)
              Stack(
                clipBehavior: Clip.none,
                children: [
                  // 1 px yukarıdan başlar: bantla arasında ince çizgi kalmaz.
                  const PositionedDirectional(start: 0, end: 0, top: -1, height: _overlap + 1, child: ColoredBox(color: marketPurple)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: MarketGoalCard(
                      reward: goal,
                      balance: vm.balance,
                      onOpen: () => _open(context, goal),
                      onChange: vm.goalChoices.length > 1 ? () => _changeGoal(context) : null,
                    ),
                  ),
                ],
              ),
            const _Filters(),
            if (vm.visibleItems.length > 1) const _SortTabs(),
            if (all.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: EmptyState(
                  title: l.buanMarketEmptyTitle,
                  message: l.buanMarketEmptyMessage,
                  ctaLabel: l.buanMarketEmptyCta,
                  onCta: vm.clearFilters,
                ),
              )
            else ...[
              _SectionTitle(
                title: switch (vm.sort) {
                  MarketSort.nearest => l.buanMarketNearTitle,
                  MarketSort.cheapest => l.buanMarketAllTitle,
                  MarketSort.lastOnes => l.buanMarketSortLast,
                },
                items: items,
              ),
              _GiftGrid(items: items, balance: vm.balance, onOpen: (r) => _open(context, r)),
              if (collapsed)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: AppButton.outline(label: l.buanMarketSeeAll(all.length), onPressed: vm.showAll),
                ),
              if (big.isNotEmpty) ...[
                _SectionTitle(title: l.buanMarketBandBig, items: big),
                _BigPrizes(items: big, balance: vm.balance, onOpen: (r) => _open(context, r)),
              ],
            ],
            // Canlı: başlıktaki çanta simgesinin yanında listenin sonunda da yazılı Hediyelerim girişi.
            if (ApiConfig.isLive)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                child: AppButton.outline(label: l.buanMyGifts, icon: BuanIcons.bag, onPressed: () => context.push(Routes.myGifts)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Canlı mor bakiye bandı: ortada kullanılabilir bakiye, altında son 7 günün ve günün kazancı (biliniyorsa).
class _WalletBand extends StatelessWidget {
  const _WalletBand({required this.offline, required this.showBalance, required this.goalBelow});

  final bool offline, showBalance, goalBelow;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MarketViewModel>();
    final p = context.palette;
    final l = context.l10n;
    final week = vm.weekEarned;
    final daily = vm.pace;
    return ColoredBox(
      color: marketPurple,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, goalBelow ? 20 : 24),
        child: Column(
          children: [
            if (offline) const OfflineBanner(margin: EdgeInsets.only(bottom: 12)),
            if (showBalance) ...[
              MergeSemantics(
                child: Column(
                  children: [
                    Text(
                      l.buanWalletAvailable,
                      textAlign: TextAlign.center,
                      style: AppTypography.body(13, weight: FontWeight.w800, color: marketPurpleSoft),
                    ),
                    const SizedBox(height: 2),
                    // Tek satır: büyük yazıda sayı bölünmez, sığacak kadar küçülür.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: Fmt.number(vm.balance),
                              style: AppTypography.number(54, weight: FontWeight.w900, color: p.onBuan, height: 1.1),
                            ),
                            const TextSpan(text: ' '),
                            TextSpan(
                              text: l.buanWalletUnit,
                              style: AppTypography.body(16, weight: FontWeight.w800, color: marketPurpleSoft),
                            ),
                          ],
                        ),
                        maxLines: 1,
                      ),
                    ),
                  ],
                ),
              ),
              if (daily != null) ...[
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (week != null) _EarnedPill(label: l.buanWalletLastWeek, value: Fmt.signed(week)),
                    _EarnedPill(label: l.buanWalletDaily, value: Fmt.number(daily)),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Banttaki hap: "Son 7 gün +7.700".
class _EarnedPill extends StatelessWidget {
  const _EarnedPill({required this.label, required this.value});

  final String label, value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(color: marketPurpleDeep, borderRadius: BorderRadius.circular(999)),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: label,
              style: AppTypography.body(12, weight: FontWeight.w800, color: marketPurpleSoft),
            ),
            const TextSpan(text: '  '),
            TextSpan(
              text: value,
              style: AppTypography.number(14, weight: FontWeight.w900, color: context.palette.onBuan),
            ),
          ],
        ),
        textAlign: TextAlign.center,
      ),
    ),
  );
}

/// Kategori çipleri; birden az kategori varsa satır yok (canlıda hediyelerin kategorisi boş, çip çıkmaz).
class _Filters extends StatelessWidget {
  const _Filters();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MarketViewModel>();
    final l = context.l10n;
    if (vm.categories.length < 2) return const SizedBox.shrink();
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

/// Sıralama: "Sana en yakın", "Ucuzdan" ve az kalmış hediye varsa "Son kalanlar". Yazılar tek satıra sığmazsa (büyük
/// yazı, uzun çeviri) kayan çiplere döner; "…" ile kesilmez.
class _SortTabs extends StatelessWidget {
  const _SortTabs();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MarketViewModel>();
    final l = context.l10n;
    final options = [
      (MarketSort.nearest, l.buanMarketSortNear),
      (MarketSort.cheapest, l.buanMarketSortCheap),
      if (vm.hasLastOnes) (MarketSort.lastOnes, l.buanMarketSortLast),
    ];
    final style = AppTypography.body(14, weight: FontWeight.w900);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Semantics(
        container: true,
        label: l.buanMarketSortLabel,
        child: LayoutBuilder(
          builder: (context, c) {
            // Sekmenin yazıya kalan yeri: dış boşluk (40), kutu dolgusu (8), ara ve iç boşluklar (sekme başına 16).
            final room = (c.maxWidth - 48) / options.length - 16;
            final fits = options.every((o) => UnbrokenText.minWidthOf(context, o.$2, style: style, maxLines: 1, minScale: 1) <= room);
            if (!fits) {
              return PillRow(
                children: [
                  for (final (sort, label) in options)
                    FilterPill(label: label, selected: sort == vm.sort, onTap: () => vm.selectSort(sort)),
                ],
              );
            }
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SegmentedTabs(
                labels: [for (final (_, label) in options) label],
                index: options.indexWhere((o) => o.$1 == vm.sort),
                onChanged: (i) => vm.selectSort(options[i].$1),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Bölüm başlığı: "Bakiyene en yakın" ve sağda "20 bin–120 bin · 6 hediye".
class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.items});

  final String title;

  /// Boş olmaz.
  final List<BuanReward> items;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final prices = items.map((r) => r.price);
    final from = prices.reduce(min);
    final to = prices.reduce(max);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
      // Sığmazsa (uzun çeviri, büyük yazı) aralık başlığın altına iner.
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 12,
          runSpacing: 4,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: AppTypography.display(19, height: 1.1, color: p.ink)),
            ),
            Text(
              from == to
                  ? l.buanMarketBandSingle(giftCompact(l, from), items.length)
                  : l.buanMarketBandRange(giftCompact(l, from), giftCompact(l, to), items.length),
              style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut),
            ),
          ],
        ),
      ),
    );
  }
}

/// Büyük ürün kartları: telefonda iki sütun, geniş ekranda üç ya da dört; Kolay Modda ve büyük yazıda (%130 üstü) tek sütun.
class _GiftGrid extends StatelessWidget {
  const _GiftGrid({required this.items, required this.balance, required this.onOpen});

  final List<BuanReward> items;
  final int balance;
  final ValueChanged<BuanReward> onOpen;

  static const _gap = 12.0;

  @override
  Widget build(BuildContext context) {
    final single = context.easyMode || MediaQuery.textScalerOf(context).scale(10) > 13;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: LayoutBuilder(
        builder: (context, c) {
          final columns = single ? 1 : ((c.maxWidth + _gap) / 220).floor().clamp(2, 4);
          final width = (c.maxWidth - _gap * (columns - 1)) / columns;
          return Column(
            children: [
              for (var i = 0; i < items.length; i += columns) ...[
                if (i > 0) const SizedBox(height: 18),
                _row(context, items.sublist(i, min(i + columns, items.length)), columns: columns, width: width, single: single),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _row(BuildContext context, List<BuanReward> row, {required int columns, required double width, required bool single}) {
    // Yan yana kartlardan birinin adı iki satırsa ötekiler de iki satırlık yer tutar.
    final twoLines = !single && MarketGiftCard.anyWraps(context, row, width);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var j = 0; j < columns; j++) ...[
          if (j > 0) const SizedBox(width: _gap),
          Expanded(
            child: j < row.length
                ? MarketGiftCard(
                    key: ValueKey(row[j].id),
                    reward: row[j],
                    balance: balance,
                    wide: single,
                    twoLineName: twoLines,
                    onTap: () => onOpen(row[j]),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ],
    );
  }
}

/// "Büyük ödüller": yana kayan geniş kartlar.
class _BigPrizes extends StatelessWidget {
  const _BigPrizes({required this.items, required this.balance, required this.onOpen});

  final List<BuanReward> items;
  final int balance;
  final ValueChanged<BuanReward> onOpen;

  static const _width = 220.0;

  @override
  Widget build(BuildContext context) {
    final twoLines = MarketGiftCard.anyWraps(context, items, _width);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            SizedBox(
              width: _width,
              child: MarketGiftCard(reward: items[i], balance: balance, twoLineName: twoLines, onTap: () => onOpen(items[i])),
            ),
          ],
        ],
      ),
    );
  }
}

/// Süzgeç ya da sıralama değişince sonuç sayısı ekran okuyucuya söylenir; boş kalırsa boş durum başlığı (WCAG 4.1.3).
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
