import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';

/// Altı yuvalık sayı ızgarası (2×3). Karo genişliği ekrana göre; sayı büyükse karoya sığacak kadar küçülür. Seçili
/// karo turkuaz çerçeve + köşede onay rozeti, oyuncunun kurduğu sayı yumuşak mor zemin; boş yuva sönük. Yeni sonuç
/// ([popSlot]) belirerek gelir.
class NumberGrid extends StatelessWidget {
  const NumberGrid({
    super.key,
    required this.slots,
    required this.selected,
    required this.made,
    required this.popSlot,
    required this.popKey,
    required this.onTap,
  });

  final List<int?> slots;
  final int? selected;

  /// Oyuncunun işlemle kurduğu sayıların yuvaları.
  final Set<int> made;

  /// Son sonucun yuvası ve o anki adım sayısı (her yeni sonuçta karo yeniden belirsin).
  final int? popSlot;
  final int popKey;
  final ValueChanged<int> onTap;

  static const columns = 3;
  static const gap = 10.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final w = (c.maxWidth - gap * (columns - 1)) / columns;
      final h = (w * .74).clamp(64.0, 92.0);
      final rows = (slots.length / columns).ceil();
      return Column(
        children: [
          for (var r = 0; r < rows; r++) ...[
            if (r > 0) const SizedBox(height: gap),
            Row(
              children: [
                for (var k = 0; k < columns; k++) ...[
                  if (k > 0) const SizedBox(width: gap),
                  Expanded(child: _slot(r * columns + k, h)),
                ],
              ],
            ),
          ],
        ],
      );
    },
  );

  Widget _slot(int i, double height) {
    if (i >= slots.length) return SizedBox(height: height);
    final tile = _NumberTile(
      value: slots[i],
      selected: selected == i,
      made: made.contains(i),
      height: height,
      onTap: () => onTap(i),
    );
    return i == popSlot ? GamePopIn(key: ValueKey('pop-$i-$popKey'), from: .8, child: tile) : tile;
  }
}

class _NumberTile extends StatelessWidget {
  const _NumberTile({
    required this.value,
    required this.selected,
    required this.made,
    required this.height,
    required this.onTap,
  });

  final int? value;
  final bool selected, made;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final v = value;
    if (v == null) {
      return ExcludeSemantics(
        child: GameSurface(
          tone: GameSurfaceTone.muted,
          radius: 18,
          child: SizedBox(height: height),
        ),
      );
    }
    final text = Fmt.number(v);
    return GameSurface(
      selected: selected,
      color: made && !selected ? p.purS : null,
      radius: 18,
      semanticLabel: selected ? l.gameTargetNumberSelected(text) : l.gameTargetNumber(text),
      // Titreşimi dokunuşun sonucu verir (seçim / birleşme / kural dışı).
      tapHaptic: false,
      onTap: onTap,
      child: SizedBox(
        height: height,
        child: Stack(
          children: [
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    text,
                    maxLines: 1,
                    textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
                    style: AppTypography.number(height * .42, color: p.ink),
                  ),
                ),
              ),
            ),
            if (selected) const PositionedDirectional(top: 6, end: 6, child: SelectedBadge()),
          ],
        ),
      ),
    );
  }
}

/// Seçili karo / işlem rozeti: turkuaz daire içinde onay (seçim yalnız renkle belli olmasın).
class SelectedBadge extends StatelessWidget {
  const SelectedBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ExcludeSemantics(
      child: Container(
        width: 18,
        height: 18,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: p.teal, shape: BoxShape.circle),
        child: AppIcon(AppIcons.check, size: 11, color: p.sf, strokeWidth: 3.2),
      ),
    );
  }
}
