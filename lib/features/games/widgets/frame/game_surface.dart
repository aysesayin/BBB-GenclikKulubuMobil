import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/widgets.dart';
import 'game_feedback.dart';
import 'game_motion.dart';

/// Oyun karosunun / kartının durumu. Renkler paletten gelir; açık ve koyu temada aynı anlamı taşır.
enum GameSurfaceTone {
  /// Normal: yüzey rengi, ince çizgi (dokunulabilirse `borderStrong`), yumuşak gölge.
  plain,

  /// Seçili: turkuaz ton, kalın turkuaz çerçeve; [GameSurface.mark] ile onay işareti.
  selected,

  /// Doğru: yeşil ton ve çerçeve; [GameSurface.mark] ile onay işareti.
  correct,

  /// Yanlış: kırmızı ton ve çerçeve; [GameSurface.mark] ile çarpı işareti.
  wrong,

  /// Sönük: boş yuva, henüz açılmamış ya da bu turda geçersiz öğe (düz, gölgesiz).
  muted,

  /// Kilitli: yerine oturmuş / artık dokunulmayan öğe (düz, ince çizgili, soluk yazı); [GameSurface.mark] ile kilit.
  locked,
}

/// Bir tonun renkleri: dolgu, çerçeve, üstündeki yazı / ikon rengi; [raised] → yumuşak gölge.
typedef GameSurfaceColors = ({Color fill, Color border, double borderWidth, Color foreground, bool raised});

/// Oyunların tek karo / kart stili: yuvarlak köşe, net çerçeve, yumuşak iki katmanlı gölge; eğim, kalın kontur ve sert
/// gölge yok.
///
/// Ton değişince renk ve çerçeve ~180 ms'de geçer (çerçeve yerleşimi oynatmaz). İçerideki `Text` ve ikonlar tonun yazı
/// rengini kendiliğinden alır. [onTap] verilirse dokunulabilir olur: basınca hafifçe küçülür, seçim titreşimi verir;
/// düz tonda çerçevesi denetim sınırı rengine (`borderStrong`, ≥ 3:1) geçer.
///
/// Durum yalnız renkle anlatılmasın diye [mark] sağ üst köşeye tonun işaretini koyar (seçili / doğru ✓, yanlış ✕,
/// kilitli kilit); kendi rozetiniz için [badge].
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
    this.mark = false,
    this.badge,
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

  /// Sağ üst köşede tonun işareti ([markIconOf]): seçili / doğru onay, yanlış çarpı, kilitli kilit; düz ve sönükte
  /// boş. Dekoratiftir (anlamı [semanticLabel] taşır). Küçük karoda (< 48 px) kapalı tutun.
  final bool mark;

  /// Sağ üst köşede kendi rozetiniz (sayı, yıldız …); verilirse [mark]'ın yerine çizilir.
  final Widget? badge;

  /// Tonun renkleri (oyun kendi çizdiği parçada aynı renkleri kullanabilsin).
  static GameSurfaceColors colorsOf(AppPalette p, GameSurfaceTone tone) => switch (tone) {
    GameSurfaceTone.plain => (fill: p.sf, border: p.line, borderWidth: 1.0, foreground: p.ink, raised: true),
    GameSurfaceTone.selected => (fill: p.tealS, border: p.teal, borderWidth: 2.0, foreground: p.ink, raised: true),
    GameSurfaceTone.correct => (fill: p.successSoft, border: p.success, borderWidth: 2.0, foreground: p.successText, raised: true),
    GameSurfaceTone.wrong => (fill: p.errorSoft, border: p.error, borderWidth: 2.0, foreground: p.errorText, raised: true),
    GameSurfaceTone.muted => (fill: p.sf2, border: p.sf2, borderWidth: 1.0, foreground: p.mut, raised: false),
    GameSurfaceTone.locked => (fill: p.sf2, border: p.line, borderWidth: 1.0, foreground: p.mut, raised: false),
  };

  /// Tonun işaret ikonu (`AppIcons` yolu); düz ve sönük tonda null. Oyun kendi çizdiği parçada da kullanabilir.
  static String? markIconOf(GameSurfaceTone tone) => switch (tone) {
    GameSurfaceTone.selected || GameSurfaceTone.correct => AppIcons.check,
    GameSurfaceTone.wrong => AppIcons.close,
    GameSurfaceTone.locked => AppIcons.lock,
    GameSurfaceTone.plain || GameSurfaceTone.muted => null,
  };

  /// Yükseltilmiş karonun yumuşak gölgesi: yakın, ince bir temas gölgesi + geniş, soluk bir ortam gölgesi.
  static List<BoxShadow> softShadow(AppPalette p) => [
    BoxShadow(color: p.shadowColor, blurRadius: 14, offset: const Offset(0, 4)),
    BoxShadow(color: p.shadowColor.withValues(alpha: p.shadowColor.a * .7), blurRadius: 2, offset: const Offset(0, 1)),
  ];

  /// Ton değişiminin süresi.
  static const toneDuration = Duration(milliseconds: 180);

  GameSurfaceTone get _effectiveTone => selected && tone == GameSurfaceTone.plain ? GameSurfaceTone.selected : tone;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = _effectiveTone;
    final c = colorsOf(p, t);
    final br = BorderRadius.circular(radius);
    final duration = context.reduceMotion ? Duration.zero : toneDuration;
    final fg = c.foreground;
    final tap = onTap;
    // Dokunulabilir düz karonun sınırı denetim sınırıdır (WCAG 1.4.11): zeminden ≥ 3:1 ayrışsın.
    final edge = borderColor ?? (tap != null && t == GameSurfaceTone.plain ? p.borderStrong : c.border);
    Widget content = DefaultTextStyle.merge(
      style: TextStyle(color: fg),
      // Etiket verildiyse içeriğin yerine o okunur (karo yazısı iki kez okunmasın).
      child: IconTheme.merge(data: IconThemeData(color: fg), child: semanticLabel == null ? child : ExcludeSemantics(child: child)),
    );
    // İşaret yeri sabit kalır (ton değişince içerik yeniden kurulmaz; içindeki sayaç / animasyon baştan başlamaz).
    if (mark || badge != null) {
      content = Stack(
        clipBehavior: Clip.none,
        children: [
          content,
          PositionedDirectional(top: 5, end: 5, child: ExcludeSemantics(child: badge ?? _ToneMark(tone: t))),
        ],
      );
    }
    final surface = AnimatedContainer(
      duration: duration,
      curve: Curves.easeOutCubic,
      padding: padding,
      clipBehavior: clipBehavior,
      decoration: BoxDecoration(color: color ?? c.fill, borderRadius: br, boxShadow: c.raised ? softShadow(p) : const []),
      // Çerçeve önde çizilir: kalınlığı değişince içerik kaymaz.
      foregroundDecoration: BoxDecoration(
        borderRadius: br,
        border: Border.all(color: edge, width: c.borderWidth),
      ),
      child: content,
    );
    final isSelected = t == GameSurfaceTone.selected;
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

/// Tonun köşe işareti: 20 px dolu daire, içinde ikon; ton değişince belirerek gelir.
class _ToneMark extends StatelessWidget {
  const _ToneMark({required this.tone});

  final GameSurfaceTone tone;

  @override
  Widget build(BuildContext context) {
    final icon = GameSurface.markIconOf(tone);
    if (icon == null) return const SizedBox.shrink();
    final p = context.palette;
    final fill = switch (tone) {
      GameSurfaceTone.selected => p.teal,
      GameSurfaceTone.correct => p.success,
      GameSurfaceTone.wrong => p.error,
      _ => p.mut,
    };
    return GamePopIn(
      key: ValueKey(tone),
      from: .6,
      child: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(color: fill, shape: BoxShape.circle, border: Border.all(color: p.sf, width: 1.5)),
        alignment: Alignment.center,
        child: AppIcon(icon, size: 12, color: p.sf, strokeWidth: 3),
      ),
    );
  }
}
