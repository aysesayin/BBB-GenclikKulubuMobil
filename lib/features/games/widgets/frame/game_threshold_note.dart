import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import 'game_surface.dart';

/// Sonuç ekranında "doğru" şartı notu (karar 17 Ara: her günlük oyunun şartı panelden gelir). Oyun bitti ama şart
/// tutmadıysa oyunun kendi başarısı kutlanır (madalya, başlık), bunun altında nazikçe neden tur için "kaçtı" sayıldığı
/// yazılır: "Tamamladın! Günün Turu için en çok 2 ipucu gerekiyordu, 3 kullandın."
///
/// `GameResultPanel(note: GameThresholdNote(text: …))` ile verilir; metni oyun kendi ARB'sinden kurar. Yumuşak gri
/// kutu (sf2), bilgi ikonu, ikincil yazı rengi; ekran okuyucu canlı bölge olarak okur (ikon okunmaz). Renk tek başına
/// bilgi taşımaz: anlamı metinde.
class GameThresholdNote extends StatelessWidget {
  const GameThresholdNote({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      liveRegion: true,
      container: true,
      child: GameSurface(
        tone: GameSurfaceTone.muted,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(top: 1),
                child: AppIcon(AppIcons.info, size: 18, color: p.mut, strokeWidth: 2.2),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: AppTypography.body(14, color: p.mut, height: 1.45))),
          ],
        ),
      ),
    );
  }
}
