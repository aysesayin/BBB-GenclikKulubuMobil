import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import 'game_surface.dart';

/// Oyun sürerken üstte duran küçük istatistik çipi: renkli ikon + büyük değer + kısa etiket ("12 hamle", "0:42",
/// "3/6 doğru"). Dokunulmaz; ekran okuyucu "etiket: değer" diye okur.
///
/// [alert] → uyarı tonu (süre azaldı, son hak): kırmızı zemin, kalın kırmızı çerçeve (ikon yoksa bilgi ikonu). Değer saniyede bir
/// değişse de canlı bölge değildir (ekran okuyucu her saniye konuşmasın); önemli anı oyun `context.announce` ile söyler.
///
/// Birden fazla çip [GameStatBar] ile dizilir (dar ekranda / büyük yazıda alt satıra kırılır).
class GameStatChip extends StatelessWidget {
  const GameStatChip({
    super.key,
    required this.value,
    this.label,
    this.icon,
    this.color,
    this.alert = false,
    this.semanticLabel,
  });

  /// Gösterilen değer ("12", "0:42", "3/6"). Tabular rakamla çizilir: sayarken genişlik oynamaz.
  final String value;

  /// Değerin yanındaki kısa etiket ("hamle", "doğru"); verilmezse yalnız değer.
  final String? label;

  /// `AppIcons` / `GameIcons` yolu; verilmezse ikon yok.
  final String? icon;

  /// İkonun rengi (palette'ten; ör. `p.pink`); varsayılan `p.teal`. [alert]'te yok sayılır.
  final Color? color;

  /// Uyarı tonu: süre azaldı, son hak …
  final bool alert;

  /// Ekran okuyucu metni; varsayılan "etiket: değer" (etiket yoksa değer).
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final fg = alert ? p.errorText : p.ink;
    final accent = alert ? p.errorText : (color ?? p.teal);
    final iconPath = icon ?? (alert ? AppIcons.info : null);
    final text = label;
    return Semantics(
      container: true,
      label: semanticLabel ?? (text == null ? value : l.gameFrameStat(text, value)),
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: context.reduceMotion ? Duration.zero : GameSurface.toneDuration,
        constraints: const BoxConstraints(minHeight: 36),
        padding: EdgeInsetsDirectional.fromSTEB(iconPath == null ? 14 : 6, 4, 14, 4),
        decoration: BoxDecoration(
          color: alert ? p.errorSoft : p.sf,
          borderRadius: BorderRadius.circular(AppRadii.pill),
          border: Border.all(color: alert ? p.error : p.line, width: alert ? 2 : 1),
          boxShadow: alert ? const [] : GameSurface.softShadow(p),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (iconPath != null) ...[
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(color: accent.withValues(alpha: .16), shape: BoxShape.circle),
                alignment: Alignment.center,
                child: AppIcon(iconPath, size: 15, color: accent, strokeWidth: 2.4),
              ),
              const SizedBox(width: 7),
            ],
            Flexible(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: value,
                      style: AppTypography.number(16, color: fg, height: 1.2),
                    ),
                    if (text != null && text.isNotEmpty)
                      TextSpan(
                        text: ' $text',
                        style: AppTypography.body(13, weight: FontWeight.w800, color: alert ? fg : p.mut),
                      ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Oyun gövdesinin üstündeki çip sırası: ortalı, aralıklı; sığmazsa alt satıra kırılır (360 px, yazı 2.0).
class GameStatBar extends StatelessWidget {
  const GameStatBar({super.key, required this.children, this.alignment = WrapAlignment.center, this.spacing = 8});

  final List<Widget> children;
  final WrapAlignment alignment;
  final double spacing;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: alignment,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: spacing,
    runSpacing: spacing,
    children: children,
  );
}
