import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/base/view_state.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/buan/buan_reward.dart';
import '../../../data/models/opportunities/claim.dart';
import '../../../data/models/profile/coupon.dart';
import '../../../data/models/profile/discount.dart';
import '../../../l10n/l10n.dart';
import '../view_model/card_usage_view_model.dart';

/// Kartla ilgili bir kaydın durumu (filtre çipleri ve rozet rengi için ortak dil).
enum UsageState { unused, pending, used, expired, closed }

/// Listede tek satır: başlık, alt satır ve durum rozeti ([label] kaynağın kendi durum metni).
class UsageEntry {
  const UsageEntry({required this.title, this.subtitle, required this.state, required this.label});

  final String title;
  final String? subtitle;
  final UsageState state;
  final String label;
}

/// Kartım › butonların altı: "Kartımla neler var" — özet kutucukları (BUAN, kullanılmamış fırsat, kupon bakiyesi) ve
/// Fırsatlarım / Hediyelerim / Kuponlarım / İndirimlerim listeleri; her biri kullanılmadı / kullanıldı / süresi doldu…
/// diye süzülebilir. Uç canlıda yoksa bölüm "Yakında" der (mağaza derlemesinde gizli); kayıt yoksa bölüm çizilmez.
class CardUsage extends StatelessWidget {
  const CardUsage({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<CardUsageViewModel>();
    final l = context.l10n;
    final locale = Localizations.localeOf(context).languageCode;
    final now = DateTime.now();
    String day(DateTime d) => Fmt.fullDate(d.toLocal(), locale);

    // Yükleme sürerken eldeki (ya da cihazda saklı) değer görünür; iskelet yalnız hiç değer yokken.
    final deals = vm.deals.dataOrPrevious;
    final unusedDeals = deals?.where((d) => d.status == WalletStatus.active).length;
    final wallet = vm.buanWallet.dataOrPrevious;
    final coupons = vm.couponWallet.dataOrPrevious;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: l.cardUsageTitle, padding: const EdgeInsets.only(left: 4, bottom: 10)),
        _StatRow(
          tiles: [
            _StatTile(
              label: l.cardUsageBuanBalance,
              state: vm.buanWallet,
              value: wallet == null ? null : Fmt.number(wallet.balance),
              leading: const BuanCoin(size: 20),
              note: wallet != null && wallet.pending > 0 ? l.cardUsagePendingBuan(Fmt.number(wallet.pending)) : null,
              color: context.palette.tile4,
              onTap: () => context.push(Routes.history),
              onRetry: vm.refresh,
            ),
            _StatTile(
              label: l.cardUsageUnusedDeals,
              state: vm.deals,
              value: unusedDeals == null ? null : Fmt.number(unusedDeals),
              color: context.palette.tile2,
              onTap: () => context.push(Routes.myOpportunities),
              onRetry: vm.refresh,
            ),
            _StatTile(
              label: l.cardUsageCouponBalance,
              state: vm.couponWallet,
              value: coupons == null ? null : Fmt.currency(coupons.balance),
              color: context.palette.tile3,
              onTap: () => context.push(Routes.coupons),
              onRetry: vm.refresh,
            ),
          ],
        ),
        _UsageSection(
          title: l.cardUsageDeals,
          state: vm.deals,
          route: Routes.myOpportunities,
          onRetry: vm.refresh,
          entries: (List<WalletItem> items) => [for (final d in items) _deal(l, d, day)],
        ),
        _UsageSection(
          title: l.buanMyGifts,
          state: vm.gifts,
          route: Routes.myGifts,
          onRetry: vm.refresh,
          entries: (List<MyGift> items) => [for (final g in items) _gift(l, g, day)],
        ),
        _UsageSection(
          title: l.profileCouponsTitle,
          state: vm.couponWallet,
          route: Routes.coupons,
          onRetry: vm.refresh,
          entries: (CouponWallet w) => [for (final c in w.items) _coupon(l, c, day, now)],
        ),
        _UsageSection(
          title: l.cardUsageDiscounts,
          state: vm.discounts,
          route: Routes.discounts,
          onRetry: vm.refresh,
          entries: (List<UserDiscount> items) => [for (final d in items) _discount(l, d, day, now)],
        ),
      ],
    );
  }

  static String stateLabel(AppLocalizations l, UsageState s) => switch (s) {
    UsageState.unused => l.cardStateUnused,
    UsageState.pending => l.cardStatePending,
    UsageState.used => l.cardStateUsed,
    UsageState.expired => l.cardStateExpired,
    UsageState.closed => l.cardStateClosed,
  };

  static UsageEntry _deal(AppLocalizations l, WalletItem d, String Function(DateTime) day) {
    final title = [d.brand, d.title].where((s) => s.isNotEmpty).join(' · ');
    final (state, info) = switch (d.status) {
      WalletStatus.active => (UsageState.unused, d.expiresAt == null ? null : l.cardUsageValidUntil(day(d.expiresAt!))),
      WalletStatus.used => (UsageState.used, d.usedAt == null ? null : l.cardUsageUsedOn(day(d.usedAt!))),
      WalletStatus.expired => (UsageState.expired, d.expiresAt == null ? null : l.cardUsageExpiredOn(day(d.expiresAt!))),
    };
    return UsageEntry(
      title: title.isEmpty ? d.discountLabel : title,
      subtitle: [if (d.discountLabel.isNotEmpty) d.discountLabel, ?info].join(' · '),
      state: state,
      label: stateLabel(l, state),
    );
  }

  static UsageEntry _gift(AppLocalizations l, MyGift g, String Function(DateTime) day) {
    final (state, label) = switch (g.status) {
      GiftStatus.received => (UsageState.used, l.buanGiftStatusReceived),
      GiftStatus.delivered => (UsageState.used, l.buanGiftStatusDelivered),
      GiftStatus.preparing => (UsageState.pending, l.buanGiftStatusPreparing),
      GiftStatus.shipped => (UsageState.pending, l.buanGiftStatusShipped),
      GiftStatus.readyForPickup => (UsageState.pending, l.buanGiftStatusReady),
      GiftStatus.cancelled => (UsageState.closed, l.buanGiftStatusCancelled),
      GiftStatus.unknown => (UsageState.pending, l.cardStatePending),
    };
    return UsageEntry(title: g.title, subtitle: '${l.cardUsageGiftPoints(Fmt.number(g.points))} · ${day(g.createdAt)}', state: state, label: label);
  }

  static UsageEntry _coupon(AppLocalizations l, Coupon c, String Function(DateTime) day, DateTime now) {
    final expired = !c.used && c.expiresAt != null && c.expiresAt!.isBefore(now);
    final state = c.used ? UsageState.used : (expired ? UsageState.expired : UsageState.unused);
    final value = c.kind == CouponKind.percent ? '%${Fmt.number(c.value)}' : Fmt.currency(c.value);
    final info = switch (state) {
      UsageState.used when c.usedAt != null => l.cardUsageUsedOn(day(c.usedAt!)),
      UsageState.expired => l.cardUsageExpiredOn(day(c.expiresAt!)),
      UsageState.unused when c.expiresAt != null => l.cardUsageValidUntil(day(c.expiresAt!)),
      _ => null,
    };
    return UsageEntry(
      title: c.title,
      subtitle: [value, if (c.source.isNotEmpty) c.source, ?info].join(' · '),
      state: state,
      label: stateLabel(l, state),
    );
  }

  static UsageEntry _discount(AppLocalizations l, UserDiscount d, String Function(DateTime) day, DateTime now) {
    final (state, label) = switch (d.effectiveStatus(now)) {
      DiscountStatus.approved => (UsageState.unused, l.profileDiscountStatusApproved),
      DiscountStatus.expiring => (UsageState.unused, l.profileDiscountStatusExpiring),
      DiscountStatus.pending => (UsageState.pending, l.profileDiscountStatusPending),
      DiscountStatus.rejected => (UsageState.closed, l.profileDiscountStatusRejected),
      DiscountStatus.expired => (UsageState.expired, l.profileDiscountStatusExpired),
    };
    return UsageEntry(
      title: d.typeName,
      subtitle: switch (d.validUntil) {
        final until? => l.cardUsageValidUntil(day(until)),
        null => d.submittedAt == null ? null : l.cardUsageSubmitted(day(d.submittedAt!)),
      },
      state: state,
      label: label,
    );
  }
}

/// Özet kutucukları yan yana; ucu canlıda olmayan kutucuk ([UnavailableException]) hiç çizilmez.
class _StatRow extends StatelessWidget {
  const _StatRow({required this.tiles});

  final List<_StatTile> tiles;

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final t in tiles)
        if (!t.unavailable) t,
    ];
    if (shown.isEmpty) return const SizedBox.shrink();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < shown.length; i++) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: shown[i])],
      ],
    );
  }
}

/// Tek özet: değer (+ jeton), etiket, not. Değer yokken çizgi yerine: yüklenirken iskelet, hata olursa "Tekrar dene".
class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.state,
    required this.value,
    required this.color,
    required this.onRetry,
    this.leading,
    this.note,
    this.onTap,
  });

  final String label;
  final ViewState<Object?> state;
  final String? value, note;
  final Widget? leading;
  final Color color;
  final VoidCallback? onTap;
  final Future<void> Function() onRetry;

  bool get unavailable => value == null && state is ViewError && (state as ViewError).error is UnavailableException;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final failed = value == null && state is ViewError;
    final Widget top;
    if (value case final v?) {
      top = Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 6)],
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(v, maxLines: 1, style: AppTypography.number(22, color: p.onTile)),
            ),
          ),
        ],
      );
    } else if (failed) {
      top = SizedBox(
        height: 28,
        child: Row(
          children: [
            AppIcon(AppIcons.refresh, size: 16, color: p.onTile, strokeWidth: 2.4),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                l.commonRetry,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body(13, weight: FontWeight.w900, color: p.onTile),
              ),
            ),
          ],
        ),
      );
    } else {
      top = const Shimmer(child: SkeletonBox(width: 64, height: 24, radius: 8));
    }
    return AppCard(
      onTap: failed ? onRetry : onTap,
      color: color,
      padding: const EdgeInsets.all(12),
      semanticLabel: failed ? '$label: ${l.commonRetry}' : '$label: ${value ?? ''}',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            top,
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body(11, weight: FontWeight.w800, color: p.onTile.withValues(alpha: .75), height: 1.2),
            ),
            if (note != null)
              Text(
                note!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body(10, weight: FontWeight.w800, color: p.onTile.withValues(alpha: .65)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Tek kaynak: başlık + "Tümü" (kendi ekranına), durum çipleri (Tümü / Kullanılmadı / Kullanıldı …, sayılarıyla) ve
/// süzülmüş ilk [_shown] kayıt; fazlası "Tümünü gör" ile kaynağın ekranında.
class _UsageSection<T> extends StatefulWidget {
  const _UsageSection({required this.title, required this.state, required this.route, required this.entries, required this.onRetry});

  final String title, route;
  final ViewState<T> state;
  final List<UsageEntry> Function(T data) entries;
  final Future<void> Function() onRetry;

  @override
  State<_UsageSection<T>> createState() => _UsageSectionState<T>();
}

class _UsageSectionState<T> extends State<_UsageSection<T>> {
  static const _shown = 4;
  UsageState? _filter;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final data = widget.state.dataOrPrevious;
    Widget body;
    Widget? badge;
    if (data == null) {
      switch (widget.state) {
        case ViewError(:final error) when error is UnavailableException:
          if (!ApiConfig.showComingSoon) return const SizedBox.shrink();
          badge = TagBadge(label: l.commonComingSoon, background: p.yelS, foreground: p.onTile, fontSize: 11);
          body = const SizedBox.shrink();
        case ViewError():
          body = Row(
            children: [
              Expanded(
                child: Text(
                  l.cardUsageError,
                  style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut),
                ),
              ),
              AppButton.text(label: l.commonRetry, size: AppButtonSize.small, expand: false, onPressed: widget.onRetry),
            ],
          );
        default:
          body = const Shimmer(child: SkeletonBox(height: 120, radius: 18));
      }
    } else {
      final all = widget.entries(data);
      if (all.isEmpty) return const SizedBox.shrink();
      body = _list(context, all);
    }
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(widget.title, style: AppTypography.sectionTitle.copyWith(color: p.ink, fontSize: 18)),
                ),
              ),
              ?badge,
              if (badge == null && data != null)
                TextButton(
                  onPressed: () => context.push(widget.route),
                  style: TextButton.styleFrom(minimumSize: const Size(44, 40), foregroundColor: p.teal),
                  child: Text(
                    l.commonSeeAll,
                    style: AppTypography.body(14, weight: FontWeight.w800, color: p.teal),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          body,
        ],
      ),
    );
  }

  Widget _list(BuildContext context, List<UsageEntry> all) {
    final l = context.l10n;
    final p = context.palette;
    final counts = <UsageState, int>{for (final s in UsageState.values) s: all.where((e) => e.state == s).length};
    final present = [
      for (final s in UsageState.values)
        if (counts[s]! > 0) s,
    ];
    final filter = present.contains(_filter) ? _filter : null;
    final filtered = filter == null ? all : all.where((e) => e.state == filter).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (present.length > 1) ...[
          PillRow(
            padding: EdgeInsets.zero,
            children: [
              FilterPill(label: l.cardUsageAll(all.length), selected: filter == null, onTap: () => setState(() => _filter = null)),
              for (final s in present)
                FilterPill(label: '${CardUsage.stateLabel(l, s)} · ${counts[s]}', selected: filter == s, onTap: () => setState(() => _filter = s)),
            ],
          ),
          const SizedBox(height: 10),
        ],
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Column(
            children: [
              for (var i = 0; i < filtered.length && i < _shown; i++) ...[
                if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
                _EntryRow(entry: filtered[i]),
              ],
              if (filtered.length > _shown) ...[
                Divider(height: 1, thickness: 1, color: p.line),
                TextButton(
                  onPressed: () => context.push(widget.route),
                  style: TextButton.styleFrom(minimumSize: const Size.fromHeight(44), foregroundColor: p.teal),
                  child: Text(
                    l.cardUsageSeeAll(filtered.length),
                    style: AppTypography.body(14, weight: FontWeight.w800, color: p.teal),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry});

  final UsageEntry entry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (bg, fg) = switch (entry.state) {
      UsageState.unused => (p.successSoft, p.successText),
      UsageState.pending => (p.warningSoft, p.warningText),
      UsageState.used => (p.sf2, p.ink),
      UsageState.expired => (p.sf2, p.mut),
      UsageState.closed => (p.errorSoft, p.errorText),
    };
    final faded = entry.state == UsageState.expired || entry.state == UsageState.closed;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body(14, weight: FontWeight.w800, color: faded ? p.mut : p.ink),
                  ),
                  if (entry.subtitle case final s? when s.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      s,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(12, weight: FontWeight.w700, color: p.mut),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            TagBadge(label: entry.label, background: bg, foreground: fg, fontSize: 11),
          ],
        ),
      ),
    );
  }
}
