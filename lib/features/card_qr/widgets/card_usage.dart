import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/base/view_state.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/routes.dart';
import '../../../core/session/child_access_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/buan/buan_reward.dart';
import '../../../data/models/opportunities/claim.dart';
import '../../../data/models/profile/coupon.dart';
import '../../../data/models/profile/discount.dart';
import '../../../l10n/l10n.dart';
import '../../buan/points/buan_pending_notice.dart';
import '../../child_profile/child_access_policy.dart';
import '../../profile/widgets/profile_icons.dart';
import '../view_model/card_usage_view_model.dart';

/// Kartım › butonların altı (A tasarımı): tek kartta yan yana bakiyeler (BUAN, kullanılmamış fırsat, kupon),
/// "Kartımla kullanılanlar" (Fırsatlarım / Hediyelerim / Kuponlarım / İndirimlerim: her satır kısa özetini yazar,
/// dokununca kendi ekranına gider) ve "Son günü yaklaşanlar" (kullanılmamış fırsatlardan son günü en yakın ikisi).
/// Bir yere bağlı satır kaydı olmasa da görünür, boş olduğunu kısaca yazar ("Henüz fırsat yakalamadın"); arkasında
/// sistem olmayan satır ([notConnected]: ucu canlıda yok ya da sayfası canlıda açılmıyor) hiç çizilmez ("Yakında"
/// yok). Değer yokken çizgi yerine iskelet, hata olursa "Tekrar dene".
class CardUsage extends StatelessWidget {
  const CardUsage({super.key});

  /// "Son günü yaklaşanlar"a girecek en uzak son gün (bugünden itibaren).
  static const deadlineWindow = Duration(days: 30);

  /// Son günü bu kadar gün (ya da daha az) kalan fırsatın tarihi uyarı renginde yazar.
  static const urgentDays = 7;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<CardUsageViewModel>();
    final l = context.l10n;
    final p = context.palette;
    final now = DateTime.now();

    // Yükleme sürerken eldeki (ya da cihazda saklı) değer görünür; iskelet yalnız hiç değer yokken.
    final deals = vm.deals.dataOrPrevious;
    final wallet = vm.buanWallet.dataOrPrevious;
    final couponWallet = vm.couponWallet.dataOrPrevious;
    final gifts = vm.gifts.dataOrPrevious;
    final discounts = vm.discounts.dataOrPrevious;
    final unusedDeals = deals?.where((d) => d.status == WalletStatus.active).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StatStrip(
          onRetry: vm.refresh,
          cells: [
            _StatCell(
              label: l.cardUsageBuanBalance,
              state: vm.buanWallet,
              value: wallet == null ? null : Fmt.number(wallet.balance),
              leading: const BuanCoin(size: 16),
              note: wallet != null && wallet.pending > 0 ? l.cardUsagePendingBuan(Fmt.number(wallet.pending)) : null,
              route: Routes.history,
            ),
            _StatCell(
              label: l.cardUsageUnusedDeals,
              state: vm.deals,
              value: unusedDeals == null ? null : Fmt.number(unusedDeals),
              route: Routes.myOpportunities,
            ),
            _StatCell(
              label: l.cardUsageCouponBalance,
              state: vm.couponWallet,
              value: couponWallet == null ? null : Fmt.currency(couponWallet.balance),
              route: Routes.coupons,
            ),
          ],
        ),
        // Hesaba henüz yüklenmemiş puan: hücredeki "+N yolda" notunun açıklaması, diğer sayfalardaki uyarıyla aynı.
        BuanPendingNotice(
          amount: wallet?.pending ?? 0,
          items: vm.points?.pendingItems ?? const [],
          onTap: () => context.push(Routes.points),
          margin: const EdgeInsets.only(top: 12),
        ),
        _LinkGroup(
          title: l.cardUsageTitle,
          onRetry: vm.refresh,
          rows: [
            _LinkRow(
              title: l.cardUsageDeals,
              icon: AppIcons.tag,
              tint: p.purS,
              ink: p.purT,
              state: vm.deals,
              summary: deals == null ? null : dealSummary(l, deals),
              route: Routes.myOpportunities,
            ),
            _LinkRow(
              title: l.buanMyGifts,
              icon: AppIcons.gift,
              tint: p.pinkS,
              ink: p.pinkT,
              state: vm.gifts,
              summary: gifts == null ? null : giftSummary(l, gifts),
              route: Routes.myGifts,
            ),
            _LinkRow(
              title: l.profileCouponsTitle,
              icon: ProfileIcons.coupon,
              tint: p.yelS,
              ink: p.accentText,
              state: vm.couponWallet,
              summary: couponWallet == null ? null : couponSummary(l, couponWallet, now),
              route: Routes.coupons,
            ),
            _LinkRow(
              title: l.cardUsageDiscounts,
              icon: ProfileIcons.percent,
              tint: p.tealS,
              ink: p.teal,
              state: vm.discounts,
              summary: discounts == null ? null : discountSummary(l, discounts, now),
              route: Routes.discounts,
            ),
          ],
        ),
        _Deadlines(state: vm.deals, deals: deals == null ? null : deadlines(deals, now), now: now),
      ],
    );
  }

  /// Satırın arkasında sistem yok: sayfası canlıda açılmıyor (ör. hediye pazarı kapalıyken Hediyelerim) ya da ucu
  /// canlıda yok / bulunamadı. Böyle satır ve kutu çizilmez; bağlı olan, kaydı boş olsa da kalır.
  static bool notConnected(String route, ViewState<Object?> state) {
    if (ApiConfig.isLive && Routes.isLiveUnavailable(route)) return true;
    return state is ViewError &&
        state.cached == null &&
        (state.error is UnavailableException || state.error is NotFoundException);
  }

  /// En fazla iki parça: "3 kullanılmadı · 2 kullanıldı" (süresi dolanlar, ilk ikiye girerse).
  static String _join(List<String?> parts) => parts.whereType<String>().take(2).join(' · ');

  static String dealSummary(AppLocalizations l, List<WalletItem> items) {
    if (items.isEmpty) return l.cardSumNoDeals;
    int count(WalletStatus s) => items.where((d) => d.status == s).length;
    final unused = count(WalletStatus.active), used = count(WalletStatus.used), expired = count(WalletStatus.expired);
    return _join([
      if (unused > 0) l.cardSumUnused(unused),
      if (used > 0) l.cardSumUsed(used),
      if (expired > 0) l.cardSumExpired(expired),
    ]);
  }

  /// Yoldaki hediye varsa adı ve durumu ("Kulüp termosu kargoda"), yoksa hediye sayısı.
  static String giftSummary(AppLocalizations l, List<MyGift> items) {
    if (items.isEmpty) return l.cardSumNoGifts;
    for (final g in items) {
      final text = switch (g.status) {
        GiftStatus.preparing => l.cardGiftPreparing(g.title),
        GiftStatus.shipped => l.cardGiftShipped(g.title),
        GiftStatus.readyForPickup => l.cardGiftReady(g.title),
        _ => null,
      };
      if (text != null) return text;
    }
    return l.cardSumGifts(items.length);
  }

  /// Bakiye varsa "₺30 bakiye", yoksa kuponların durumu.
  static String couponSummary(AppLocalizations l, CouponWallet w, DateTime now) {
    if (w.balance > 0) return l.cardSumBalance(Fmt.currency(w.balance));
    if (w.items.isEmpty) return l.cardSumNoCoupons;
    bool expired(Coupon c) => !c.used && c.expiresAt != null && c.expiresAt!.isBefore(now);
    final used = w.items.where((c) => c.used).length;
    final gone = w.items.where(expired).length;
    final unused = w.items.length - used - gone;
    return _join([
      if (unused > 0) l.cardSumUnused(unused),
      if (used > 0) l.cardSumUsed(used),
      if (gone > 0) l.cardSumExpired(gone),
    ]);
  }

  /// Onaylı ve bekleyen indirimler adlarıyla ("Öğrenci indirimi · Kardeş indirimi bekliyor"); aynı durumdan birden
  /// çoksa sayıyla. Canlıda indirim oranı gelmez, yazılmaz.
  static String discountSummary(AppLocalizations l, List<UserDiscount> items, DateTime now) {
    if (items.isEmpty) return l.cardSumNoDiscounts;
    List<UserDiscount> where(bool Function(DiscountStatus) test) => [
      for (final d in items)
        if (test(d.effectiveStatus(now))) d,
    ];
    final approved = where((s) => s == DiscountStatus.approved || s == DiscountStatus.expiring);
    final pending = where((s) => s == DiscountStatus.pending);
    final expired = where((s) => s == DiscountStatus.expired);
    String? name(UserDiscount d) => d.typeName.isEmpty ? null : d.typeName;
    final text = _join([
      if (approved.length == 1) ?name(approved.first) else if (approved.length > 1) l.cardSumApproved(approved.length),
      if (pending.length == 1 && name(pending.first) != null)
        l.cardSumNamedPending(name(pending.first)!)
      else if (pending.isNotEmpty)
        l.cardSumPending(pending.length),
      if (expired.isNotEmpty) l.cardSumExpired(expired.length),
    ]);
    // Yalnız reddedilenler varsa ilk indirimin adı.
    return text.isNotEmpty ? text : items.first.typeName;
  }

  /// Kullanılmamış ve son günü [deadlineWindow] içinde (ya da geçmiş ama sunucu hâlâ "aktif" diyor) olan fırsatlar,
  /// son günü en yakın olan önce; en fazla iki.
  static List<WalletItem> deadlines(List<WalletItem> items, DateTime now) {
    final limit = now.add(deadlineWindow);
    final list = [
      for (final d in items)
        if (d.status == WalletStatus.active && d.expiresAt != null && !d.expiresAt!.isAfter(limit)) d,
    ]..sort((a, b) => a.expiresAt!.compareTo(b.expiresAt!));
    return list.take(2).toList();
  }
}

/// Yan yana özetler tek kartta, aralarında ince çizgi; ucu canlıda olmayan özet ([UnavailableException]) çizilmez.
class _StatStrip extends StatelessWidget {
  const _StatStrip({required this.cells, required this.onRetry});

  final List<_StatCell> cells;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Çocuk oturumunda izni kapalı bölümün özeti (BUAN puanı, fırsat) çizilmez.
    final access = ChildAccessScope.of(context);
    final shown = [
      for (final c in cells)
        if (!c.unavailable && !ChildAccessPolicy.blocks(access, c.route)) c,
    ];
    if (shown.isEmpty) return const SizedBox.shrink();
    return AppCard(
      padding: EdgeInsets.zero,
      clip: true,
      child: LayoutBuilder(
        builder: (context, box) {
          // Etiketin en uzun kelimesi hücreye sığmıyorsa (dar ekran, büyük yazı) kelime ortadan bölünmesin: alt alta.
          final cellWidth = (box.maxWidth - (shown.length - 1)) / shown.length;
          if (shown.length > 1 && _longestWord(context, shown) + _StatCellView.horizontalPadding > cellWidth) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
                  _StatCellView(cell: shown[i], onRetry: onRetry),
                ],
              ],
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0) VerticalDivider(width: 1, thickness: 1, color: p.line),
                  Expanded(
                    child: _StatCellView(cell: shown[i], onRetry: onRetry),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  /// Etiket ve notlardaki en uzun kelimenin çizim genişliği (kişinin yazı boyutuyla).
  static double _longestWord(BuildContext context, List<_StatCell> cells) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    var widest = 0.0;
    for (final c in cells) {
      final texts = [(c.label, _StatCellView.labelStyle(context)), if (c.note case final n?) (n, _StatCellView.noteStyle(context))];
      for (final (text, style) in texts) {
        for (final word in text.split(RegExp(r'\s+'))) {
          if (word.isEmpty) continue;
          final painter = TextPainter(text: TextSpan(text: word, style: style), textDirection: direction, textScaler: scaler, maxLines: 1)
            ..layout();
          if (painter.width > widest) widest = painter.width;
          painter.dispose();
        }
      }
    }
    return widest;
  }
}

class _StatCell {
  const _StatCell({
    required this.label,
    required this.state,
    required this.value,
    required this.route,
    this.leading,
    this.note,
  });

  final String label, route;
  final ViewState<Object?> state;
  final String? value, note;
  final Widget? leading;

  bool get failed => value == null && state is ViewError;
  bool get unavailable => CardUsage.notConnected(route, state);
}

/// Tek özet: değer (+ jeton), etiket, not. Değer yokken çizgi yerine: yüklenirken iskelet, hata olursa "Tekrar dene".
class _StatCellView extends StatelessWidget {
  const _StatCellView({required this.cell, required this.onRetry});

  final _StatCell cell;
  final Future<void> Function() onRetry;

  /// İç boşluğun yatay toplamı (12 + 10): sığma hesabı ([_StatStrip]) bununla yapılır.
  static const horizontalPadding = 22.0;

  static TextStyle labelStyle(BuildContext context) =>
      AppTypography.body(12, weight: FontWeight.w700, color: context.palette.mut, height: 1.25);

  static TextStyle noteStyle(BuildContext context) =>
      AppTypography.body(11, weight: FontWeight.w800, color: context.palette.warningText, height: 1.25);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final Widget top;
    if (cell.value case final v?) {
      top = Row(
        children: [
          if (cell.leading != null) ...[cell.leading!, const SizedBox(width: 4)],
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(v, maxLines: 1, style: AppTypography.number(20, color: p.ink)),
            ),
          ),
        ],
      );
    } else if (cell.failed) {
      top = SizedBox(
        height: 26,
        child: Row(
          children: [
            AppIcon(AppIcons.refresh, size: 15, color: p.teal, strokeWidth: 2.4),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                l.commonRetry,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body(13, weight: FontWeight.w900, color: p.teal),
              ),
            ),
          ],
        ),
      );
    } else {
      top = const Shimmer(child: SkeletonBox(width: 56, height: 22, radius: 8));
    }
    return Pressable(
      onTap: cell.failed ? onRetry : () => context.push(cell.route),
      scale: PressScale.none,
      semanticLabel: cell.failed ? '${cell.label}: ${l.commonRetry}' : '${cell.label}: ${cell.value ?? ''}',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 14, 10, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              top,
              const SizedBox(height: 2),
              Text(
                cell.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: labelStyle(context),
              ),
              if (cell.note case final note?)
                Text(
                  note,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: noteStyle(context),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Kartımla kullanılanlar": tek kartta alt alta satırlar; hiç satır kalmazsa bölüm çizilmez.
class _LinkGroup extends StatelessWidget {
  const _LinkGroup({required this.title, required this.rows, required this.onRetry});

  final String title;
  final List<_LinkRow> rows;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Çocuk oturumunda veliye ait (kupon, indirim) ya da izni kapalı (fırsat, hediye) satır çizilmez.
    final access = ChildAccessScope.of(context);
    final shown = [
      for (final r in rows)
        if (!r.hidden && !ChildAccessPolicy.blocks(access, r.route)) r,
    ];
    if (shown.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title: title, padding: const EdgeInsets.only(left: 4, bottom: 10)),
          AppCard(
            padding: EdgeInsets.zero,
            clip: true,
            child: Column(
              children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
                  _LinkRowView(row: shown[i], onRetry: onRetry),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LinkRow {
  const _LinkRow({
    required this.title,
    required this.icon,
    required this.tint,
    required this.ink,
    required this.state,
    required this.summary,
    required this.route,
  });

  final String title, icon, route;
  final Color tint, ink;
  final ViewState<Object?> state;
  final String? summary;

  bool get failed => summary == null && state is ViewError;

  /// Arkasında sistem yok ([CardUsage.notConnected]): satır hiç çizilmez. Kaydı yoksa satır görünür, özeti boş
  /// olduğunu yazar.
  bool get hidden => CardUsage.notConnected(route, state);
}

class _LinkRowView extends StatelessWidget {
  const _LinkRowView({required this.row, required this.onRetry});

  final _LinkRow row;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final Widget sub;
    if (row.summary case final s?) {
      sub = Text(
        s,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.body(12, weight: FontWeight.w700, color: p.mut),
      );
    } else if (row.failed) {
      sub = Text(
        '${l.cardUsageError} · ${l.commonRetry}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.body(12, weight: FontWeight.w800, color: p.teal),
      );
    } else {
      sub = const Padding(
        padding: EdgeInsets.only(top: 3),
        child: Shimmer(child: SkeletonBox(width: 120, height: 12, radius: 6)),
      );
    }
    return Pressable(
      onTap: row.failed ? onRetry : () => context.push(row.route),
      scale: PressScale.none,
      semanticLabel: [row.title, ?row.summary, if (row.failed) l.commonRetry].where((s) => s.isNotEmpty).join(', '),
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: row.tint, borderRadius: BorderRadius.circular(10)),
                  alignment: Alignment.center,
                  child: AppIcon(row.icon, size: 18, color: row.ink, strokeWidth: 2),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink),
                      ),
                      const SizedBox(height: 1),
                      sub,
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AppIcon(
                  row.failed ? AppIcons.refresh : AppIcons.chevronRight,
                  size: 18,
                  color: p.mut,
                  strokeWidth: 2.2,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Son günü yaklaşanlar": kullanılmamış fırsat kartları (marka, başlık, son gün); dokununca Fırsatlarım. Yoksa kısa
/// not ve Fırsatlar'a bağlantı; yüklenirken iskelet; uç canlıda yoksa ya da hiç yüklenemediyse bölüm çizilmez.
class _Deadlines extends StatelessWidget {
  const _Deadlines({required this.state, required this.deals, required this.now});

  final ViewState<Object?> state;
  final List<WalletItem>? deals;
  final DateTime now;

  /// Rozetin başlığın yanında durabildiği en dar satır (yazı boyutu 1.0'da); daha darda rozet alta iner.
  static const sideBadgeMinWidth = 240.0;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final deals = this.deals;
    // Hata "Kartımla kullanılanlar"daki Fırsatlarım satırında "Tekrar dene" der; burada ayrıca yazılmaz.
    if ((deals == null && state is ViewError) ||
        CardUsage.notConnected(Routes.myOpportunities, state) ||
        ChildAccessPolicy.blocks(ChildAccessScope.of(context), Routes.myOpportunities)) {
      return const SizedBox.shrink();
    }
    final Widget body;
    if (deals == null) {
      body = const Shimmer(child: SkeletonBox(height: 76, radius: 18));
    } else if (deals.isEmpty) {
      body = AppCard(
        onTap: () => context.go(Routes.opportunities),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        semanticLabel: '${l.cardDeadlinesEmpty}, ${l.cardDeadlinesBrowse}',
        child: ExcludeSemantics(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.cardDeadlinesEmpty,
                      style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l.cardDeadlinesBrowse,
                      style: AppTypography.body(12, weight: FontWeight.w800, color: p.teal),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AppIcon(AppIcons.chevronRight, size: 18, color: p.mut, strokeWidth: 2.2),
            ],
          ),
        ),
      );
    } else {
      body = _deadlineCards(context, deals);
    }
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(title: l.cardDeadlinesTitle, padding: const EdgeInsets.only(left: 4, bottom: 10)),
          body,
        ],
      ),
    );
  }

  Widget _deadlineCards(BuildContext context, List<WalletItem> deals) {
    final l = context.l10n;
    final p = context.palette;
    final locale = Localizations.localeOf(context).languageCode;
    final today = DateTime(now.year, now.month, now.day);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < deals.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          Builder(
            builder: (context) {
              final d = deals[i];
              final end = d.expiresAt!.toLocal();
              final left = DateTime(end.year, end.month, end.day).difference(today).inDays;
              final title = d.title.isNotEmpty ? d.title : d.discountLabel;
              // Son günü yaklaşan kupon yalnız renkle değil "N gün kaldı" yazısıyla da belli olur (WCAG 1.4.1).
              final urgent = left <= CardUsage.urgentDays;
              final until = l.cardUsageValidUntil(Fmt.dayMonth(end, locale));
              final daysLeft = urgent ? l.daysLeft(left < 0 ? 0 : left) : null;
              final dateStyle = AppTypography.body(12, weight: FontWeight.w800, color: urgent ? p.warningText : p.mut);
              return AppCard(
                onTap: () => context.push(Routes.myOpportunities),
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                semanticLabel: [if (d.brand.isNotEmpty) d.brand, title, until, ?daysLeft, l.cardStateUnused].join(', '),
                child: ExcludeSemantics(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final badge = TagBadge(
                        label: l.cardStateUnused,
                        background: p.successSoft,
                        foreground: p.successText,
                        fontSize: 11,
                      );
                      // Dar ekranda / büyük yazıda rozet başlığın yanında yer kaparsa başlık kelime ortasından bölünür:
                      // rozet alta iner.
                      final narrow = box.maxWidth < MediaQuery.textScalerOf(context).scale(_Deadlines.sideBadgeMinWidth);
                      final details = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (d.brand.isNotEmpty)
                              Text(
                                d.brand,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut),
                              ),
                            Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.body(15, weight: FontWeight.w800, color: p.ink),
                            ),
                            Wrap(
                              children: [
                                Text(until, style: dateStyle),
                                if (daysLeft != null) Text(' · $daysLeft', style: dateStyle),
                              ],
                            ),
                            if (narrow) ...[const SizedBox(height: 6), badge],
                          ],
                        );
                      if (narrow) return details;
                      return Row(children: [Expanded(child: details), const SizedBox(width: 10), badge]);
                    },
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}
