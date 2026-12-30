import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/ui_prefs_controller.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../data/repositories/game_day_store.dart';
import '../../../../l10n/l10n.dart';

/// Oyunlar sayfasının üstünde bugünün puanları: kaç oyundan puan alındı, bugün toplanan BU'AN ve ilerleme çubuğu; altında
/// kuralın tek cümlesi ("Her oyundan günde bir kez puan alırsın"). Hepsi alınınca metin kutlar. Misafirde sayaç yerine
/// giriş çağrısı ([onSignIn]). En altta "Nasıl puan alırım?" düğmesi ([onInfo]).
class GameDayCard extends StatelessWidget {
  const GameDayCard({super.key, required this.totals, this.onSignIn, this.onInfo});

  final GameDayTotals totals;

  /// Verilirse kişi misafirdir.
  final VoidCallback? onSignIn;

  /// Puan koşullarını açar; verilmezse düğme yok.
  final VoidCallback? onInfo;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final signIn = onSignIn;
    final t = totals;
    final complete = signIn == null && t.earned >= t.total;
    // Kolay Modda süs yok (sağlayıcısız testte normal görünüm).
    final easy = Provider.of<UiPrefsController?>(context)?.easyMode ?? false;
    final radius = BorderRadius.circular(AppRadii.card);
    final body = AppTypography.body(13.5, height: 1.35, color: p.ink);
    return DecoratedBox(
      decoration: BoxDecoration(gradient: p.heroGradient, borderRadius: radius, boxShadow: p.cardShadow),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            if (!easy) Positioned(top: -30, right: -40, child: SvgArt(_decor(p), width: 200, height: 160)),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      Semantics(
                        header: true,
                        child: UnbrokenText(
                          complete ? l.gameDayAllTitle : l.gameDayTitle,
                          style: AppTypography.display(24, height: 1.1, color: p.ink),
                        ),
                      ),
                      if (signIn == null) _Points(points: t.points, max: t.maxPoints),
                    ],
                  ),
                  if (signIn != null) ...[
                    const SizedBox(height: 6),
                    Text(l.gameDaySignIn(t.maxPoints), style: body),
                    const SizedBox(height: 14),
                    AppButton(label: l.guestLogin, size: AppButtonSize.medium, onPressed: signIn),
                  ] else ...[
                    const SizedBox(height: 14),
                    AppProgressBar(
                      value: t.total == 0 ? 0 : t.earned / t.total,
                      height: 10,
                      color: p.ink,
                      track: p.ink.withValues(alpha: .18),
                      semanticsLabel: l.gameDayTitle,
                      semanticsValue: l.gameDayProgress(t.earned, t.total),
                    ),
                    const SizedBox(height: 10),
                    ExcludeSemantics(
                      child: Text(
                        l.gameDayProgress(t.earned, t.total),
                        style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(complete ? l.gameDayAllBody : l.gameDayHint, style: body),
                  ],
                  if (onInfo case final info?) ...[
                    const SizedBox(height: 12),
                    Align(alignment: AlignmentDirectional.centerStart, child: _InfoButton(onTap: info)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Sağ üst süsü: yumuşak halkalar ve parıltı (yalnız `paper`, saydam).
  static String _decor(AppPalette p) {
    final w = p.paper.hex;
    return '<svg viewBox="0 0 200 160"><circle cx="150" cy="40" r="72" fill="$w" fill-opacity=".14"/>'
        '<circle cx="150" cy="40" r="46" fill="$w" fill-opacity=".12"/>'
        '<path d="M42 28l3 7 7 3-7 3-3 7-3-7-7-3 7-3z" fill="$w" fill-opacity=".85"/>'
        '<circle cx="196" cy="150" r="3.5" fill="$w" fill-opacity=".6"/></svg>';
  }
}

/// "Nasıl puan alırım?": opak hap düğme (en az 44 px).
class _InfoButton extends StatelessWidget {
  const _InfoButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final radius = BorderRadius.circular(AppRadii.pill);
    return Pressable(
      onTap: onTap,
      borderRadius: radius,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 16, 8),
        decoration: BoxDecoration(color: p.sf, borderRadius: radius),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(child: AppIcon(AppIcons.info, size: 20, color: p.teal, strokeWidth: 2.3)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                context.l10n.gameInfoTitle,
                style: AppTypography.body(14.5, weight: FontWeight.w900, color: p.ink, height: 1.3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bugün toplanan / toplanabilecek BU'AN: opak hap (süsün üstünde de okunur).
class _Points extends StatelessWidget {
  const _Points({required this.points, required this.max});

  final int points, max;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = context.l10n.buanAmount('$points/$max');
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(6, 5, 12, 5),
      decoration: BoxDecoration(color: p.sf, borderRadius: BorderRadius.circular(AppRadii.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const BuanCoin(size: 24),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              text,
              style: AppTypography.body(15, weight: FontWeight.w900, color: p.ink),
            ),
          ),
        ],
      ),
    );
  }
}
