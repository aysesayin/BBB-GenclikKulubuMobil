import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/buan/buan_wallet.dart';
import '../../../l10n/l10n.dart';
import 'buan_hero_parts.dart';

/// BU'AN bakiye kutusu (sitedeki `BuanBakiyeKutusu` ile aynı akış ve metinler; tek uç `buan/ozetim`): başlık
/// "Harcanabilir BU'AN", büyük sayı Bursa Hesabı'nda harcanabilir puan; cüzdan okunamazsa sayının yerine nedeni (kapalı,
/// hesap bağlı değil, şu an alınamadı + "Yeniden dene"). Altında rezerve notu ve üç kalemli döküm (toplam kazanılan,
/// harcanan, onay bekleyen), her kalemde kısa açıklama; cüzdan okunamazsa döküm yine görünür, okunamayan kalem "—".
///
/// [framed] → kendi mor degrade zemini (Puanlarım); değilse BU'AN hero'sunun içinde zeminsiz. [summary] null ve
/// [failed] → özet hiç okunamadı: yalnız hata notu ve "Yeniden dene".
class BuanSummaryBox extends StatelessWidget {
  const BuanSummaryBox({super.key, required this.summary, this.failed = false, this.onRetry, this.framed = false});

  final BuanSummary? summary;
  final bool failed;
  final VoidCallback? onRetry;
  final bool framed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final s = summary;
    final reserved = s?.reserved ?? 0;
    final note = switch (s) {
      null => failed ? l.buanOzetHata : null,
      BuanSummary(hasSpendable: true) => null,
      BuanSummary(wallet: BuanWalletState.closed) => l.buanOzetCuzdanKapali,
      BuanSummary(wallet: BuanWalletState.notLinked) => l.buanOzetCuzdanHesapBagliDegil,
      BuanSummary() => l.buanOzetCuzdanAlinamadi,
    };
    // Yeniden denemek işe yarar: istek düştü ya da merkez şu an yanıt vermedi (kapalı / bağlı değil kalıcıdır).
    final retry = note != null && (s == null || s.wallet == BuanWalletState.unavailable || s.wallet == BuanWalletState.open);
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.upper(l.buanOzetBaslik),
          style: AppTypography.body(13, weight: FontWeight.w900, color: p.onBuan).copyWith(letterSpacing: .4),
        ),
        if (note == null)
          HeroBalance(balance: s?.spendable)
        else
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(note, style: AppTypography.body(15, weight: FontWeight.w900, color: p.onBuan, height: 1.3)),
                if (retry && onRetry != null) _RetryLink(onTap: onRetry!),
              ],
            ),
          ),
        if (reserved > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              l.buanOzetRezerve(Fmt.number(reserved)),
              style: AppTypography.body(12, weight: FontWeight.w800, color: p.onBuan),
            ),
          ),
        if (s != null) ...[
          const SizedBox(height: 12),
          _Item(name: l.buanOzetKazanilan, note: l.buanOzetKazanilanAciklama, value: s.totalEarned),
          const SizedBox(height: 8),
          _Item(name: l.buanOzetHarcanan, note: l.buanOzetHarcananAciklama, value: s.spent),
          const SizedBox(height: 8),
          _Item(name: l.buanOzetBekleyen, note: l.buanOzetBekleyenAciklama, value: s.pendingApproval),
        ],
      ],
    );
    if (!framed) return body;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(gradient: p.buanGradient, borderRadius: BorderRadius.circular(AppRadii.tile)),
      child: body,
    );
  }
}

/// Dökümün tek kalemi: ad + açıklama solda, tutar sağda; okunamayan tutar "—".
class _Item extends StatelessWidget {
  const _Item({required this.name, required this.note, required this.value});

  final String name, note;
  final int? value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final v = value;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        // Hero seviye kartıyla aynı örtü: koyu temada açık örtü yazıyı soldurur (WCAG 1.4.3).
        decoration: BoxDecoration(
          color: p.isDark ? p.buanShadow.withValues(alpha: .45) : p.paper.withValues(alpha: .15),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: AppTypography.body(12, weight: FontWeight.w900, color: p.onBuan)),
                  Text(note, style: AppTypography.body(12, weight: FontWeight.w700, color: p.onBuan, height: 1.3)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              v == null ? context.l10n.buanOzetYok : Fmt.number(v),
              maxLines: 1,
              softWrap: false,
              style: AppTypography.number(20, color: p.onBuan),
            ),
          ],
        ),
      ),
    );
  }
}

class _RetryLink extends StatelessWidget {
  const _RetryLink({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final label = context.l10n.buanOzetYenidenDene;
    return Pressable(
      onTap: onTap,
      scale: PressScale.small,
      borderRadius: BorderRadius.circular(10),
      overlayColor: p.paper,
      semanticLabel: label,
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTouch, minWidth: AppSpacing.minTouch),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          alignment: Alignment.center,
          child: Text(
            label,
            style: AppTypography.body(15, weight: FontWeight.w900, color: p.onBuan).copyWith(
              decoration: TextDecoration.underline,
              decorationColor: p.onBuan,
            ),
          ),
        ),
      ),
    );
  }
}
