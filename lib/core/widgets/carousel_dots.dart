import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../theme/app_theme.dart';
import '../utils/haptics.dart';
import 'widgets.dart';

/// Karuselin altındaki noktalar (dokunulabilir, en az 24 px hedef: kaydırmadan seçilir; pasif nokta zeminde ≥ 3:1) ve
/// kendiliğinden ilerliyorsa durdur / başlat düğmesi (WCAG 2.2.2 / 2.5.1).
class CarouselDots extends StatelessWidget {
  const CarouselDots({super.key, required this.count, required this.index, required this.onSelect, this.paused = false, this.onTogglePause, this.labels});

  final int count, index;
  final ValueChanged<int> onSelect;
  final bool paused;

  /// Noktaların ekran okuyucudaki adları (sırayla); verilmezse "2 / 4".
  final List<String>? labels;

  /// null → kendiliğinden ilerlemiyor, düğme yok.
  final VoidCallback? onTogglePause;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            Pressable(
              onTap: i == index ? null : () => onSelect(i),
              selected: i == index,
              scale: PressScale.none,
              overlay: false,
              borderRadius: BorderRadius.circular(12),
              semanticLabel: labels?[i] ?? l.homeBannerPosition(i + 1, count),
              child: SizedBox(
                height: 28,
                child: Center(
                  child: AnimatedContainer(
                    duration: context.reduceMotion ? Duration.zero : AppDurations.fast,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == index ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(color: i == index ? p.teal : p.borderStrong, borderRadius: BorderRadius.circular(4)),
                  ),
                ),
              ),
            ),
          if (onTogglePause case final toggle?) ...[
            const SizedBox(width: 4),
            AppIconButton(
              icon: paused ? AppIcons.play : AppIcons.pause,
              semanticLabel: paused ? l.a11yAutoplayPlay : l.a11yAutoplayPause,
              size: 32,
              iconSize: 16,
              color: p.mut,
              onPressed: toggle,
            ),
          ],
        ],
      ),
    );
  }
}
