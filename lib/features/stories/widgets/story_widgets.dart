import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/stories/story.dart';
import '../../../l10n/l10n.dart';
import '../../home/widgets/home_icons.dart';
import 'story_art.dart';

/// Hikâye metni: `app.*` anahtarı (canlıda içerikten üretilen hikâyenin yazar / etiket / CTA'sı) yerelleştirilir,
/// diğer metin olduğu gibi döner.
String storyText(AppLocalizations l, String raw) => switch (raw) {
  'app.club' => l.storyAuthorClub,
  'app.opportunity' => l.storyTagOpportunity,
  'app.event' => l.storyTagEvent,
  'app.news' => l.storyTagNews,
  'app.announcement' => l.storyTagAnnouncement,
  'app.registration' => l.storyTagRegistration,
  'app.free' => l.storyTagFree,
  'app.lesson' => l.storyTagLesson,
  'app.waitlist' => l.storyTagWaitlist,
  'app.claim' => l.storyTagClaim,
  'app.openOpportunity' => l.storyCtaOpportunity,
  'app.openEvent' => l.storyCtaEvent,
  'app.read' => l.storyCtaRead,
  'app.register' => l.storyCtaRegister,
  'app.openLesson' => l.storyCtaLesson,
  'app.confirmSpot' => l.storyCtaWaitlist,
  'app.showCode' => l.storyCtaClaim,
  _ => raw,
};

/// Segment teması → (zemin, blob1, dağ2, dağ3, etiket zemini).
(Color, Color, Color, Color, Color) storyTheme(AppPalette p, String theme) => switch (theme) {
  'buan' => (p.buanFill, p.hotFill, p.night, p.coinMark, p.tile1),
  'fresh' => (p.tealB, p.sky, p.primary, p.secondary, p.tile6),
  _ => (p.teal, p.primary, p.grnT, p.secondary, p.tile2),
};

/// Tam ekran görsel + okunabilirlik karartması. Türü olan segment kendi sahnesini ya da yüklenmiş görselini
/// ([StoryArt]), türsüz (eski / örnek) segment tema zemininde dağ çizimini alır.
class StoryBackdrop extends StatelessWidget {
  const StoryBackdrop({super.key, required this.slide});

  final StorySlide slide;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (bg, b1, b2, b3, _) = storyTheme(p, slide.theme);
    final art =
        '<svg viewBox="0 0 393 852" preserveAspectRatio="xMidYMid slice">'
        '<path d="M260 60c110 0 170 90 150 200s-120 160-220 140S40 280 70 180 160 60 260 60z" fill="${b1.hex}"/>'
        '<path d="M-40 560 L90 380 L180 500 L260 400 L440 600 L440 852 L-40 852 Z" fill="${b2.hex}"/>'
        '<path d="M-40 640 L120 520 L240 620 L330 560 L440 660 L440 852 L-40 852 Z" fill="${b3.hex}"/>'
        '<path d="M170 600 L210 530 L250 600 Z" fill="${p.cta.hex}"/>'
        '<circle cx="300" cy="230" r="44" fill="${p.cta.hex}" fill-opacity=".9"/></svg>';
    return Stack(
      fit: StackFit.expand,
      children: [
        if (StoryArt.covers(slide))
          StoryArt(slide: slide)
        else ...[
          ColoredBox(color: bg),
          LayoutBuilder(
            builder: (_, c) => SvgArt(art, fit: BoxFit.cover, width: c.maxWidth, height: c.maxHeight),
          ),
        ],
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              // Üstteki yazar satırı ve alttaki metin her görselde ≥ 4.5:1 okunsun diye iki uç koyu (WCAG 1.4.3).
              stops: const [0, .14, .28, .4, .62, 1],
              colors: [
                p.night.withValues(alpha: .75),
                p.night.withValues(alpha: .6),
                p.night.withValues(alpha: 0),
                p.night.withValues(alpha: .3),
                p.night.withValues(alpha: .75),
                p.night.withValues(alpha: .92),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Üstteki ilerleme segmentleri. [progress] yalnız etkin segmenti doldurur.
class StorySegments extends StatelessWidget {
  const StorySegments({super.key, required this.count, required this.index, required this.progress});

  final int count, index;
  final Animation<double> progress;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: context.l10n.storyProgress(index + 1, count),
      // İlerleme çubuğu dilim boyunca her karede ilerler: ayrı katman, arkadaki tam ekran görsel yeniden çizilmez.
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: Row(
            children: [
              for (var k = 0; k < count; k++) ...[
                if (k > 0) const SizedBox(width: 4),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: SizedBox(
                      height: 4,
                      child: ColoredBox(
                        color: p.paper.withValues(alpha: .35),
                        // Yalnız süren dilim animasyonu dinler; öncekiler dolu, sonrakiler boş durur.
                        child: k == index
                            ? AnimatedBuilder(
                                animation: progress,
                                builder: (_, _) => FractionallySizedBox(
                                  alignment: AlignmentDirectional.centerStart,
                                  widthFactor: progress.value,
                                  child: ColoredBox(color: p.paper),
                                ),
                              )
                            : FractionallySizedBox(
                                alignment: AlignmentDirectional.centerStart,
                                widthFactor: k < index ? 1 : 0,
                                child: ColoredBox(color: p.paper),
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Alt bilgi bloğu: sticker etiket + başlık + açıklama + CTA.
class StoryCaption extends StatelessWidget {
  const StoryCaption({super.key, required this.slide, required this.onCta});

  final StorySlide slide;
  final VoidCallback? onCta;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final (_, _, _, _, tagBg) = storyTheme(p, slide.theme);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (slide.tag.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Transform.rotate(
              angle: -3 * 3.1415926535 / 180,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: tagBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.onTile, width: 2),
                  boxShadow: [BoxShadow(color: p.onTile, offset: const Offset(3, 3))],
                ),
                child: Text(
                  storyText(l, slide.tag),
                  style: AppTypography.body(13, weight: FontWeight.w900, color: p.onTile),
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        Semantics(
          header: true,
          child: Text(
            slide.title,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.display(36, color: p.paper, height: 1.02),
          ),
        ),
        if (slide.body.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            slide.body,
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.body(16, weight: FontWeight.w600, color: p.paper, height: 1.45),
          ),
        ],
        if (slide.ctaLabel case final label? when onCta != null) ...[
          const SizedBox(height: 18),
          // Pressable: ekran okuyucu ve klavyeyle de açılır, odak halkası görünür (WCAG 2.1.1 / 2.4.7 / 4.1.2).
          Pressable(
            onTap: onCta,
            semanticLabel: storyText(l, label),
            child: ExcludeSemantics(
              child: Container(
                constraints: const BoxConstraints(minHeight: 56),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(color: p.cta, borderRadius: BorderRadius.circular(28)),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        storyText(l, label),
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.buttonL.copyWith(color: p.onCta),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AppIcon(HomeIcons.arrowRight, size: 20, color: p.onCta, strokeWidth: 2.6),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
