import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/buan/buan_wallet.dart';
import '../../../l10n/l10n.dart';
import 'buan_hero_parts.dart';
import 'buan_summary_box.dart';

/// E1 üst alan (tasarım E · BUAN): mor gradyan, BU'AN logosu + "Geçmiş", slogan, count-up BU'AN puanı, seviye kartı.
/// Kaydırmayla daralmaz; listeyle birlikte kayar.
///
/// [balance] null → puanın yerinde iskelet (sahte sayı yok). [level] null → seviye kartı çizilmez.
/// [guest] → puan yerine giriş çağrısı, "Geçmiş" yok (misafirin puanı ve geçmişi yok).
/// [summary] (`buan/ozetim`) okunduysa ya da okunamadıysa ([summaryFailed]) puanın yerinde sitedeki bakiye kutusu
/// ([BuanSummaryBox]); özet ucu yoksa (eski sunucu) eski türetilmiş [balance].
class BuanHero extends StatelessWidget {
  const BuanHero({
    super.key,
    required this.balance,
    required this.level,
    required this.onHistory,
    this.guest = false,
    this.summary,
    this.summaryFailed = false,
    this.onRetrySummary,
  });

  final int? balance;
  final BuanLevel? level;
  final VoidCallback onHistory;
  final bool guest;
  final BuanSummary? summary;
  final bool summaryFailed;
  final VoidCallback? onRetrySummary;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final lv = level;
    return Semantics(
      container: true,
      label: l.buanHomeTitle,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: p.buanGradient),
          child: Stack(
            children: [
              Positioned(
                right: -70,
                top: -50,
                child: SvgArt(
                  '<svg viewBox="0 0 260 240"><path d="M140 10c70 0 115 50 110 115s-55 105-120 105S10 180 18 115 70 10 140 10z" '
                  'fill="${p.coinMark.hex}" opacity=".3"/></svg>',
                  width: 260,
                  height: 240,
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 8, 20, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    HeroTopRow(onHistory: guest ? null : onHistory),
                    const SizedBox(height: 14),
                    Text(
                      l.buanSlogan,
                      style: AppTypography.body(13, weight: FontWeight.w800, color: p.onBuan), // düz renk (WCAG 1.4.3)
                    ),
                    if (guest)
                      const HeroGuestPrompt()
                    else if (summary != null || summaryFailed) ...[
                      const SizedBox(height: 12),
                      BuanSummaryBox(summary: summary, failed: summaryFailed, onRetry: onRetrySummary),
                    ] else
                      HeroBalance(balance: balance),
                    if (lv != null) ...[const SizedBox(height: 12), HeroLevelCard(level: lv)],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
