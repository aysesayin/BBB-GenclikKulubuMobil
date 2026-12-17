import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../view_model/memory_game_view_model.dart';
import 'memory_style.dart';

/// Sonuçta küçük çözülmüş tahta: tepside açık kartlar, her biri renginde sembolüyle (süs; ekran okuyucu atlar).
class MemorySolvedPreview extends StatelessWidget {
  const MemorySolvedPreview({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final vm = context.watch<MemoryGameViewModel>();
    final tiles = memorySymbolTiles(p);
    return ExcludeSemantics(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 196),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: p.sf2,
              borderRadius: BorderRadius.circular(AppRadii.lg),
              border: Border.all(color: p.line),
            ),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
                childAspectRatio: .82,
                children: [
                  for (final s in vm.deck)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: tiles[s % tiles.length],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: p.success, width: 1.5),
                      ),
                      child: LayoutBuilder(
                        builder: (context, c) => Center(
                          child: AppIcon(
                            memorySymbolIcon(s),
                            size: c.biggest.shortestSide * .55,
                            color: p.onTile,
                            strokeWidth: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
