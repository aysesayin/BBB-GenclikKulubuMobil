import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/content/slider_paths.dart';
import '../../../core/router/routes.dart';
import '../../../core/session/child_access_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../../content/widgets/page_top_slider.dart';
import '../market/widgets/gift_market_entry.dart';
import '../points/buan_pending_notice.dart';
import '../points/buan_points_store.dart';
import '../view_model/buan_view_model.dart';
import '../widgets/buan_icons.dart';
import '../widgets/task_card.dart';
import 'buan_view.dart' show isBuanGuest;

/// Kolay Mod BUAN sekmesi: büyük bakiye + TEK dikey görev listesi (sekme yok);
/// Pazar / Lig / Rozetler listenin altında büyük tam genişlik butonlar (hediye pazarı kapalıyken Pazar düğmesi yok).
/// Liste yalnız sunucu görevleri; karşılığı olmayan tasarım görevi çizilmez.
class BuanEasyBody extends StatelessWidget {
  const BuanEasyBody({super.key, required this.data, required this.balance, required this.offline});

  final BuanHomeData data;
  final int? balance;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final vm = context.read<BuanViewModel>();
    final l = context.l10n;
    final access = ChildAccessScope.of(context); // çocukta davet ve anket görevleri yok
    final mq = MediaQuery.paddingOf(context);
    return RefreshIndicator(
      onRefresh: vm.refresh,
      edgeOffset: mq.top,
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, mq.top + 12, 20, AppSpacing.tabBarHeight + mq.bottom + 28),
        children: [
          _EasyBalance(balance: balance, guest: isBuanGuest(context), onHistory: () => context.push(Routes.history)),
          const PageTopSlider(SliderPaths.buan, margin: EdgeInsets.only(top: 14)),
          if (!isBuanGuest(context))
            BuanPendingNotice(
              amount: context.select<BuanViewModel, int>((v) => v.pendingPoints),
              items: context.select<BuanViewModel, List<BuanPendingItem>>((v) => v.pendingItems),
              onTap: () => context.push(Routes.points),
              margin: const EdgeInsets.only(top: 14),
            ),
          if (offline) const OfflineBanner(margin: EdgeInsets.only(top: 12)),
          const SizedBox(height: 20),
          Semantics(
            header: true,
            child: Text(l.buanTabEarn, style: AppTypography.display(24, color: context.palette.ink)),
          ),
          const SizedBox(height: 10),
          // Bölüm başlığı yok: sunucu görevlerinin tamamı (değişmeden). Liste verilen [data]'dan: aşağı çekip yenilerken
          // de (önceki içerik) kartlar kaybolmaz.
          for (final t in data.allTasks)
            if (BuanViewModel.visibleFor(access, t))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              // Görevden dönünce liste ve puan tazelenir.
              child: TaskCard(task: t, onTap: () => vm.openTask(() => context.push(BuanViewModel.routeFor(t)))),
            ),
          // Mock'ta cüzdan yoksa Lig / Rozetler yok; pazar açıksa Hediye Pazarı girişi.
          if (!data.showSections) const GiftMarketEntry(padding: EdgeInsets.only(top: 8)),
          if (data.showSections) ...[
            const SizedBox(height: 8),
            Semantics(
              container: true,
              label: l.buanEasyMoreLabel,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (giftMarketVisible(context, shown: data.showMarket)) ...[
                    AppButton.buan(label: l.buanMarketTitle, icon: BuanIcons.bag, onPressed: () => context.push(Routes.market)),
                    const SizedBox(height: 12),
                  ],
                  AppButton(
                    label: l.buanLeagueTitle,
                    icon: BuanIcons.trophy,
                    variant: AppButtonVariant.outlineInk,
                    onPressed: () => context.push(Routes.league),
                  ),
                  const SizedBox(height: 12),
                  AppButton(
                    label: l.buanBadgesTitle,
                    icon: BuanIcons.star,
                    variant: AppButtonVariant.outlineInk,
                    onPressed: () => context.push(Routes.badges),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Kolay Mod bakiye kartı: mor gradyan, büyük sayı, "Geçmiş" butonu. Kaydırmayla daralmaz.
/// Misafirde sayı ve "Geçmiş" yerine giriş çağrısı ("Giriş yap / Üye ol").
class _EasyBalance extends StatelessWidget {
  const _EasyBalance({required this.balance, required this.guest, required this.onHistory});

  final int? balance;
  final bool guest;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final amount = balance;
    return Semantics(
      container: true,
      label: amount == null ? l.buanHomeTitle : l.buanBalanceSemantics(Fmt.number(amount)),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(gradient: p.buanGradient, borderRadius: BorderRadius.circular(AppRadii.card)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Text(l.buanHomeTitle, style: AppTypography.display(20, color: p.onBuan)),
            ),
            const SizedBox(height: 8),
            if (guest) ...[
              Text(l.buanGuestTitle, style: AppTypography.display(24, height: 1.1, color: p.onBuan)),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: AppButton(label: l.onbWelcomeAccount, onPressed: () => AuthGate.openLogin(context)),
              ),
            ] else ...[
              ExcludeSemantics(
                child: Row(
                  children: [
                    const BuanCoin(size: 40, ring: true),
                    const SizedBox(width: 12),
                    Expanded(
                      child: amount == null
                          // Puan okunamadı: sayının yerinde iskelet (sahte sayı yok).
                          ? Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                width: 140,
                                height: 40,
                                decoration: BoxDecoration(color: p.paper.withValues(alpha: .18), borderRadius: BorderRadius.circular(12)),
                              ),
                            )
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: CountUpText(
                                value: amount,
                                animate: false,
                                style: AppTypography.number(44, height: 1.05, color: p.onBuan),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              AppButton(
                label: l.buanHomeHistory,
                semanticLabel: l.buanHomeHistorySemantics,
                variant: AppButtonVariant.outline,
                size: AppButtonSize.medium,
                onPressed: onHistory,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
