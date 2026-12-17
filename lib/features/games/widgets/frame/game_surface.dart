import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import 'game_feedback.dart';

/// Oyun karosunun / kartının durumu. Renkler paletten gelir; açık ve koyu temada aynı anlamı taşır.
enum GameSurfaceTone {
  /// Normal: beyaz yüzey, ince çizgi, yumuşak gölge.
  plain,

  /// Seçili: turkuaz ton, kalın turkuaz çerçeve.
  selected,

  /// Doğru: yeşil ton ve çerçeve.
  correct,

  /// Yanlış: kırmızı ton ve çerçeve.
  wrong,

  /// Sönük: boş yuva, henüz açılmamış ya da bu turda geçersiz öğe (düz, gölgesiz).
  muted,

  /// Kilitli: yerine oturmuş / artık dokunulmayan öğe (düz, ince çizgili, soluk yazı).
  locked,
}

/// Bir tonun renkleri: dolgu, çerçeve, üstündeki yazı / ikon rengi; [raised] → yumuşak gölge.
typedef GameSurfaceColors = ({Color fill, Color border, double borderWidth, Color foreground, bool raised});

/// Oyunların tek karo / kart stili: yuvarlak köşe, ince çerçeve, yumuşak gölge; eğim, kalın kontur ve sert gölge yok.
///
/// Ton değişince renk ve çerçeve ~180 ms'de geçer (çerçeve yerleşimi oynatmaz). İçerideki `Text` ve ikonlar tonun yazı
/// rengini kendiliğinden alır. [onTap] verilirse dokunulabilir olur: basınca küçülür, seçim titreşimi verir.
class GameSurface extends StatelessWidget {
  const GameSurface({
    super.key,
    required this.child,
    this.color,
    this.borderColor,
    this.tone = GameSurfaceTone.plain,
    this.radius = 14,
    this.padding,
    this.selected = false,
    this.onTap,
    this.semanticLabel,
    this.tapHaptic = true,
    this.clipBehavior = Clip.none,
  });

  final Widget child;

  /// Dolgu rengi (tonun dolgusunun yerine; ör. Dörtlü Bul grup rengi).
  final Color? color;

  /// Çerçeve rengi (tonun çerçevesinin yerine).
  final Color? borderColor;
  final GameSurfaceTone tone;
  final double radius;
  final EdgeInsetsGeometry? padding;

  /// Kısayol: [tone] `plain` iken `selected` gibi çizer; ekran okuyucuya "seçili" der.
  final bool selected;

  /// Verilirse karo dokunulabilir ([Pressable]: basılı küçülme, örtü, klavye odağı).
  final VoidCallback? onTap;

  /// Ekran okuyucu metni; verilirse içeriğin kendi metninin yerine okunur (ör. "Uludağ, seçili", "3. satır, 2. harf K").
  final String? semanticLabel;

  /// Dokununca [GameFeedback.select]. Dokunuşun kendisi doğru / yanlış diye değerlendiriliyorsa kapatın ve sonucun
  /// titreşimini ([GameFeedback.correct] / [GameFeedback.wrong]) verin; iki titreşim üst üste binmesin.
  final bool tapHaptic;

  /// İçerik köşelerden taşmasın (fotoğraf parçası vb.): `Clip.antiAlias`.
  final Clip clipBehavior;

  /// Tonun renkleri (oyun kendi çizdiği parçada aynı renkleri kullanabilsin).
  static GameSurfaceColors colorsOf(AppPalette p, GameSurfaceTone tone) => switch (tone) {
    GameSurfaceTone.plain => (fill: p.sf, border: p.line, borderWidth: 1.0, foreground: p.ink, raised: true),
    GameSurfaceTone.selected => (fill: p.tealS, border: p.teal, borderWidth: 2.0, foreground: p.ink, raised: true),
    GameSurfaceTone.correct => (fill: p.successSoft, border: p.success, borderWidth: 1.5, foreground: p.successText, raised: true),
    GameSurfaceTone.wrong => (fill: p.errorSoft, border: p.error, borderWidth: 1.5, foreground: p.errorText, raised: true),
    GameSurfaceTone.muted => (fill: p.sf2, border: p.sf2, borderWidth: 1.0, foreground: p.mut, raised: false),
    GameSurfaceTone.locked => (fill: p.sf2, border: p.line, borderWidth: 1.0, foreground: p.mut, raised: false),
  };

  /// Yükseltilmiş karonun yumuşak gölgesi (kartlardaki `sh` gölgesinin küçüğü).
  static List<BoxShadow> softShadow(AppPalette p) => [
    BoxShadow(color: p.shadowColor, blurRadius: 10, offset: const Offset(0, 2)),
  ];

  /// Ton değişiminin süresi.
  static const toneDuration = Duration(milliseconds: 180);

  GameSurfaceTone get _effectiveTone => selected && tone == GameSurfaceTone.plain ? GameSurfaceTone.selected : tone;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = colorsOf(p, _effectiveTone);
    final br = BorderRadius.circular(radius);
    final duration = context.reduceMotion ? Duration.zero : toneDuration;
    final fg = c.foreground;
    final surface = AnimatedContainer(
      duration: duration,
      curve: Curves.easeOut,
      padding: padding,
      clipBehavior: clipBehavior,
      decoration: BoxDecoration(color: color ?? c.fill, borderRadius: br, boxShadow: c.raised ? softShadow(p) : const []),
      // Çerçeve önde çizilir: kalınlığı değişince içerik kaymaz.
      foregroundDecoration: BoxDecoration(
        borderRadius: br,
        border: Border.all(color: borderColor ?? c.border, width: c.borderWidth),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: fg),
        // Etiket verildiyse içeriğin yerine o okunur (karo yazısı iki kez okunmasın).
        child: IconTheme.merge(data: IconThemeData(color: fg), child: semanticLabel == null ? child : ExcludeSemantics(child: child)),
      ),
    );
    final isSelected = _effectiveTone == GameSurfaceTone.selected;
    final tap = onTap;
    if (tap == null) {
      if (semanticLabel == null && !isSelected) return surface;
      return Semantics(container: true, label: semanticLabel, selected: isSelected ? true : null, child: surface);
    }
    return Pressable(
      onTap: () {
        if (tapHaptic) GameFeedback.select();
        tap();
      },
      borderRadius: br,
      // Seçili değilken "seçili değil" denmez: her dokunulan karo seçilebilir öğe değil (ör. cevap kartı).
      selected: isSelected ? true : null,
      semanticLabel: semanticLabel,
      child: surface,
    );
  }
}
