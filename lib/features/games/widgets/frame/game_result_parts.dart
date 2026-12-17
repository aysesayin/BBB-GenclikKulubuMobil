part of 'game_result_panel.dart';

/// İstatistik kutucukları: 2–3'lü ızgara (4 istatistik 2+2). Dar ekranda / büyük yazıda sütun azalır; bir satırdaki
/// kutucuklar eşit yükseklikte.
class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.stats});

  final List<GameStat> stats;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final accents = [p.tealB, p.pink, p.yel, p.grn];
    final scale = (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 3.0);
    final tall = stats.any((s) => s.icon != null);
    return LayoutBuilder(
      builder: (context, c) {
        const gap = 10.0;
        final minCell = 88 * scale;
        var cols = math.min(stats.length, 3);
        // 4 istatistik 3+1 değil 2+2 dizilir.
        if (stats.length == 4) cols = 2;
        while (cols > 1 && (c.maxWidth - gap * (cols - 1)) / cols < minCell) {
          cols--;
        }
        final rows = [
          for (var i = 0; i < stats.length; i += cols) [for (var k = i; k < math.min(i + cols, stats.length); k++) k],
        ];
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (r, row) in rows.indexed) ...[
              if (r > 0) const SizedBox(height: gap),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (j, k) in row.indexed) ...[
                      if (j > 0) const SizedBox(width: gap),
                      Expanded(
                        child: _StatTile(stat: stats[k], accent: accents[k % accents.length], tall: tall),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Tek istatistik kutucuğu: üstte renkli ikon (ya da çizgi), büyük sayarak artan değer, altında etiket.
class _StatTile extends StatelessWidget {
  const _StatTile({required this.stat, required this.accent, required this.tall});

  final GameStat stat;
  final Color accent;

  /// Izgarada ikonlu istatistik var: başlık yeri 28 px.
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = AppTypography.number(26, color: p.ink, height: 1.1);
    final countTo = stat.countTo;
    final icon = stat.icon;
    final value = countTo == null
        ? Text(stat.value, maxLines: 1, style: style)
        : GameCountUp(
            value: countTo,
            style: style,
            format: (n) => n == countTo ? stat.value : (stat.format?.call(n) ?? Fmt.number(n)),
          );
    return Semantics(
      label: context.l10n.gameFrameStat(stat.label, stat.value),
      excludeSemantics: true,
      child: GameSurface(
        radius: AppRadii.md,
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Başlık yeri ızgarada sabit (biri ikonluysa hepsi 28 px): değerler ve etiketler aynı hizada.
            SizedBox(
              height: tall ? 28 : 4,
              child: Center(
                child: icon != null
                    ? Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(color: accent.withValues(alpha: .18), shape: BoxShape.circle),
                        alignment: Alignment.center,
                        child: AppIcon(icon, size: 16, color: p.ink, strokeWidth: 2.3),
                      )
                    : Container(
                        width: 22,
                        height: 4,
                        decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(2)),
                      ),
              ),
            ),
            SizedBox(height: tall ? 6 : 10),
            FittedBox(fit: BoxFit.scaleDown, child: value),
            const SizedBox(height: 3),
            Text(
              stat.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body(12, weight: FontWeight.w800, color: p.mut, height: 1.2),
            ),
          ],
        ),
      ),
    );
  }
}
