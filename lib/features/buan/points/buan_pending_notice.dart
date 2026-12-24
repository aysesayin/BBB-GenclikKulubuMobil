import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import 'buan_points_store.dart';

/// Yolda puan uyarısı: kazanılmış ama hesaba henüz yüklenmemiş BU'AN. Sunucu puanı merkeze toplu yazar; o sürede
/// sayfalardaki puan eksik görünür. Sarı zemin, kalın çerçeve, saat simgesi; [amount] 0 ise çizilmez.
///
/// [compact]: tek satırlık şerit (ana sayfa başlığının altı); değilse başlık + açıklama + [items]'tan hangi puanların
/// yüklenmediği (en çok [maxItems], fazlası "ve N görev daha"). [onTap] verilirse dokununca ayrıntıya gider (Puanlarım).
class BuanPendingNotice extends StatelessWidget {
  const BuanPendingNotice({
    super.key,
    required this.amount,
    this.items = const [],
    this.compact = false,
    this.onTap,
    this.margin = EdgeInsets.zero,
  });

  final int amount;
  final List<BuanPendingItem> items;
  final bool compact;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry margin;

  static const maxItems = 3;

  static String _status(AppLocalizations l, BuanPendingItem i) => i.needsApproval ? l.buanTxPending : l.buanTxQueued;

  static String _name(AppLocalizations l, BuanPendingItem i) => i.title.trim().isEmpty ? l.buanPendingUnnamed : i.title;

  @override
  Widget build(BuildContext context) {
    if (amount <= 0) return const SizedBox.shrink();
    final p = context.palette;
    final l = context.l10n;
    final n = Fmt.number(amount);
    final title = compact ? l.buanPendingShort(n) : l.buanPendingTitle(n);
    final body = compact ? null : l.buanPendingBody;
    final shown = compact ? const <BuanPendingItem>[] : items.take(maxItems).toList();
    final more = compact ? 0 : items.length - shown.length;
    final tap = onTap;
    final card = Container(
      padding: compact ? const EdgeInsets.fromLTRB(10, 8, 12, 8) : const EdgeInsets.fromLTRB(12, 12, 14, 12),
      decoration: BoxDecoration(
        color: p.warningSoft,
        borderRadius: BorderRadius.circular(compact ? 14 : 18),
        border: Border.all(color: p.warning, width: 2),
      ),
      child: Row(
        crossAxisAlignment: compact ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          Container(
            width: compact ? 26 : 34,
            height: compact ? 26 : 34,
            // Koyu amber zemin + yüzey rengi simge: iki temada da 3:1 üstü (açıkta beyaz/koyu amber, koyuda koyu/açık amber).
            decoration: BoxDecoration(color: p.warningText, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: AppIcon(AppIcons.clock, size: compact ? 16 : 20, color: p.sf, strokeWidth: 2.6),
          ),
          SizedBox(width: compact ? 8 : 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: AppTypography.body(compact ? 13 : 15, weight: FontWeight.w900, color: p.ink, height: 1.25)),
                if (body != null) ...[
                  const SizedBox(height: 3),
                  Text(body, style: AppTypography.body(13, color: p.ink, height: 1.35)),
                ],
                if (shown.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _ItemList(items: shown, more: more),
                ],
              ],
            ),
          ),
          if (tap != null) ...[
            const SizedBox(width: 6),
            AppIcon(AppIcons.chevronRight, size: 18, color: p.ink, strokeWidth: 2.4),
          ],
        ],
      ),
    );
    final label = [
      title,
      ?body,
      for (final i in shown) '${_name(l, i)}, ${l.buanAmount(Fmt.signed(i.amount))}, ${_status(l, i)}',
      if (more > 0) l.buanPendingMore(more),
    ].join('. ');
    return Padding(
      padding: margin,
      child: tap == null
          ? Semantics(container: true, label: label, child: ExcludeSemantics(child: card))
          : Pressable(onTap: tap, scale: PressScale.small, semanticLabel: label, child: ExcludeSemantics(child: card)),
    );
  }
}

/// Yüklenmemiş puanlar: yüzey renginde kutu, satır başına görev adı + durum (Yükleniyor / Onay bekliyor) ve "+N".
class _ItemList extends StatelessWidget {
  const _ItemList({required this.items, required this.more});

  final List<BuanPendingItem> items;
  final int more;

  /// Tutarın satırın yanında durabildiği en dar kutu (yazı boyutu 1.0'da); daha darda tutar alta iner.
  static const sideAmountMinWidth = 180.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Divider(height: 12, thickness: 1, color: p.line),
            // Dar kutuda (küçük ekran, büyük yazı) tutar yanda yer kaparsa durum kelime ortasından bölünür: tutar alta iner.
            LayoutBuilder(
              builder: (context, box) {
                final name = Text(
                  BuanPendingNotice._name(l, items[i]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(13, weight: FontWeight.w800, color: p.ink, height: 1.3),
                );
                final status = Text(
                  BuanPendingNotice._status(l, items[i]),
                  style: AppTypography.body(12, weight: FontWeight.w700, color: p.warningText, height: 1.3),
                );
                final amount = Text(Fmt.signed(items[i].amount), style: AppTypography.number(14, color: p.ink));
                if (box.maxWidth < MediaQuery.textScalerOf(context).scale(_ItemList.sideAmountMinWidth)) {
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [name, status, amount]);
                }
                return Row(
                  children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [name, status]),
                    ),
                    const SizedBox(width: 8),
                    amount,
                  ],
                );
              },
            ),
          ],
          if (more > 0) ...[
            Divider(height: 12, thickness: 1, color: p.line),
            Text(l.buanPendingMore(more), style: AppTypography.body(12, weight: FontWeight.w800, color: p.ink)),
          ],
        ],
      ),
    );
  }
}
