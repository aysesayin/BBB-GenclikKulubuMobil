import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/hunt_puzzle.dart';
import 'hunt_style.dart';

/// Aranan kelimeler: çip düzeninde, ızgaradaki rengiyle. Bulunan kelime renkli dolgu, ✓ ve üstü çizili yazıyla
/// (yalnız renkle değil); bulunduğu an belirerek gelir.
class HuntWordList extends StatelessWidget {
  const HuntWordList({super.key, required this.placements, required this.found});

  final List<HuntPlacement> placements;
  final Set<String> found;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final colors = huntColors(p);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            l.gameHuntWords,
            textAlign: TextAlign.center,
            style: AppTypography.body(13, weight: FontWeight.w800, color: p.mut),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (i, x) in placements.indexed)
              _WordChip(
                key: ValueKey('${x.word}-${found.contains(x.word)}'),
                word: x.word,
                found: found.contains(x.word),
                color: colors[i % colors.length],
              ),
          ],
        ),
      ],
    );
  }
}

class _WordChip extends StatelessWidget {
  const _WordChip({super.key, required this.word, required this.found, required this.color});

  final String word;
  final bool found;
  final HuntColor color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final chip = Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: found ? color.fill : p.sf,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: found ? color.edge : p.line, width: found ? 1.5 : 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (found) ...[AppIcon(AppIcons.check, size: 14, color: p.ink, strokeWidth: 3), const SizedBox(width: 5)],
          Flexible(
            child: Text(
              word,
              style: AppTypography.body(14, weight: FontWeight.w800, color: p.ink).copyWith(
                letterSpacing: .8,
                decoration: found ? TextDecoration.lineThrough : null,
                decorationThickness: 2,
                decorationColor: p.ink,
              ),
            ),
          ),
        ],
      ),
    );
    return Semantics(
      container: true,
      label: found ? l.gameHuntWordDone(word) : l.gameHuntWordOpen(word),
      child: ExcludeSemantics(child: found ? GamePopIn(from: .8, child: chip) : chip),
    );
  }
}
