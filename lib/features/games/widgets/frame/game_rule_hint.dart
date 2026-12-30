import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';

/// Oynarken puan şartını gösteren küçük satır (karar 17 Ara: şart panelden gelir). Ortalı, küçük ikon ve 13 px ikincil
/// yazı: "Puan için en çok 4 tahmin". Sınır geçilince [exceeded]: ikon çarpıya döner, metin bunu söyler ("Puan için hata
/// sınırını geçtin; bulmacayı yine bitirebilirsin"); hedefe ulaşılınca [done]: onay işareti. Renk tek başına bilgi
/// taşımaz.
///
/// Oyun yalnız kişi bu oyundan puan alabilecekse koyar; metni kendi ARB'sinden kurar. Sonuç ekranındaki karşılığı
/// [GameThresholdNote]. Metin değişince ekran okuyucu canlı bölge olarak okur (ikon okunmaz).
class GameRuleHint extends StatelessWidget {
  const GameRuleHint({super.key, required this.text, this.exceeded = false, this.done = false});

  final String text;

  /// Şart artık tutmuyor (ör. ipucu sınırı aşıldı): çarpı ikonu.
  final bool exceeded;

  /// Hedefe ulaşıldı: onay işareti.
  final bool done;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: AppIcon(done ? AppIcons.check : (exceeded ? AppIcons.close : AppIcons.info), size: 15, color: done ? p.successText : p.mut, strokeWidth: 2.2),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(text, textAlign: TextAlign.center, style: AppTypography.body(13, weight: FontWeight.w600, color: p.mut, height: 1.4)),
          ),
        ],
      ),
    );
  }
}
