import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/base/base_view.dart';
import '../../../../core/di/locator.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/models/buan/buan_reward.dart';
import '../../../../data/repositories/buan_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/buan_skeleton.dart';
import '../view_model/my_gifts_view_model.dart';

/// Hediyelerim (`/buan/hediyelerim`): talepler, durum, kod ve kargo takibi.
class MyGiftsView extends StatelessWidget {
  const MyGiftsView({super.key});

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider(create: (_) => MyGiftsViewModel(sl<BuanRepository>())..load(), child: const _Body());
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MyGiftsViewModel>();
    final l = context.l10n;
    return Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        children: [
          AppBackHeader(title: l.buanMyGifts),
          Expanded(
            child: ViewStateBuilder<List<MyGift>>(
              state: vm.state,
              onRetry: vm.load,
              skeleton: (_) =>
                  MediaQuery.removePadding(context: context, removeTop: true, child: const BuanSkeleton(rows: 6, rowHeight: 76)),
              empty: (_) => EmptyState(
                title: l.buanMyGiftsEmptyTitle,
                message: l.buanMyGiftsEmptyMessage,
                ctaLabel: l.buanGiftMarket,
                onCta: () => context.go(Routes.market),
              ),
              builder: (context, items, {required offline}) => _List(items: items, offline: offline),
            ),
          ),
        ],
      ),
    );
  }
}

class _List extends StatelessWidget {
  const _List({required this.items, required this.offline});

  final List<MyGift> items;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final vm = context.read<MyGiftsViewModel>();
    final loadingMore = context.select<MyGiftsViewModel, bool>((v) => v.loadingMore);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.extentAfter < 300) vm.loadMore();
        return false;
      },
      child: RefreshIndicator(
        onRefresh: vm.refresh,
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 12, 20, bottom + 24),
          children: [
            if (offline) const OfflineBanner(margin: EdgeInsets.only(bottom: 12)),
            for (final g in items) _GiftRow(gift: g),
            if (loadingMore)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator(strokeWidth: 3)),
              ),
          ],
        ),
      ),
    );
  }
}

String giftStatusLabel(AppLocalizations l, GiftStatus s) => switch (s) {
  GiftStatus.received || GiftStatus.unknown => l.buanGiftStatusReceived,
  GiftStatus.preparing => l.buanGiftStatusPreparing,
  GiftStatus.shipped => l.buanGiftStatusShipped,
  GiftStatus.readyForPickup => l.buanGiftStatusReady,
  GiftStatus.delivered => l.buanGiftStatusDelivered,
  GiftStatus.cancelled => l.buanGiftStatusCancelled,
};

class _GiftRow extends StatelessWidget {
  const _GiftRow({required this.gift});

  final MyGift gift;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final locale = Localizations.localeOf(context).languageCode;
    final cancelled = gift.status == GiftStatus.cancelled;
    final code = gift.code;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.paper, borderRadius: BorderRadius.circular(AppRadii.lg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  gift.title,
                  style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
                ),
              ),
              Text(l.buanAmount(Fmt.number(gift.points)), style: AppTypography.number(14, color: p.purT)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${giftStatusLabel(l, gift.status)} · ${Fmt.fullDate(gift.createdAt.toLocal(), locale)}',
            style: AppTypography.body(13, weight: FontWeight.w700, color: cancelled ? p.pinkT : p.mut),
          ),
          if (gift.carrier != null || gift.trackingNo != null) ...[
            const SizedBox(height: 4),
            SelectableText(l.buanGiftCargo(gift.carrier ?? '-', gift.trackingNo ?? '-'), style: AppTypography.body(13, color: p.mut)),
          ],
          if (gift.refundedPoints case final r? when r > 0) ...[
            const SizedBox(height: 4),
            Text(l.buanGiftRefunded(r), style: AppTypography.body(13, color: p.grnT)),
          ],
          if (code != null && !cancelled) ...[
            const SizedBox(height: 8),
            Pressable(
              onTap: () {
                Clipboard.setData(ClipboardData(text: code));
                ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(l.commonCopied)));
              },
              scale: PressScale.small,
              borderRadius: BorderRadius.circular(12),
              semanticLabel: l.buanRedeemCodeSemantics(code),
              child: ExcludeSemantics(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: p.sf2, borderRadius: BorderRadius.circular(12)),
                  child: Text(code, style: AppTypography.number(16, color: p.ink).copyWith(letterSpacing: 1.5)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
