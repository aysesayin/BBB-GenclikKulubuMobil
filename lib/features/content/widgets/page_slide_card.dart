import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/utils/image_sizing.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/content/page_slider.dart';
import '../../../data/models/home/app_link.dart';
import '../../home/hero_tones.dart';
import '../../home/home_links.dart';

typedef SlideAction = ({String label, AppLink link});

/// Sayfa üstü slider'ın kartı, sitenin telefondaki kısa boyu: tonun zemini (görsel girildiyse zeminde görsel) ve koyu
/// örtü üstünde etiket, başlık, en çok iki satır metin, en çok iki buton. Çizim / hazır görsel yok (karar 0048).
/// Bütün slaytların metni aynı hücrede durur, etkin olmayanlar gizlidir: kart en uzun slayda göre açılır, slayt
/// değişince alttaki içerik kaymaz.
class PageSlideCard extends StatelessWidget {
  const PageSlideCard({super.key, required this.slides, required this.index});

  final List<({PageSlide slide, List<SlideAction> actions})> slides;
  final int index;

  static const _white = Color(0xFFFFFFFF);

  @override
  Widget build(BuildContext context) {
    final active = slides[index].slide;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 450),
              child: _Background(key: ValueKey(index), slide: active),
            ),
          ),
          Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              for (final (i, s) in slides.indexed)
                Visibility(
                  visible: i == index,
                  maintainState: true,
                  maintainAnimation: true,
                  maintainSize: true,
                  child: _SlideText(slide: s.slide, actions: s.actions),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Background extends StatelessWidget {
  const _Background({super.key, required this.slide});

  final PageSlide slide;

  @override
  Widget build(BuildContext context) {
    final tone = heroToneAt(slide.tone);
    final url = slide.imageUrl;
    final alt = slide.imageAlt;
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: tone.colors, stops: tone.stops),
          ),
        ),
        const ColoredBox(color: heroScrim),
        if (url != null)
          Semantics(
            image: alt != null,
            label: alt,
            excludeSemantics: true,
            // Beyaz görselde de metin okunur (sitede görselin üstünde %60 siyah). Yüklenemezse tonun zemini kalır.
            child: CachedNetworkImage(
              imageUrl: url,
              fit: BoxFit.cover,
              memCacheWidth: imageCacheWidth(context),
              imageBuilder: (_, image) => DecoratedBox(
                decoration: BoxDecoration(image: DecorationImage(image: image, fit: BoxFit.cover)),
                child: const ColoredBox(color: Color(0x99000000)),
              ),
              errorWidget: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
      ],
    );
  }
}

class _SlideText extends StatelessWidget {
  const _SlideText({required this.slide, required this.actions});

  final PageSlide slide;
  final List<SlideAction> actions;

  /// Sitedeki sınır: daha uzun başlık küçük yazılır.
  static const _longTitle = 40;

  @override
  Widget build(BuildContext context) {
    final kicker = slide.kicker;
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          if (kicker != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(color: const Color(0x4D000000), borderRadius: BorderRadius.circular(14)),
              child: Text(kicker, style: AppTypography.body(12, weight: FontWeight.w900, color: PageSlideCard._white)),
            ),
          Semantics(
            header: true,
            child: UnbrokenText(
              slide.title,
              style: AppTypography.display(slide.title.length > _longTitle ? 20 : 26, height: 1.1, color: PageSlideCard._white),
            ),
          ),
          if (slide.body.isNotEmpty)
            Text.rich(
              TextSpan(
                children: [
                  for (final part in slide.body)
                    TextSpan(text: part.text, style: part.strong ? const TextStyle(fontWeight: FontWeight.w900) : null),
                ],
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body(15, weight: FontWeight.w700, height: 1.4, color: PageSlideCard._white),
            ),
          if (actions.isNotEmpty)
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [for (final (i, a) in actions.indexed) _Action(action: a, primary: i == 0)],
            ),
        ],
      ),
    );
  }
}

/// İlk buton sarı, ikincisi çerçeveli (sitedeki gibi); uzun etiket alt satıra iner.
class _Action extends StatelessWidget {
  const _Action({required this.action, required this.primary});

  final SlideAction action;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final radius = BorderRadius.circular(22);
    return Pressable(
      onTap: () => openLink(context, action.link),
      haptic: PressHaptic.light,
      borderRadius: radius,
      semanticLabel: action.label,
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: primary
              ? BoxDecoration(color: p.cta, borderRadius: radius)
              : BoxDecoration(
                  color: const Color(0x33000000),
                  borderRadius: radius,
                  border: Border.all(color: const Color(0xB3FFFFFF), width: 2),
                ),
          child: Text(
            action.label,
            textAlign: TextAlign.center,
            style: AppTypography.body(15, weight: FontWeight.w900, height: 1.25, color: primary ? p.onCta : PageSlideCard._white),
          ),
        ),
      ),
    );
  }
}
