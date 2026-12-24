import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_transaction.dart';
import '../../../../data/models/buan/buan_wallet.dart';
import '../../../../data/repositories/buan_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../buan/history/view_model/history_view_model.dart';
import '../../../buan/history/widgets/history_widgets.dart';
import '../../../buan/points/buan_pending_notice.dart';
import '../../../buan/points/buan_points_builder.dart';
import '../../../buan/points/buan_points_store.dart';
import '../../../buan/widgets/buan_skeleton.dart';
import '../../../buan/widgets/buan_summary_box.dart';
import '../view_model/points_view_model.dart';
import '../widgets/points_summary.dart';

/// Puanlarım (`/profil/puanlarim`): BU'AN görevleri ve program tamamlama puanları, en yeni önce. BU'AN ekranındaki
/// "Cüzdanı aç" buraya gelir (uygulama içi cüzdan).
class PointsView extends StatelessWidget {
  const PointsView({super.key});

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider(create: (_) => PointsViewModel(sl<BuanRepository>())..load(), child: const _Body());
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PointsViewModel>();
    final l = context.l10n;
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        children: [
          AppBackHeader(title: l.pointsTitle),
          Expanded(
            child: ViewStateBuilder<List<BuanTransaction>>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) =>
                  MediaQuery.removePadding(context: context, removeTop: true, child: const BuanSkeleton(rows: 8, rowHeight: 56)),
              empty: (_) => EmptyState(
                title: l.pointsEmptyTitle,
                message: l.pointsEmptyMessage,
                ctaLabel: l.pointsEmptyCta,
                onCta: () => context.go(Routes.buan),
              ),
              builder: (context, items, {required offline}) => _Timeline(items: items, offline: offline),
            ),
          ),
        ],
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.items, required this.offline});

  final List<BuanTransaction> items;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final vm = context.read<PointsViewModel>();
    final loadingMore = context.select<PointsViewModel, bool>((v) => v.loadingMore);
    final totals = context.select<PointsViewModel, ({int earned, int pending})?>((v) => v.totals);
    final balance = context.select<PointsViewModel, int?>((v) => v.balance);
    final summary = context.select<PointsViewModel, BuanSummary?>((v) => v.summary);
    final summaryFailed = context.select<PointsViewModel, bool>((v) => v.summaryFailed);
    final days = HistoryViewModel.groupByDay(items);
    final bottom = MediaQuery.paddingOf(context).bottom;
    final children = <Widget>[
      if (offline) const OfflineBanner(margin: EdgeInsets.only(top: 12)),
      // Özet okunduysa (ya da okunamadıysa) sitedeki bakiye kutusu; özet ucu yoksa eski özet.
      if (summary != null || summaryFailed) ...[
        const SizedBox(height: 14),
        BuanSummaryBox(summary: summary, failed: summaryFailed, onRetry: vm.retrySummary, framed: true),
      ],
      // Özet kutusu varken bekleyen puan onun "Onay bekleyen" satırındadır (site gibi, ayrı uyarı yok); eski özette uyarı.
      if (totals != null && summary == null && !summaryFailed) ...[
        const SizedBox(height: 14),
        PointsSummary(earned: totals.earned, balance: balance),
        // Yazım ya da onay bekleyen puan, diğer sayfalarla aynı sayı (ortak depo; yoksa bu sayfanın toplamı). Sayfa
        // yenilenince depo da tazelenir.
        BuanPointsBuilder(
          refreshKey: totals,
          builder: (context, points) => BuanPendingNotice(
            amount: BuanPointsStore.shared == null ? totals.pending : points.pending,
            items: points.items,
            margin: const EdgeInsets.only(top: 10),
          ),
        ),
      ],
      // Bakiye okunduysa (pazar açık, hesap bağlı) Bursa Hesabı'ndaki bütün hareketler.
      if (balance != null) ...[
        const SizedBox(height: 10),
        AppButton.outline(
          label: context.l10n.frmMovementsOpen,
          icon: AppIcons.clock,
          onPressed: () => context.push(Routes.pointMovements),
        ),
      ],
      for (final d in days) ...[HistoryDayHeader(label: historyDayLabel(context, d.day)), for (final t in d.items) TransactionRow(tx: t)],
      if (loadingMore)
        const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator(strokeWidth: 3)),
        ),
    ];
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.extentAfter < 300) vm.loadMore();
        return false;
      },
      child: RefreshIndicator(
        onRefresh: vm.refresh,
        child: ListView(padding: EdgeInsets.fromLTRB(20, 0, 20, bottom + 24), children: children),
      ),
    );
  }
}
