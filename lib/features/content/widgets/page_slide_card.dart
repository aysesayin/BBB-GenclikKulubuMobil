import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/utils/image_sizing.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/content/page_slider.dart';
import '../../../data/models/home/app_link.dart';
import '../../../data/models/profile/child_access.dart';
import '../../../l10n/l10n.dart';
import '../../home/hero_tones.dart';
import '../../home/home_links.dart';
import '../image_link_name.dart';

typedef SlideAction = ({String label, AppLink link});

/// Slaydın bu kişiye çizilecek hâli: açabildiği butonlar ve (yazısız slaytta) görselin bağlantısı.
typedef SlideItem = ({PageSlide slide, List<SlideAction> actions, SlideTarget? target});

/// Bu kişiye kapalı bölüme (ör. BU'AN) giden bağlantı mı.
bool isSlideLinkHidden(AppLink link, ChildAccess access) => link.type != 'web' && isHiddenRoute(routeForLink(link), access);

/// Kapalı bölüme giden buton ve görsel bağlantısı çizilmez. Girişli kişide ([member]) üyelik butonu düşer, üyeliğe
/// giden görsel sitedeki gibi Hesabım'ı açar. [campaign] (`gorunum: B`): yalnız ilk buton.
SlideItem slideItemFor(PageSlide s, {required bool member, required ChildAccess access, bool campaign = false}) {
  final target = switch (s.imageTarget) {
    (address: _, link: AppLink(type: 'register')) when member => (address: '/hesabim', link: const AppLink(type: 'profile')),
    final t => t,
  };
  return (
    slide: s,
    actions: [
      for (final a in campaign ? s.actions.take(1) : s.actions)
        if (!isSlideLinkHidden(a.link, access) && !(member && a.link.type == 'register')) a,
    ],
    target: target == null || isSlideLinkHidden(target.link, access) ? null : target,
  );
}

/// Slaytın adı: sekme ya da başlık, ikisi de boşsa "Slayt 2".
String slideName(AppLocalizations l, String name, int index) => name.isEmpty ? l.icrSlideName(index + 1) : name;

/// Göstergedeki noktanın adı (site `anasayfa.hero.gosterge`): "2. slayt: Havuzlar", adsızda "Slayt 2".
String slideDotLabel(AppLocalizations l, String name, int index) =>
    name.isEmpty ? l.icrSlideName(index + 1) : l.icrSlideDot(index + 1, name);

/// Sayfa üstü slider'ın kartı, sitenin telefondaki kısa boyu: tonun zemini (görsel girildiyse zeminde görsel) ve koyu
/// örtü üstünde etiket, başlık, en çok iki satır metin, en çok iki buton. Çizim / hazır görsel yok (karar 0048).
/// Bütün slaytların metni aynı hücrede durur, etkin olmayanlar gizlidir: kart en uzun slayda göre açılır, slayt
/// değişince alttaki içerik kaymaz.
///
/// Yazısız slayt ([PageSlide.imageOnly]) örtüsüz ve kırpılmadan çizilir: çerçeve sitedeki oranda ([imageAspect]),
/// başka oranlı görselin kenarında tonun zemini kalır. Butonlar görselin altında, [campaign]'de üstünde durur. Yazılı slaytla karışıksa
/// görsel kartın bütün yüksekliğini alır. Ana sayfa karuseli başlıksız slaydı aynı kartla çizer ([fitted]).
class PageSlideCard extends StatelessWidget {
  const PageSlideCard({super.key, required this.slides, required this.index, this.radius = AppRadii.card, this.fitted = false, this.campaign = false, this.firstNumber = 0});

  final List<SlideItem> slides;
  final int index;
  final double radius;

  /// Yüksekliği dışarıdan verilen kart (karusel): sığmayan metin ve butonlar taşmaz, küçülür.
  final bool fitted;

  /// Sitedeki `gorunum: B`: yazısız slaydın butonu görselin üstünde, altta ve başta durur.
  final bool campaign;

  /// İlk slaydın karuseldeki sırası (adsız slaytın "Slayt 2" adı için).
  final int firstNumber;

  static const _white = Color(0xFFFFFFFF);

  /// Yazısız görselin en büyük yüksekliği (site `max-h-[320px]`): geniş ekranda ekranı kaplamasın.
  static const _maxImageHeight = 320.0;

  /// Butonlu (ya da yazılı slaytla karışık) kampanyada en az yükseklik (site `min-h-[220px]`).
  static const _minCampaignHeight = 220.0;

  /// Sitedeki çerçeve oranı: telefona ayrı görsel girildiyse 800×500, değilse 1400×560.
  static double imageAspect(Iterable<PageSlide> slides) => slides.any((s) => s.imageOnly && s.ownMobileImage) ? 800 / 500 : 1400 / 560;

  @override
  Widget build(BuildContext context) {
    if (fitted || slides.any((s) => s.slide.imageOnly)) return _stretched(context);
    final active = slides[index].slide;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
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

  /// Slaytlar kartın bütün yüksekliğini alır (yükseklik en uzun slayttan ya da dışarıdan): yazısız görsel yazılı
  /// slayttan alçak kalıp ortada yüzmesin.
  Widget _stretched(BuildContext context) {
    final l = context.l10n;
    final aspect = imageAspect(slides.map((s) => s.slide));
    // Hepsi butonsuz görselse kart görselin oranındadır, boş şerit kalmaz.
    final overlay = campaign && slides.any((s) => !s.slide.imageOnly || s.actions.isNotEmpty);
    Widget text(SlideItem s) {
      final child = _SlideText(slide: s.slide, actions: s.actions);
      return Align(alignment: AlignmentDirectional.centerStart, child: fitted ? _ShrinkToFit(child: child) : child);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: IntrinsicHeight(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 450),
                child: _Background(key: ValueKey(index), slide: slides[index].slide),
              ),
            ),
            for (final (i, s) in slides.indexed)
              Visibility(
                visible: i == index,
                maintainState: true,
                maintainAnimation: true,
                maintainSize: true,
                child: s.slide.imageOnly && overlay
                    ? _OverlaidImageSlide(item: s, name: slideName(l, s.slide.name, firstNumber + i), active: i == index, fitted: fitted)
                    : s.slide.imageOnly
                    ? _ImageSlide(
                        item: s,
                        name: slideName(l, s.slide.name, firstNumber + i),
                        aspect: aspect,
                        // Sırası gelmeyen slaydın yalnız yeri tutulur, görseli yüklenmez.
                        active: i == index,
                        fitted: fitted,
                      )
                    : text(s),
              ),
          ],
        ),
      ),
    );
  }
}

/// Sabit yükseklikte sığmayan içeriği genişliğini koruyarak küçültür.
class _ShrinkToFit extends StatelessWidget {
  const _ShrinkToFit({required this.child, this.alignment = AlignmentDirectional.centerStart});

  final Widget child;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: SizedBox(width: c.maxWidth, child: child),
    ),
  );
}

/// Yazısız slaydın görseli, tamamı görünür; bağlantısı varsa bütünü dokunulur.
class _SlideImage extends StatelessWidget {
  const _SlideImage({required this.item, required this.name, required this.active});

  final SlideItem item;
  final String name;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final target = item.target;
    final alt = item.slide.imageAlt;
    final picture = !active
        ? const SizedBox.expand()
        : CachedNetworkImage(
            imageUrl: item.slide.imageUrl!,
            fit: BoxFit.contain,
            width: double.infinity,
            height: double.infinity,
            memCacheWidth: imageCacheWidth(context),
            errorWidget: (_, _, _) => const SizedBox.shrink(),
          );
    return target == null
        ? Semantics(image: true, label: alt ?? name, excludeSemantics: true, child: picture)
        : Pressable(
            onTap: () => openLink(context, target.link),
            haptic: PressHaptic.selection,
            scale: PressScale.none,
            // Fotoğraf üstünde örtü açık renkte ki basış görünsün.
            overlayColor: context.palette.paper,
            semanticLabel: imageLinkName(context.l10n, target.address, alt: alt),
            child: ExcludeSemantics(child: picture),
          );
  }
}

/// Kampanya görünümünde yazısız slayt: tek buton görselin üstünde, sitedeki yerinde (altta, başta). Butonun dışında
/// kalan her yer görselin bağlantısını açar.
class _OverlaidImageSlide extends StatelessWidget {
  const _OverlaidImageSlide({required this.item, required this.name, required this.active, required this.fitted});

  final SlideItem item;
  final String name;
  final bool active, fitted;

  @override
  Widget build(BuildContext context) {
    final action = item.actions.firstOrNull;
    final button = action == null
        ? const SizedBox.shrink()
        : Align(
            alignment: AlignmentDirectional.bottomStart,
            heightFactor: fitted ? 1 : null,
            child: _Action(action: action, primary: true, onImage: true),
          );
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: fitted ? 0 : PageSlideCard._minCampaignHeight),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(child: _SlideImage(item: item, name: name, active: active)),
          Padding(
            // Site `px-16`, sayfa üstünde `pb-14`, ana sayfada `pb-10`.
            padding: EdgeInsets.fromLTRB(64, fitted ? 12 : 16, 64, fitted ? 40 : 56),
            child: fitted ? _ShrinkToFit(alignment: AlignmentDirectional.bottomStart, child: button) : button,
          ),
        ],
      ),
    );
  }
}

/// Yazısız slayt: görsel ve altında kendi zeminli butonlar.
class _ImageSlide extends StatelessWidget {
  const _ImageSlide({required this.item, required this.name, required this.aspect, required this.active, required this.fitted});

  final SlideItem item;
  final String name;
  final double aspect;
  final bool active, fitted;

  @override
  Widget build(BuildContext context) {
    final image = _SlideImage(item: item, name: name, active: active);
    final actions = item.actions.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
            child: Center(
              heightFactor: 1,
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 10,
                children: [for (final (i, a) in item.actions.indexed) _Action(action: a, primary: i == 0, onImage: true)],
              ),
            ),
          );
    if (fitted) {
      return LayoutBuilder(
        builder: (_, c) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: image),
            // Büyük yazıda butonlar görseli yok etmesin.
            if (actions != null)
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: c.maxHeight * .45),
                child: _ShrinkToFit(alignment: Alignment.center, child: actions),
              ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: PageSlideCard._maxImageHeight),
            child: AspectRatio(aspectRatio: aspect, child: image),
          ),
        ),
        ?actions,
      ],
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
        // Yazısız slaytta karartma yok; görseli [_ImageSlide] çizer.
        if (!slide.imageOnly) const ColoredBox(color: heroScrim),
        if (url != null && !slide.imageOnly)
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
          if (slide.title.isNotEmpty)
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
  const _Action({required this.action, required this.primary, this.onImage = false});

  final SlideAction action;
  final bool primary;

  /// Yazısız slaytta örtü yok: çerçeveli buton da kendi koyu zeminini taşır (site `bg-black/60`).
  final bool onImage;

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
                  color: onImage ? const Color(0x99000000) : const Color(0x33000000),
                  borderRadius: radius,
                  border: Border.all(color: const Color(0xB3FFFFFF), width: 2),
                ),
          child: UnbrokenText(
            action.label,
            textAlign: TextAlign.center,
            style: AppTypography.body(15, weight: FontWeight.w900, height: 1.25, color: primary ? p.onCta : PageSlideCard._white),
          ),
        ),
      ),
    );
  }
}
