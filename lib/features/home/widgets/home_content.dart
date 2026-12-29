import 'package:flutter/material.dart';

import '../../../core/content/slider_paths.dart';
import '../../../core/session/child_access_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/ui_prefs_controller.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/home/home_feed.dart';
import '../../content/widgets/home_news_section.dart';
import '../../content/widgets/home_site_banners.dart';
import '../../content/widgets/page_top_slider.dart';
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
/// Blob zemini sabit kalır. Verisi olmayan blok çizilmez.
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

  HomeFeed get feed => widget.feed;
  HomeGreeting get greeting => widget.greeting;
  bool get offline => widget.offline;
  Future<void> Function() get onRefresh => widget.onRefresh;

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
    if (context.easyMode) return HomeEasyContent(feed: feed, greeting: greeting, offline: offline, onRefresh: onRefresh);
    final access = ChildAccessScope.of(context);
    return BlobBackground(
      blobOpacity: tabBlobOpacity,
      // Site bannerları tek uçtan: SABIT/GIZLENIR şeritler listenin üstünde, KAYAR şeritler ve görseller listede.
      child: HomeSiteBannersScope(
        child: HomePinnedStrips(
          builder: (context) {
            // Üstte sabit şerit varsa güvenli alan onlarda; liste üst boşluğu 0 alır.
            final pad = MediaQuery.paddingOf(context);
            // Panelden yönetilen site bannerları (kendi uçlarından; boşsa çizilmez): KAYAR şeritler sitedeki gibi en
            // üstte, selamın üstünde; görseller sayfanın sonunda (slider'ın altında ikinci slider gibi durmasın).
            // Üstte bir şey varsa güvenli alan onda, başlık yalnız kendi boşluğunu alır.
            final strips = HomeSiteBannersScope.hasScrollingStrips(context);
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
                  HomeSiteBanners(images: false, padding: EdgeInsets.fromLTRB(20, offline ? 8 : pad.top + 8, 20, 0)),
                  HomeHeader(feed: feed, greeting: greeting, topInset: offline || strips ? 12 : null),
                  const HomeSearchField(),
                  // Hikâyeler hep aramanın altında. Geç kalırlarsa yerleri iskeletle tutulur: gelince sayfa aşağı kaymaz.
                  if (blocks.contains(HomeBlock.stories))
                    _block(HomeBlock.stories)
                  else if (widget.pending.contains(HomeSection.stories))
                    const HomeStoriesSkeleton(),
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
