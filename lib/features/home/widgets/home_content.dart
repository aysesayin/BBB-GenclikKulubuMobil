import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/content/slider_paths.dart';
import '../../../core/session/child_access_controller.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/home/home_feed.dart';
import '../../../data/models/home/home_layout.dart';
import '../../content/widgets/home_news_section.dart';
import '../../content/widgets/home_site_banners.dart';
import '../../content/widgets/page_top_slider.dart';
import '../../theme_strip/theme_strip_controller.dart';
import '../../theme_strip/widgets/home_theme_strip.dart';
import '../home_layout_controller.dart';
import '../view_model/home_view_model.dart';
import 'home_banner_carousel.dart';
import 'home_deals.dart';
import 'home_easy_content.dart';
import 'home_empty_card.dart';
import 'home_events.dart';
import 'home_header.dart';
import 'home_nearby_league.dart';
import 'home_projects.dart';
import 'home_shortcuts.dart';
import 'home_stories.dart';
import 'home_tasks.dart';

/// B1 içerik: başlık + arama + hikâyeler + paneldeki sırayla öbür bloklar; slider "Bugünün Görevleri"nin hemen altında.
/// Blob zemini sabit kalır. Verisi olmayan blok çizilmez. Panelde Keşfet düzeni kaydedildiyse ([HomeLayout]) alanların
/// sırası, açık/kapalı oluşu ve kimin göreceği oradan gelir.
/// Kolay Modda [HomeEasyContent] çizilir.
class HomeContent extends StatefulWidget {
  const HomeContent({
    super.key,
    required this.feed,
    required this.greeting,
    required this.offline,
    required this.onRefresh,
    this.pending = const {},
  });

  final HomeFeed feed;
  final HomeGreeting greeting;
  final bool offline;
  final Future<void> Function() onRefresh;

  /// Akışa yetişmeyen, hâlâ beklenen ek bölümler ([HomeViewModel.pending]).
  final Set<HomeSection> pending;

  @override
  State<HomeContent> createState() => _HomeContentState();
}

class _HomeContentState extends State<HomeContent> {
  /// Ana sayfaya atanan sayfa üstü slider çiziliyor mu; belli olana dek null. Ekranda en çok bir slider olur: varsa
  /// banner karuseli çizilmez, belli olmadan da çizilmez ki belirip kaybolmasın.
  bool? _topSlider;

  /// Panelden yönetilen Keşfet düzeni; kayıtlı değilse (mock sunucu, testler) null.
  final HomeLayoutController? _layouts = optionalHomeLayoutController();

  /// Kapatılan kısayollar çıkarılmış akış.
  HomeFeed get feed => switch (_layouts?.layout) {
    final layout? => widget.feed.copyWith(shortcuts: layout.shortcutsOf(widget.feed.shortcuts)),
    null => widget.feed,
  };
  HomeGreeting get greeting => widget.greeting;
  bool get offline => widget.offline;

  /// Aşağı çekip yenileyince düzen ve kutlama şeridi de yeniden okunur (beklenmez).
  Future<void> onRefresh() {
    _layouts?.load();
    optionalThemeStripController()?.refresh(reveal: true);
    return widget.onRefresh();
  }

  @override
  void initState() {
    super.initState();
    _layouts?.addListener(_onLayout);
    _layouts?.load();
  }

  @override
  void dispose() {
    _layouts?.removeListener(_onLayout);
    super.dispose();
  }

  void _onLayout() {
    if (mounted) setState(() {});
  }

  /// Panel düzenindeki [areas] sırasıyla satırlar (şerit hariç: o hep en üstte). Slider yoksa yerinde banner karuseli
  /// çizilir. Verisi olmayan ([blocks] içinde olmayan) blok çizilmez.
  List<Widget> _layoutRows(List<HomeArea> areas, List<HomeBlock> blocks) {
    Iterable<Widget> block(HomeBlock b) => blocks.contains(b) ? _rows([b]) : const [];
    final rows = <Widget>[];
    for (final area in areas) {
      rows.addAll(switch (area) {
        HomeArea.strip => const <Widget>[],
        HomeArea.stories =>
          blocks.contains(HomeBlock.stories)
              ? [_block(HomeBlock.stories)]
              : [if (widget.pending.contains(HomeSection.stories)) const HomeStoriesSkeleton()],
        HomeArea.tasks => block(HomeBlock.tasks),
        HomeArea.slider => [
          PageTopSlider(
            SliderPaths.home,
            key: const ValueKey(SliderPaths.home),
            margin: EdgeInsets.fromLTRB(20, rows.isEmpty ? 12 : 18, 20, 0),
            onShown: (shown) => setState(() => _topSlider = shown),
          ),
          ...block(HomeBlock.banners),
        ],
        HomeArea.shortcuts => block(HomeBlock.shortcuts),
        HomeArea.projects => block(HomeBlock.projects),
        HomeArea.deals => block(HomeBlock.deals),
        HomeArea.events => block(HomeBlock.events),
        HomeArea.nearby => block(HomeBlock.nearby),
        HomeArea.league => block(HomeBlock.league),
        HomeArea.news => const [HomeNewsSection(key: ValueKey('news'))],
        HomeArea.image => const [HomeSiteBanners(key: ValueKey('banners'), strips: false)],
      });
    }
    return rows;
  }

  Widget _block(HomeBlock b) => switch (b) {
    HomeBlock.stories => HomeStories(stories: feed.stories),
    HomeBlock.tasks => HomeTasks(tasks: feed.tasks),
    HomeBlock.banners => HomeBannerCarousel(banners: feed.banners),
    HomeBlock.shortcuts => HomeShortcuts(items: feed.shortcuts),
    HomeBlock.projects => HomeProjects(projects: feed.projects),
    HomeBlock.deals => HomeDeals(deals: feed.deals),
    HomeBlock.events => HomeEvents(events: feed.events),
    HomeBlock.nearby => HomeNearbyCard(nearby: feed.nearby!, onLocated: onRefresh),
    HomeBlock.league => HomeLeagueCard(league: feed.league!),
  };

  /// Anahtarlar: sonradan gelen bölüm araya girince ötekiler baştan kurulmaz.
  Iterable<Widget> _rows(Iterable<HomeBlock> blocks) => [
    for (final b in blocks)
      if (b != HomeBlock.banners || _topSlider == false) KeyedSubtree(key: ValueKey(b), child: _block(b)),
  ];

  @override
  Widget build(BuildContext context) {
    final feed = this.feed;
    if (context.easyMode) return HomeEasyContent(feed: feed, greeting: greeting, offline: offline, onRefresh: onRefresh);
    final access = ChildAccessScope.of(context);
    final member = context.select<SessionController?, bool>((s) => s?.isAuthenticated ?? false);
    // Panel düzeni: null → uygulamanın kendi sırası (aşağıdaki sabit yerleşim).
    final areas = _layouts?.layout?.areasFor(member: member);
    // Şerit kapalıysa (ya da bu kişiye gösterilmiyorsa) sabit ve kayan şeritlerin hiçbiri çizilmez.
    final stripsOn = areas?.contains(HomeArea.strip) ?? true;
    Widget pinned(WidgetBuilder builder) => stripsOn ? HomePinnedStrips(builder: builder) : Builder(builder: builder);
    return BlobBackground(
      blobOpacity: tabBlobOpacity,
      // Site bannerları tek uçtan: SABIT/GIZLENIR şeritler listenin üstünde, KAYAR şeritler ve görseller listede.
      child: HomeSiteBannersScope(
        child: pinned(
          (context) {
            // Üstte sabit şerit varsa güvenli alan onlarda; liste üst boşluğu 0 alır.
            final pad = MediaQuery.paddingOf(context);
            // Panelden yönetilen site bannerları (kendi uçlarından; boşsa çizilmez): KAYAR şeritler sitedeki gibi en
            // üstte, selamın üstünde; görseller sayfanın sonunda (slider'ın altında ikinci slider gibi durmasın).
            // Üstte bir şey varsa güvenli alan onda, başlık yalnız kendi boşluğunu alır.
            final strips = stripsOn && HomeSiteBannersScope.hasScrollingStrips(context);
            final blocks = HomeViewModel.blocksOf(feed, access: access);
            // Slider görevlerin hemen altında; görev yoksa (misafir, hepsi bitti) hikâyelerin altında.
            final rest = blocks.where((b) => b != HomeBlock.stories).toList();
            final aboveSlider = rest.indexOf(HomeBlock.tasks) + 1;
            return RefreshIndicator(
              onRefresh: onRefresh,
              color: context.palette.teal,
              edgeOffset: pad.top,
              child: ListView(
                padding: EdgeInsets.only(bottom: AppSpacing.tabBarHeight + pad.bottom),
                children: [
                  if (offline) OfflineBanner(margin: EdgeInsets.fromLTRB(16, pad.top + 8, 16, 0)),
                  if (stripsOn)
                    HomeSiteBanners(images: false, padding: EdgeInsets.fromLTRB(20, offline ? 8 : pad.top + 8, 20, 0)),
                  HomeHeader(feed: feed, greeting: greeting, topInset: offline || strips ? 12 : null),
                  const HomeThemeStrip(),
                  const HomeSearchField(),
                  if (areas != null)
                    ..._layoutRows(areas, blocks)
                  // Hikâyeler hep aramanın altında. Geç kalırlarsa yerleri iskeletle tutulur: gelince sayfa aşağı kaymaz.
                  else if (blocks.contains(HomeBlock.stories))
                    _block(HomeBlock.stories)
                  else if (widget.pending.contains(HomeSection.stories))
                    const HomeStoriesSkeleton(),
                  if (areas == null) ...[
                    ..._rows(rest.take(aboveSlider)),
                    PageTopSlider(
                      SliderPaths.home,
                      key: const ValueKey(SliderPaths.home),
                      margin: EdgeInsets.fromLTRB(20, aboveSlider > 0 ? 18 : 12, 20, 0), // kartların gölgesine yapışmasın
                      onShown: (shown) => setState(() => _topSlider = shown),
                    ),
                    ..._rows(rest.skip(aboveSlider)),
                    const HomeNewsSection(key: ValueKey('news')),
                    const HomeSiteBanners(key: ValueKey('banners'), strips: false),
                  ],
                  if (_topSlider != true && widget.pending.isEmpty && HomeViewModel.hasNoContent(feed, access: access))
                    const HomeEmptyCard(),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
