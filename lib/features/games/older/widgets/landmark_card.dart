import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../l10n/l10n.dart';
import '../../widgets/frame/frame.dart';
import '../data/landmarks.dart';
import '../view_model/older_view_model.dart';
import 'landmark_art.dart';

String landmarkEvent(AppLocalizations l, LandmarkEvent e) => switch (e) {
  LandmarkEvent.built => l.gameOlderBuilt,
  LandmarkEvent.opened => l.gameOlderOpened,
  LandmarkEvent.museum => l.gameOlderMuseum,
  LandmarkEvent.declared => l.gameOlderDeclared,
};

/// Gösterimde kartın rengi: eskisi yeşil (doğru cevap), yanlışta seçilen kırmızı, öteki düz.
OlderPhase landmarkToneOf(Landmark x, Landmark a, Landmark b, String? pickedId) {
  if (pickedId == null) return OlderPhase.asking;
  if (x.id == (a.year < b.year ? a : b).id) return OlderPhase.correct;
  return x.id == pickedId ? OlderPhase.wrong : OlderPhase.asking;
}

/// Kartın rengi çerçevedeki karo tonuyla.
GameSurfaceTone _surfaceTone(OlderPhase tone) => switch (tone) {
  OlderPhase.correct => GameSurfaceTone.correct,
  OlderPhase.wrong => GameSurfaceTone.wrong,
  OlderPhase.asking => GameSurfaceTone.plain,
};

/// Yapı kartı: çerçevenin karosu ([GameSurface]). Üstte yapının çizimi ([LandmarkArt]) ve sağ altında yıl kutusu, altta
/// ad (kalın başlık) ve olay. [compact] → sonuç ekranı için yatay: küçük kare çizim, ad, yıl kutusu (yer yoksa adın
/// altında). Renk ([tone], gücü [toneStrength]) yarıyı geçince karo tonu değişir; yıl kutusu gücü izler.
class LandmarkCard extends StatelessWidget {
  const LandmarkCard({
    super.key,
    required this.landmark,
    required this.showYear,
    this.flip = 1,
    this.year,
    this.tone = OlderPhase.asking,
    this.toneStrength = 1,
    this.onTap,
    this.interactive = true,
    this.compact = false,
  });

  final Landmark landmark;

  /// Erişilebilirlik etiketi yılı söyler mi (gösterim başlayınca hemen söyler).
  final bool showYear;

  /// Yıl kutusu: 0 → "?" yüzü, 1 → yıl yüzü.
  final double flip;

  /// Yıl yüzünde yazan sayı (sayarken ara değer); null → yapının yılı.
  final int? year;

  final OlderPhase tone;
  final double toneStrength;
  final VoidCallback? onTap;

  /// false → yalnız gösterilir (sonuç ekranı, çıkan kart): düğme değildir.
  final bool interactive;

  /// Sonuç ekranının yatay, alçak kartı.
  final bool compact;

  static const _platePad = 14.0;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final name = landmark.name(l.localeName);
    final event = landmarkEvent(l, landmark.event);
    final label = showYear ? l.gameOlderYearOf(name, event, '${landmark.year}') : l.gameOlderYearHidden(name, event);
    final t = tone == OlderPhase.asking ? 0.0 : toneStrength.clamp(0.0, 1.0);
    final scaler = MediaQuery.textScalerOf(context);
    // Yıl zaten iri: büyük yazıda ada yer kalsın diye en çok 1.3 kat büyür.
    final yearScaler = scaler.clamp(maxScaleFactor: 1.3);
    final yearStyle = AppTypography.number(compact ? 24 : 28);
    // Kutu eni dört haneye göre sabit: "?" yüzünden yıla dönerken ve sayarken oynamaz.
    // +6: en kalın çerçeve (2 + 2) ve pay.
    final plateWidth = _digitsWidth(yearStyle, yearScaler) + 2 * _platePad + 6;
    final plate = YearPlate(flip: flip, year: year ?? landmark.year, tone: tone, strength: t, style: yearStyle, scaler: yearScaler);
    return GameSurface(
      tone: t >= .5 ? _surfaceTone(tone) : GameSurfaceTone.plain,
      radius: compact ? 18 : 22,
      padding: compact ? const EdgeInsets.all(12) : EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      semanticLabel: label,
      // Dokunuş cevaptır: titreşimi sonuç verir.
      tapHaptic: false,
      onTap: interactive ? onTap : null,
      child: compact
          ? LayoutBuilder(builder: (context, c) => _compact(context, c.maxWidth, name, event, plate, plateWidth))
          : _banner(context, name, event, SizedBox(width: plateWidth, child: plate)),
    );
  }

  /// Oyundaki kart: çizim bandı (yıl kutusu sağ altında) + ad ve olay.
  Widget _banner(BuildContext context, String name, String event, Widget plate) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      LayoutBuilder(
        builder: (context, c) => SizedBox(
          height: (c.maxWidth * .3).clamp(84.0, 124.0),
          child: Stack(
            fit: StackFit.expand,
            children: [
              LandmarkArt(kind: landmark.kind, variant: landmarkArtVariant(landmark.id)),
              Positioned(right: 12, bottom: 12, child: plate),
            ],
          ),
        ),
      ),
      Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 14), child: _titles(context, name, event, 19)),
    ],
  );

  /// Ad (kalın başlık) + takvim ikonlu olay. Uzun ad satıra sarılır; sözcük sığmazsa küçülür, bölünmez.
  Widget _titles(BuildContext context, String name, String event, double size) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        UnbrokenText(name, style: AppTypography.display(size, color: p.ink, height: 1.15)),
        const SizedBox(height: 4),
        Row(
          children: [
            AppIcon(AppIcons.calendar, size: 14, color: p.mut, strokeWidth: 2.2),
            const SizedBox(width: 6),
            Flexible(child: UnbrokenText(event, style: AppTypography.body(13, color: p.mut))),
          ],
        ),
      ],
    );
  }

  /// Sonuç ekranı: kare çizim + ad + yıl kutusu; yıl sağa ancak adın sütunu ~10 harf alıyorsa sığar, yoksa alta iner.
  Widget _compact(BuildContext context, double width, String name, String event, Widget plate, double plateWidth) {
    const art = 56.0;
    final scaler = MediaQuery.textScalerOf(context);
    final wide = width - art - 24 - plateWidth >= 104 * scaler.scale(17) / 17;
    final head = Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox.square(
            dimension: art,
            child: LandmarkArt(kind: landmark.kind, variant: landmarkArtVariant(landmark.id), alignment: const Alignment(-.15, 1)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: _titles(context, name, event, 17)),
      ],
    );
    if (wide) {
      return Row(children: [Expanded(child: head), const SizedBox(width: 12), SizedBox(width: plateWidth, child: plate)]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [head, const SizedBox(height: 12), plate],
    );
  }

  /// Dört hanenin genişliği (rakamlar eş genişlikte: sayarken kutu oynamaz).
  static double _digitsWidth(TextStyle style, TextScaler scaler) {
    final tp = TextPainter(text: TextSpan(text: '0000', style: style), textDirection: TextDirection.ltr, textScaler: scaler, maxLines: 1)
      ..layout();
    final w = tp.width;
    tp.dispose();
    return w;
  }
}

/// Yıl kutusu. [flip] yarıya kadar "?" yüzü, yarıdan sonra yıl yüzü görünür; arada yatay eksende hafif derinlikle
/// döner. Renk gelince yıl rengi alır, çerçevesi renklenir ve köşeye ✓ / ✕ rozeti çıkar (renk görmeyen de ayırt etsin).
class YearPlate extends StatelessWidget {
  const YearPlate({
    super.key,
    required this.flip,
    required this.year,
    required this.tone,
    required this.strength,
    required this.style,
    required this.scaler,
  });

  final double flip;
  final int year;
  final OlderPhase tone;
  final double strength;
  final TextStyle style;
  final TextScaler scaler;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final back = flip >= .5;
    final (strong, ink) = switch (tone) {
      OlderPhase.correct => (p.success, p.successText),
      OlderPhase.wrong => (p.error, p.errorText),
      OlderPhase.asking => (p.line, p.ink),
    };
    final face = Container(
      constraints: const BoxConstraints(minHeight: 50),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: LandmarkCard._platePad, vertical: 5),
      decoration: BoxDecoration(
        color: p.sf,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Color.lerp(p.line, strong, strength)!, width: 1 + strength),
        boxShadow: GameSurface.softShadow(p),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          back ? '$year' : '?',
          maxLines: 1,
          softWrap: false,
          textScaler: scaler,
          style: style.copyWith(color: back ? Color.lerp(p.ink, ink, strength) : p.teal),
        ),
      ),
    );
    final angle = (back ? flip - 1 : flip) * math.pi;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, .0015)
            ..rotateX(angle),
          child: face,
        ),
        if (tone != OlderPhase.asking && strength > 0)
          Positioned(
            top: -8,
            right: -8,
            child: Opacity(
              opacity: strength,
              child: GamePopIn(
                from: .5,
                child: Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: strong, shape: BoxShape.circle, border: Border.all(color: p.sf, width: 2)),
                  child: AppIcon(tone == OlderPhase.correct ? AppIcons.check : AppIcons.close, size: 12, color: p.sf, strokeWidth: 3),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
