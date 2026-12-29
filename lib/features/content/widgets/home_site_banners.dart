import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/utils/image_sizing.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/content/site_content.dart';
import '../../../l10n/l10n.dart';
import '../../home/home_links.dart';
import '../banner_scroll.dart';
import '../image_link_name.dart';
import '../optional_content.dart';
import '../view_model/home_site_content_view_model.dart';

/// Ana sayfa bannerlarının ViewModel'i ekran düzeyinde (sözleşme `mobil-banner.md` §2.5): KAYAR şeritler ve görseller
/// listede ([HomeSiteBanners]), SABIT ve GIZLENIR şeritler listenin üstünde ([HomePinnedStrips]) aynı yanıttan çizilir.
/// İçerik deposu kayıtlı değilse yalnız [child] çizilir.
class HomeSiteBannersScope extends StatefulWidget {
  const HomeSiteBannersScope({super.key, required this.child});

  final Widget child;

  /// Üstteki kapsamın ViewModel'i (bağımlılık kurmadan); kapsam yoksa `null`.
  static HomeBannersViewModel? maybeOf(BuildContext context) => context.getInheritedWidgetOfExactType<_BannersScope>()?.notifier;

  /// Listede (KAYAR) şerit var mı; şeritler gelince ya da kapatılınca [context] yeniden çizilir. Kapsam yoksa false.
  static bool hasScrollingStrips(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_BannersScope>()?.notifier?.scrollingStrips.isNotEmpty ?? false;

  @override
  State<HomeSiteBannersScope> createState() => _HomeSiteBannersScopeState();
}

class _HomeSiteBannersScopeState extends State<HomeSiteBannersScope> {
  HomeBannersViewModel? _vm;

  @override
  void initState() {
    super.initState();
    final repo = optionalContentRepository();
    if (repo != null) _vm = HomeBannersViewModel(repo)..load();
  }

  @override
  void dispose() {
    _vm?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => switch (_vm) {
    final vm? => _BannersScope(notifier: vm, child: widget.child),
    null => widget.child,
  };
}

class _BannersScope extends InheritedNotifier<HomeBannersViewModel> {
  const _BannersScope({required super.notifier, required super.child});
}

/// Panelden yönetilen ana sayfa bannerları (site `AppBanner` ile aynı uç): `UST_SERIT` ince duyuru şeridi, `GORSEL`
/// geniş görsel kart. Boşken ya da uç düşünce hiçbir şey çizilmez; stok görsel yok (ortak karar 0048).
/// [HomeSiteBannersScope] altındaysa yalnız KAYAR şeritleri çizer (SABIT/GIZLENIR [HomePinnedStrips]'te); değilse hepsini.
/// Ana sayfa şeritleri en üstte (selamın üstünde, site ve sözleşme §2.5: KAYAR şerit listenin ilk öğesi), görselleri
/// sayfanın sonunda çizer ([strips] / [images]): sitede görsel, panelin BANNER bloğunun yerinde (sayfa sonu) durur;
/// slider'ın altına konunca ikinci bir slider gibi görünüyordu.
class HomeSiteBanners extends StatefulWidget {
  const HomeSiteBanners({super.key, this.strips = true, this.images = true, this.padding = defaultPadding});

  static const defaultPadding = EdgeInsets.fromLTRB(20, 16, 20, 0);

  /// KAYAR üst şeritler (kapsam yoksa hepsi).
  final bool strips;

  /// `GORSEL` bannerlar.
  final bool images;

  /// Bölümün dış boşluğu; en üstte güvenli alanı da içerir.
  final EdgeInsets padding;

  @override
  State<HomeSiteBanners> createState() => _HomeSiteBannersState();
}

/// Ana sayfa listesi tembel: ekrandan çıkan bölüm atılır, geri kaydırınca yeniden kurulurdu (uç yeniden istenir,
/// bölüm yanıt gelene dek boş kalıp içerik zıplar). Bölüm ve ViewModel'i liste yaşadıkça canlı tutulur. Yalnız şerit
/// çizen bölüm [HomeSiteBannersScope] altında atılır: verisi kapsamda durur, kayan yazı görünmezken boşuna akmaz.
class _HomeSiteBannersState extends State<HomeSiteBanners> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => widget.images || HomeSiteBannersScope.maybeOf(context) == null;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final scoped = HomeSiteBannersScope.maybeOf(context);
    final body = _Body(scoped: scoped != null, strips: widget.strips, images: widget.images, padding: widget.padding);
    if (scoped != null) return ChangeNotifierProvider.value(value: scoped, child: body);
    final repo = optionalContentRepository();
    if (repo == null) return const SizedBox.shrink();
    return ChangeNotifierProvider(create: (_) => HomeBannersViewModel(repo)..load(), child: body);
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.scoped, required this.strips, required this.images, required this.padding});

  final bool scoped, strips, images;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<HomeBannersViewModel>();
    final strips = !this.strips ? const <SiteBanner>[] : (scoped ? vm.scrollingStrips : vm.strips);
    final images = this.images ? vm.images : const <SiteBanner>[];
    if (strips.isEmpty && images.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final b in strips) ...[_Strip(key: ValueKey(b.id), banner: b, onDismiss: () => vm.dismiss(b)), const SizedBox(height: AppSpacing.xs)],
          for (final b in images) ...[_ImageCard(banner: b, onDismiss: () => vm.dismiss(b)), const SizedBox(height: AppSpacing.sm)],
        ],
      ),
    );
  }
}

/// SABIT ve GIZLENIR üst şeritler (sözleşme `mobil-banner.md` §2.5, site `AppUstSeritler`): kaydırılan listenin dışında,
/// ekranın üstünde; liste onların altından başlar (üstüne binmez, üst güvenli alan şeritlerde). Önce GIZLENIR (aşağı
/// kaydırınca gizlenir, yukarı kaydırınca hemen döner; odak ya da ekran okuyucu açıkken gizlenmez), sonra SABIT (yerinde
/// kalır). Şerit gelip gitse de ağaç aynı kalır: liste yeniden kurulup kaydırma konumunu yitirmez.
class HomePinnedStrips extends StatefulWidget {
  const HomePinnedStrips({super.key, required this.builder});

  /// Kaydırılan içerik. Üst bölgede şerit varken `MediaQuery.padding.top` 0 gelir (güvenli alan şeritlerde).
  final WidgetBuilder builder;

  @override
  State<HomePinnedStrips> createState() => _HomePinnedStripsState();
}

class _HomePinnedStripsState extends State<HomePinnedStrips> {
  final _hidingKey = GlobalKey();
  bool _hidden = false, _focused = false;
  double _last = 0;

  bool _onScroll(ScrollUpdateNotification n) {
    final m = n.metrics;
    if (n.depth != 0 || m.axis != Axis.vertical) return false;
    // Alt uçtaki esnek geri sekme yön sayılmaz (gizlenince liste uzar; geri sekme şeridi yeniden açmasın).
    if (m.pixels > m.maxScrollExtent) {
      _last = m.maxScrollExtent;
      return false;
    }
    final top = _hidingKey.currentContext?.size?.height ?? 0;
    final focused = _focused || MediaQuery.accessibleNavigationOf(context);
    final next = BannerScroll.hidden(hidden: _hidden, previous: _last, current: m.pixels, top: top, focused: focused);
    // Kısa adımlar birikir: yön eşiği geçilene dek başlangıç noktası korunur.
    if ((m.pixels - _last).abs() >= BannerScroll.directionThreshold || m.pixels <= top) _last = m.pixels;
    if (next != _hidden) setState(() => _hidden = next);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.dependOnInheritedWidgetOfExactType<_BannersScope>()?.notifier;
    final hiding = vm?.hidingStrips ?? const <SiteBanner>[], fixed = vm?.fixedStrips ?? const <SiteBanner>[];
    final any = hiding.isNotEmpty || fixed.isNotEmpty;
    final hidden = _hidden && hiding.isNotEmpty;
    Widget slot(SiteBanner b) => Padding(
      padding: const EdgeInsets.fromLTRB(20, AppSpacing.xs, 20, 0),
      child: _Strip(key: ValueKey(b.id), banner: b, onDismiss: () => vm?.dismiss(b)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (any)
          Padding(
            key: const ValueKey('banner-pinned'),
            padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top, bottom: AppSpacing.xs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hiding.isNotEmpty)
                  Focus(
                    canRequestFocus: false,
                    skipTraversal: true,
                    onFocusChange: (f) => _focused = f,
                    child: ClipRect(
                      child: AnimatedAlign(
                        key: const ValueKey('banner-hiding'),
                        alignment: Alignment.bottomCenter,
                        heightFactor: hidden ? 0 : 1,
                        duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
                        curve: Curves.easeOut,
                        // Gizliyken ne dokunulur ne odaklanır ne okunur.
                        child: ExcludeSemantics(
                          excluding: hidden,
                          child: IgnorePointer(
                            ignoring: hidden,
                            child: ExcludeFocus(
                              excluding: hidden,
                              // Gizliyken kayan yazı da durur (kare üretmez).
                              child: TickerMode(
                                enabled: !hidden,
                                child: Column(
                                  key: _hidingKey,
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [for (final b in hiding) slot(b)],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                for (final b in fixed) slot(b),
              ],
            ),
          ),
        Expanded(
          key: const ValueKey('banner-scrolled'),
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: _onScroll,
            child: MediaQuery.removePadding(context: context, removeTop: any, child: Builder(builder: widget.builder)),
          ),
        ),
      ],
    );
  }
}

/// Tek üst şerit. Kayan yazıda (`kayanYazi`, site `AppUstSerit`) metin iki kez yan yana çizilir ve bir kopya boyu kayınca
/// kesintisiz döner; ekran okuyucu metni bir kez ve tam okur (kayan iz erişilebilirlikten gizli, UYARI'nın canlı bölgesi
/// aynı). Dokununca ya da durdur düğmesiyle durur (WCAG 2.2.2); hareketi azalt açıksa hiç kaymaz, metin tamamıyla
/// (gerekirse çok satır) görünür.
class _Strip extends StatefulWidget {
  const _Strip({super.key, required this.banner, required this.onDismiss});

  final SiteBanner banner;
  final VoidCallback onDismiss;

  /// Görünüme göre zemin, metin, simge rengi, simge ve ad (site `bannerGorunumu.ts`; renk tek başına anlam taşımaz).
  /// Dolgu üstündeki metin [AppPalette.onTile]: marka rengi değişse de dolgu bu metne göre AA açılır.
  static ({Color bg, Color fg, Color icon, String path, Color? border}) styleOf(AppPalette p, SiteBannerLook look) =>
      switch (look) {
        SiteBannerLook.info => (bg: p.primary, fg: p.onTile, icon: p.onTile, path: AppIcons.bell, border: null),
        SiteBannerLook.warning => (bg: p.warningSoft, fg: p.ink, icon: p.warningText, path: StripIcons.alert, border: p.warning),
        SiteBannerLook.test => (bg: p.secondary, fg: p.onTile, icon: p.onTile, path: StripIcons.flask, border: null),
      };

  static String labelOf(AppLocalizations l, SiteBannerLook look) => switch (look) {
    SiteBannerLook.info => l.icrBannerKindInfo,
    SiteBannerLook.warning => l.icrBannerKindWarning,
    SiteBannerLook.test => l.icrBannerKindTest,
  };

  @override
  State<_Strip> createState() => _StripState();
}

class _StripState extends State<_Strip> with SingleTickerProviderStateMixin {
  /// Durdurulan şeritler: listeden çıkıp geri kurulan şerit yeniden akmaya başlamaz (WCAG 2.2.2).
  static final _pausedIds = <String>{};

  AnimationController? _marquee;
  late bool _paused = _pausedIds.contains(banner.id);

  SiteBanner get banner => widget.banner;

  bool get _moving => banner.marquee && !context.reduceMotion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _Strip oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  /// Kayan yazı yalnız açıkken ve durdurulmamışken akar; hareketi azalt sonradan açılırsa durur.
  void _sync() {
    if (!_moving) {
      _marquee?.stop();
      return;
    }
    final c = _marquee ??= AnimationController(vsync: this);
    c.duration = BannerScroll.marqueeDuration(banner.text ?? '');
    if (_paused) {
      c.stop();
    } else if (!c.isAnimating) {
      c.repeat();
    }
  }

  void _toggle() {
    Haptics.selection();
    setState(() => _paused = !_paused);
    _paused ? _pausedIds.add(banner.id) : _pausedIds.remove(banner.id);
    _sync();
  }

  @override
  void dispose() {
    _marquee?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final look = _Strip.styleOf(p, banner.look);
    final kind = _Strip.labelOf(l, banner.look);
    final moving = _moving && _marquee != null;
    final warning = banner.look == SiteBannerLook.warning;
    final style = AppTypography.body(14, weight: FontWeight.w800, color: look.fg);
    final radius = BorderRadius.circular(AppRadii.md);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: Material(
        key: ValueKey('banner-strip-${banner.look.code}'),
        color: look.bg,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: look.border == null ? BorderSide.none : BorderSide(color: look.border!, width: 2),
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 4, 6),
          child: Row(
            children: [
              // Simgenin erişilebilir adı görünümün adıdır; metinden önce okunur.
              Semantics(
                label: kind,
                child: ExcludeSemantics(child: AppIcon(look.path, size: 18, color: look.icon, strokeWidth: 2.4)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  // UYARI canlı bölge: Android accessibilityLiveRegion=polite, iOS duyuru (site role="status").
                  child: moving
                      ? Semantics(
                          liveRegion: warning,
                          label: banner.text ?? '',
                          child: ExcludeSemantics(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: _toggle,
                              child: _MarqueeTrack(text: banner.text ?? '', style: style, animation: _marquee!),
                            ),
                          ),
                        )
                      : Semantics(liveRegion: warning, child: Text(banner.text ?? '', style: style)),
                ),
              ),
              if (banner.link != null)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: look.fg, minimumSize: const Size(AppSpacing.minTouch, AppSpacing.minTouch)),
                  onPressed: () {
                    Haptics.selection();
                    openLink(context, banner.link);
                  },
                  child: Text(
                    banner.linkLabel ?? l.icrBannerMore,
                    style: style.copyWith(decoration: TextDecoration.underline, decorationColor: look.fg),
                  ),
                ),
              if (moving)
                IconButton(
                  key: const ValueKey('banner-marquee-pause'),
                  tooltip: _paused ? l.icrBannerMarqueeResume : l.icrBannerMarqueePause,
                  onPressed: _toggle,
                  icon: AppIcon(_paused ? AppIcons.play : AppIcons.pause, size: 16, color: look.fg, strokeWidth: 2.6),
                ),
              if (banner.dismissible)
                IconButton(
                  tooltip: l.icrBannerDismiss,
                  onPressed: widget.onDismiss,
                  icon: AppIcon(AppIcons.close, size: 16, color: look.fg, strokeWidth: 2.6),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kayan yazı izi: metin tek satır, iki kopya arasında boşluk; [animation] 0→1 bir kopya boyu (sağdan sola, RTL'de
/// soldan sağa) kaydırır. İkinci kopya yalnız görseldir (ekran okuyucu metni üstteki etiketten okur).
class _MarqueeTrack extends StatelessWidget {
  const _MarqueeTrack({required this.text, required this.style, required this.animation});

  final String text;
  final TextStyle style;
  final Animation<double> animation;

  /// Site `pe-16` (4rem).
  static const gap = 64.0;

  @override
  Widget build(BuildContext context) {
    final dir = Directionality.of(context);
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: dir,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final unit = painter.width + gap, height = painter.height;
    painter.dispose();
    final sign = dir == TextDirection.rtl ? 1.0 : -1.0;
    Widget copy(Key key) => Text(text, key: key, style: style, maxLines: 1, softWrap: false);
    return SizedBox(
      key: const ValueKey('banner-marquee'),
      height: height,
      // Ayrı katman: her karede yalnız bu satır çizilir, sayfa zemini değil.
      child: RepaintBoundary(
        child: ClipRect(
          child: OverflowBox(
            alignment: AlignmentDirectional.centerStart,
            minWidth: 0,
            maxWidth: double.infinity,
            child: AnimatedBuilder(
              animation: animation,
              builder: (_, child) => Transform.translate(offset: Offset(sign * animation.value * unit, 0), child: child),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  copy(const ValueKey('banner-marquee-text')),
                  const SizedBox(width: gap),
                  copy(const ValueKey('banner-marquee-copy')),
                  const SizedBox(width: gap),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Şerit görünümü simgeleri (24×24, çizgi): ünlem üçgeni (UYARI) ve deney şişesi (TEST).
abstract final class StripIcons {
  static const alert = 'M10.3 3.9 1.8 18a2 2 0 0 0 1.7 3h17a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0zM12 9v4M12 17h.01';
  static const flask = 'M10 2v7.5L4.7 19.6A1.6 1.6 0 0 0 6.1 22h11.8a1.6 1.6 0 0 0 1.4-2.4L14 9.5V2M8.5 2h7M7 16h10';
}

class _ImageCard extends StatelessWidget {
  const _ImageCard({required this.banner, required this.onDismiss});

  final SiteBanner banner;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final link = banner.link;
    // Alt metin yoksa görsel adsız kalmaz: metni, o da boşsa bağlantının gittiği yer; bağlantısızda "Duyuru"
    // (sözleşme `mobil-banner.md` §1; WCAG 1.1.1, 2.4.4).
    final label =
        banner.imageAlt ??
        banner.text ??
        switch (banner.linkAddress) {
          final address? when link != null => imageLinkName(l, address),
          _ => banner.linkLabel ?? (link != null ? l.icrBannerMore : l.icrBannerRegion),
        };
    // Sitedeki gibi kendi oranında, kırpılmadan (site `UiGorsel dogal`): ince afiş 16:7'ye büyütülüp slayta benzemez.
    // Yüklenene dek ince bir yer tutulur; yüklenemezse kart hiç yer kaplamaz.
    final image = ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: CachedNetworkImage(
        imageUrl: banner.imageUrl!,
        width: double.infinity,
        fit: BoxFit.fitWidth,
        memCacheWidth: imageCacheWidth(context),
        placeholder: (_, _) => AspectRatio(aspectRatio: 4, child: ColoredBox(color: p.sf2)),
        errorWidget: (_, _, _) => const SizedBox.shrink(),
      ),
    );
    return Stack(
      children: [
        if (link == null)
          Semantics(image: true, label: label, excludeSemantics: true, child: image)
        else
          Pressable(
            onTap: () => openLink(context, link),
            haptic: PressHaptic.selection,
            borderRadius: BorderRadius.circular(AppRadii.card),
            // Fotoğraf üstünde örtü açık renkte ki basış görünsün.
            overlayColor: p.paper,
            semanticLabel: label,
            child: Semantics(image: true, excludeSemantics: true, child: image),
          ),
        if (banner.dismissible)
          PositionedDirectional(
            top: 4,
            end: 4,
            child: IconButton(
              tooltip: l.icrBannerDismiss,
              style: IconButton.styleFrom(backgroundColor: p.paper.withValues(alpha: .88)),
              onPressed: onDismiss,
              // Beyaz zeminde koyu temada da koyu ikon (WCAG 1.4.11).
              icon: AppIcon(AppIcons.close, size: 16, color: p.onTile, strokeWidth: 2.6),
            ),
          ),
      ],
    );
  }
}
