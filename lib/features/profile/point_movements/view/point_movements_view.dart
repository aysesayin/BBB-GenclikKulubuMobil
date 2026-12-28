import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/point_movement.dart';
import '../../../../data/repositories/buan_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../buan/history/widgets/history_widgets.dart';
import '../../../buan/widgets/buan_skeleton.dart';
import '../view_model/point_movements_view_model.dart';
import '../widgets/point_movement_row.dart';

/// Puan hareketleri (`/profil/puan-hareketleri`, canlı `puan-hareketlerim`): Bursa Hesabı'ndaki BU'AN'ın bütün
/// hareketleri. Pazar ya da merkez kapalıyken (503) "yakında"; hesap bağlı değilse bilgi kartı.
class PointMovementsView extends StatelessWidget {
  const PointMovementsView({super.key});

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider(create: (_) => PointMovementsViewModel(sl<BuanRepository>())..load(), child: const _Body());
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PointMovementsViewModel>();
    final l = context.l10n;
    // Pazar ya da merkez kapalıysa (503 / uç yok) sayfa açık durmaz ("Yakında" yok); giriş zaten yalnız pazar açıkken.
    return LeaveWhenUnavailable(
      unavailable: vm.soon,
      fallback: Routes.points,
      child: Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        children: [
          AppBackHeader(title: l.frmMovementsTitle),
          Expanded(
            child: vm.notLinked
                ? EmptyState(title: l.frmMovementsNotLinkedTitle, message: l.frmMovementsNotLinkedMessage)
                : ViewStateBuilder<List<PointMovement>>(
                    state: vm.state,
                    onRetry: vm.load,
                    skeleton: (_) => MediaQuery.removePadding(
                      context: context,
                      removeTop: true,
                      child: const BuanSkeleton(rows: 8, rowHeight: 56),
                    ),
                    empty: (_) => EmptyState(
                      title: l.frmMovementsEmptyTitle,
                      message: l.frmMovementsEmptyMessage,
                      ctaLabel: l.frmMovementsEmptyCta,
                      onCta: () => context.go(Routes.buan),
                    ),
                    builder: (context, items, {required offline}) => _List(items: items, offline: offline),
                  ),
          ),
        ],
      ),
      ),
    );
  }
}

class _List extends StatefulWidget {
  const _List({required this.items, required this.offline});

  final List<PointMovement> items;
  final bool offline;

  @override
  State<_List> createState() => _ListState();
}

class _ListState extends State<_List> {
  // Gün başlığı (DateTime) ve satır (PointMovement) düz listesi: veri değişince bir kez hesaplanır,
  // satırlar ListView.builder ile yalnız görününce kurulur.
  late List<Object> _entries = _flatten(widget.items);

  static List<Object> _flatten(List<PointMovement> items) => [
    for (final d in PointMovementsViewModel.groupByDay(items)) ...[d.day, ...d.items],
  ];

  @override
  void didUpdateWidget(covariant _List old) {
    super.didUpdateWidget(old);
    if (!identical(old.items, widget.items)) _entries = _flatten(widget.items);
  }

  @override
  Widget build(BuildContext context) {
    final offline = widget.offline;
    final vm = context.read<PointMovementsViewModel>();
    final loadingMore = context.select<PointMovementsViewModel, bool>((v) => v.loadingMore);
    final balance = context.select<PointMovementsViewModel, int?>((v) => v.balance);
    final p = context.palette;
    final l = context.l10n;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.extentAfter < 300) vm.loadMore();
        return false;
      },
      child: RefreshIndicator(
        onRefresh: vm.refresh,
        child: ListView.builder(
          padding: EdgeInsets.fromLTRB(20, 0, 20, bottom + 24),
          // 0: üst alan, 1..n: başlık/satırlar, son: yükleniyor göstergesi
          itemCount: 1 + _entries.length + (loadingMore ? 1 : 0),
          itemBuilder: (context, i) {
            if (i == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (offline) const OfflineBanner(margin: EdgeInsets.only(top: 12)),
                  const SizedBox(height: 12),
                  Text(l.frmMovementsIntro, style: AppTypography.body(14, weight: FontWeight.w600, color: p.mut)),
                  if (balance != null) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TagBadge(
                        label: l.frmMovementsSpendable(Fmt.number(balance)),
                        background: p.purS,
                        foreground: p.purT,
                      ),
                    ),
                  ],
                ],
              );
            }
            if (i > _entries.length) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator(strokeWidth: 3)),
              );
            }
            final e = _entries[i - 1];
            return e is DateTime
                ? HistoryDayHeader(label: historyDayLabel(context, e))
                : PointMovementRow(movement: e as PointMovement);
          },
        ),
      ),
    );
  }
}
