// Ekranların iOS (393×852) ve Android (360×800) boyutlarında, açık/koyu temada
// hatasız (taşma / SVG / düzen istisnası olmadan) çizildiğini doğrular.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/content/page_slider.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_feed.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_items.dart';
import 'package:bbb_genclik_kulubu_app/data/models/notifications/app_notification.dart';
import 'package:bbb_genclik_kulubu_app/data/models/search/search_response.dart';
import 'package:bbb_genclik_kulubu_app/data/models/search/search_result.dart';
import 'package:bbb_genclik_kulubu_app/data/models/stories/story.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/content_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/home_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/notification_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/search_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/story_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_home_service.dart';
import 'package:bbb_genclik_kulubu_app/features/content/widgets/page_slide_card.dart';
import 'package:bbb_genclik_kulubu_app/features/content/widgets/page_top_slider.dart';
import 'package:bbb_genclik_kulubu_app/features/home/view/home_view.dart';
import 'package:bbb_genclik_kulubu_app/features/home/view_model/home_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_banner_carousel.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_content.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_easy_content.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_empty_card.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_header.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_nearby_league.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_nearby_map.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_shortcuts.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_skeleton.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_stories.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_story_ring.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_tasks.dart';
import 'package:bbb_genclik_kulubu_app/features/map/location/location_provider.dart';
import 'package:bbb_genclik_kulubu_app/features/notifications/view/notifications_view.dart';
import 'package:bbb_genclik_kulubu_app/features/search/view/search_view.dart';
import 'package:bbb_genclik_kulubu_app/features/stories/story_events.dart';
import 'package:bbb_genclik_kulubu_app/features/stories/view/story_view.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Content extends Mock implements ContentRepository {}

class _Home extends Mock implements HomeRepository {}

class _Notif extends Mock implements NotificationRepository {}

class _Search extends Mock implements SearchRepository {}

class _Story extends Mock implements StoryRepository {}

class _Session extends Mock implements SessionController {}

Map<String, dynamic> _data(String file) =>
    (jsonDecode(File('assets/mock/$file').readAsStringSync()) as Map<String, dynamic>)['data'] as Map<String, dynamic>;

/// Mock `search.json` sorguya göre süzülüp gruplanır (canlı `GET arama` gibi).
SearchResponse _searchResponse(String query) {
  final q = query.trim().toLowerCase();
  final groups = <String, List<SearchResult>>{};
  for (final i in _items('search.json', SearchResult.fromJson).where((e) => '${e.title} ${e.subtitle}'.toLowerCase().contains(q))) {
    groups.putIfAbsent(SearchCategories.of(i), () => []).add(i);
  }
  return SearchResponse(groups: [for (final e in groups.entries) SearchGroupData(category: e.key, total: e.value.length, items: e.value)]);
}

List<T> _items<T>(String file, T Function(Map<String, dynamic>) f) =>
    (_data(file)['items'] as List).map((e) => f(e as Map<String, dynamic>)).toList();

late CacheStore _cache;

/// Kolay Mod anahtarı: [easy] true → UiPrefsController açık (metin ölçeği uygulamada app.dart yapar).
Widget _app(Widget child, {required bool dark, bool easy = false}) => ChangeNotifierProvider<UiPrefsController>(
  create: (_) => UiPrefsController(_cache)..setEasyMode(easy),
  child: MaterialApp(
    theme: dark ? AppTheme.dark : AppTheme.light,
    locale: const Locale('tr'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(body: child),
  ),
);

const _sizes = [Size(393, 852), Size(360, 800)];

Future<void> _forEachVariant(WidgetTester tester, Future<void> Function(bool dark) body) async {
  for (final size in _sizes) {
    for (final dark in [false, true]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await body(dark);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  }
  tester.view.reset();
}

void main() {
  final feed = HomeFeed.fromJson(_data('home.json'));

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    _cache = await CacheStore.create();
    await initializeDateFormatting('tr');
    // Gerçek yazı tipleri: taşma ölçümleri tasarımdakiyle aynı olsun (Ahem daha geniştir).
    for (final (family, weights) in [
      ('Nunito', [600, 700, 800, 900]),
      ('Baloo2', [800]),
    ]) {
      final loader = FontLoader(family);
      for (final w in weights) {
        loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$family-$w.ttf').readAsBytesSync())));
      }
      await loader.load();
    }
    registerFallbackValue(NotificationCategory.earn);
    final home = _Home(), notif = _Notif(), search = _Search(), story = _Story();
    when(home.fetchHome).thenAnswer((_) async => const Failure(NetworkException()));
    when(
      () => notif.list(category: any(named: 'category')),
    ).thenAnswer((_) async => Success(_items('notifications.json', AppNotification.fromJson)));
    when(notif.readAll).thenAnswer((_) async => const Success<void>(null));
    when(() => search.search(any())).thenAnswer((_) async => Success(_items('search.json', SearchResult.fromJson)));
    when(
      () => search.grouped(any(), category: any(named: 'category'), offset: any(named: 'offset'), countAsPage: any(named: 'countAsPage')),
    ).thenAnswer((i) async => Success(_searchResponse(i.positionalArguments.first as String)));
    when(
      () => search.reportClick(query: any(named: 'query'), category: any(named: 'category'), countAsPage: any(named: 'countAsPage')),
    ).thenAnswer((_) async {});
    when(search.popularTags).thenAnswer((_) async => const Success(['Teleferik', 'Konser', 'Kamp', 'YKS', 'Ücretsiz']));
    when(search.recentSearches).thenReturn(['Yüzme kursu', 'Kitap indirimi']);
    when(() => search.addRecent(any())).thenAnswer((_) async => ['Teleferik']);
    when(() => story.detail(any())).thenAnswer((_) async => Success(Story.fromJson(_data('stories._.json'))));
    when(() => story.markSeen(any(), any())).thenAnswer((_) async => const Success<void>(null));
    sl
      ..registerSingleton<HomeRepository>(home)
      ..registerSingleton<NotificationRepository>(notif)
      ..registerSingleton<SearchRepository>(search)
      ..registerSingleton<StoryRepository>(story);
  });

  testWidgets('B1 Keşfet içerik (uzun ekran, tüm bloklar)', (tester) async {
    await _forEachVariant(tester, (dark) async {
      tester.view.physicalSize = Size(tester.view.physicalSize.width, 2600);
      await tester.pumpWidget(
        _app(
          HomeContent(feed: feed, greeting: HomeGreeting.morning, offline: dark, onRefresh: () async {}),
          dark: dark,
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Ayşe'), findsOneWidget);
      expect(find.byType(BuanBalanceChip), findsOneWidget);
      expect(find.byType(StreakChip), findsOneWidget, reason: 'seri çipi dar ekranda da başlıkta (10 Ara 2026)');
      expect(find.byType(HomeEasyContent), findsNothing);
      expect(find.text('Bugünün Görevleri'), findsOneWidget);
      expect(find.text('Haftalık Lig · Gümüş'), findsOneWidget);
      // Yakınındaki Yerler (A1d): en yakın üç yer kategorisi yazılı hapla, en yakının mesafesi ve yol tarifi.
      for (final s in ['Gençlik merkezi', 'Spor tesisi', 'Okçuluk', '+5 yer', '650 m uzakta']) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      expect(find.byType(HomeNearbyIcon), findsNWidgets(3));
      expect(find.bySemanticsLabel('Yol tarifi al'), findsOneWidget);
      expect(find.text('14. sıradasın · sezon 2g 14s sonra biter'), findsOneWidget);
    });
  });

  testWidgets('B1 Keşfet — ana sayfaya atanan slider varsa banner karuselinin yerini alır, yoksa karusel kalır', (tester) async {
    tester.view.physicalSize = const Size(393, 5200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final content = _Content();
    sl.registerSingleton<ContentRepository>(content);
    addTearDown(() => sl.unregister<ContentRepository>());
    when(content.banners).thenAnswer((_) async => const Success([]));
    when(() => content.news(limit: any(named: 'limit'))).thenAnswer((_) async => const Success([]));
    for (final slider in [const PageSlider(slides: [PageSlide(title: 'Kampanya')], campaign: true), null]) {
      when(() => content.pageSlider('ekran:anasayfa')).thenAnswer((_) async => Success(slider));
      await tester.pumpWidget(
        _app(HomeContent(feed: feed, greeting: HomeGreeting.day, offline: false, onRefresh: () async {}), dark: false),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(PageSlideCard), slider == null ? findsNothing : findsOneWidget);
      expect(find.byType(HomeBannerCarousel), slider == null ? findsOneWidget : findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('B1 Keşfet — slider görevlerin hemen altında; görev yoksa hikâyelerin altında, yenilenince baştan kurulmaz', (tester) async {
    tester.view.physicalSize = const Size(393, 5200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final content = _Content();
    sl.registerSingleton<ContentRepository>(content);
    addTearDown(() => sl.unregister<ContentRepository>());
    when(content.banners).thenAnswer((_) async => const Success([]));
    when(() => content.news(limit: any(named: 'limit'))).thenAnswer((_) async => const Success([]));
    when(() => content.pageSlider('ekran:anasayfa'))
        .thenAnswer((_) async => const Success(PageSlider(slides: [PageSlide(title: 'Kampanya')], campaign: true)));
    double top(Type t) => tester.getTopLeft(find.byType(t)).dy;
    double bottom(Type t) => tester.getBottomLeft(find.byType(t)).dy;
    Future<void> show(HomeFeed f) async {
      await tester.pumpWidget(
        _app(HomeContent(feed: f, greeting: HomeGreeting.day, offline: false, onRefresh: () async {}), dark: false),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    final plain = feed.copyWith(blocks: const [], league: null);
    await show(plain);
    expect(find.byType(PageSlideCard), findsOneWidget);
    expect(top(PageTopSlider), bottom(HomeTasks));
    expect(top(HomeShortcuts), bottom(PageTopSlider));

    await show(plain.copyWith(tasks: const []));
    expect(find.byType(HomeTasks), findsNothing);
    expect(top(PageTopSlider), bottom(HomeStories));
    expect(find.byType(PageSlideCard), findsOneWidget);
    verify(() => content.pageSlider('ekran:anasayfa')).called(1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('B1 Keşfet — geniş ekranda (412 px) da seri çipi başlıkta', (tester) async {
    tester.view.physicalSize = const Size(412, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(HomeContent(feed: feed, greeting: HomeGreeting.morning, offline: false, onRefresh: () async {}), dark: false),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(BuanBalanceChip), findsOneWidget);
    expect(find.byType(StreakChip), findsOneWidget);
  });

  testWidgets('B1 Keşfet — canlı: verisi olmayan bloklar ve çipler çizilmez, "Yakında" yok', (tester) async {
    final saved = ApiConfig.backend;
    ApiConfig.backend = ApiBackend.live;
    addTearDown(() => ApiConfig.backend = saved);
    final live = HomeFeed(
      user: const HomeUser(firstName: 'Deniz'),
      shortcuts: LiveHomeService.shortcuts(),
      nearby: const HomeNearby(places: [HomeNearbyPlace(id: 'fethiye', name: 'Fethiye Spor Tesisleri')], moreCount: 2),
    );
    await _forEachVariant(tester, (dark) async {
      tester.view.physicalSize = Size(tester.view.physicalSize.width, 2600);
      await tester.pumpWidget(
        _app(HomeContent(feed: live, greeting: HomeGreeting.day, offline: false, onRefresh: () async {}), dark: dark),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('akında'), findsNothing);
      expect(find.byType(BuanBalanceChip), findsNothing);
      expect(find.byType(StreakChip), findsNothing);
      expect(find.byType(HomeStories), findsNothing);
      for (final s in ['Bugünün Görevleri', 'Sana Özel Fırsatlar', 'Haftalık Lig']) {
        expect(find.text(s), findsNothing, reason: s);
      }
      // Oyunlar canlıda cihazda oynanır (7 Ara 2026) → kısayol görünür.
      for (final s in ['Harita', 'Etkinlikler', 'Havuzlar', 'Spor Okulları', 'Tenis', 'Gençlik Merkezleri', 'Oyunlar']) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      expect(find.text('Konumu aç'), findsOneWidget, reason: 'konum yok → en yakın yer yerine izin düğmesi');
      expect(find.text('3 yer'), findsOneWidget);
      expect(find.text('Fırsat, etkinlik, yer ara…'), findsOneWidget);
    });
  });

  testWidgets('B1 Keşfet — geç kalan hikâyelerin yeri iskeletle tutulur; gelince sayfa kaymaz', (tester) async {
    const ring = [
      HomeStory(id: 'firsatlar', label: 'firsatlar', kind: 'opportunity', icon: 'tag', slidesSeen: [false]),
      HomeStory(id: 'haberler', label: 'haberler', kind: 'news', icon: 'book', slidesSeen: [false, false]),
    ];
    final bare = HomeFeed(shortcuts: LiveHomeService.shortcuts());
    Widget page(HomeFeed feed, Set<HomeSection> pending) => _app(
      HomeContent(feed: feed, greeting: HomeGreeting.day, offline: false, onRefresh: () async {}, pending: pending),
      dark: false,
    );
    await _forEachVariant(tester, (_) async {
      await tester.pumpWidget(page(bare, const {HomeSection.stories}));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(HomeStoriesSkeleton), findsOneWidget);
      // Bölüm beklenirken "burası sakin" denmez.
      expect(find.byType(HomeEmptyCard), findsNothing);
      final height = tester.getSize(find.byType(HomeStoriesSkeleton)).height;
      await tester.pumpWidget(page(bare.copyWith(stories: ring), const {}));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(HomeStoriesSkeleton), findsNothing);
      expect(tester.getSize(find.byType(HomeStories)).height, moreOrLessEquals(height, epsilon: 1));
      // Hiç gelmezse yer kapanır.
      await tester.pumpWidget(page(bare, const {}));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(HomeStoriesSkeleton), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('B1 Keşfet — canlı: hikâyeler, görev ve fırsat canlı kartlarla, 8 kısayol; "Yakında" yok', (tester) async {
    final saved = ApiConfig.backend;
    ApiConfig.backend = ApiBackend.live;
    addTearDown(() => ApiConfig.backend = saved);
    final live = HomeFeed(
      user: const HomeUser(firstName: 'Deniz'),
      stories: const [
        HomeStory(id: 'firsatlar', label: 'firsatlar', kind: 'opportunity', icon: 'tag', slidesSeen: [false, false]),
        HomeStory(id: 'etkinlikler', label: 'etkinlikler', kind: 'event', icon: 'calendar', badge: '18', slidesSeen: [true], seen: true),
      ],
      shortcuts: LiveHomeService.shortcuts(),
      tasks: const [
        HomeTask(
          id: 'HAFTALIK_KITAP',
          title: 'Kütüphanede kitap oku',
          subtitle: 'Haftada 2',
          points: 50,
          link: AppLink(type: 'task', id: 'HAFTALIK_KITAP'),
        ),
      ],
      deals: const [HomeDeal(id: 'o1', brand: 'Kafe Gençlik', logo: 'KG', badge: '%20', title: 'Kahve %20 indirim')],
      nearby: const HomeNearby(places: [HomeNearbyPlace(id: 'fethiye', name: 'Fethiye Spor Tesisleri')], moreCount: 2),
    );
    await _forEachVariant(tester, (dark) async {
      tester.view.physicalSize = Size(tester.view.physicalSize.width, 2600);
      await tester.pumpWidget(
        _app(HomeContent(feed: live, greeting: HomeGreeting.day, offline: false, onRefresh: () async {}), dark: dark),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('akında'), findsNothing);
      expect(find.byType(HomeStories), findsOneWidget);
      // Sıra: arama → hikâyeler → görevler → slider → kısayollar.
      double top(Finder f) => tester.getTopLeft(f).dy;
      expect(top(find.byType(HomeSearchField)), lessThan(top(find.byType(HomeStories))));
      expect(top(find.byType(HomeStories)), lessThan(top(find.byType(HomeTasks))));
      expect(top(find.byType(HomeTasks)), lessThan(top(find.byType(PageTopSlider))));
      // Testte atanmış slider yok: yer kaplamaz, kısayollarla aynı yükseklikte başlar.
      expect(top(find.byType(PageTopSlider)), lessThanOrEqualTo(top(find.byType(HomeShortcuts))));
      expect(find.text('Hikâyeler'), findsNothing, reason: 'tasarımda hikâye şeridinin başlığı yok');
      // Kaynak halkaları: ad, görülmemiş sayısı ya da "İzlendi"; etkinlik takviminde en yakın günün sayısı.
      for (final s in ['Fırsatlar', '2 yeni', 'Etkinlikler', 'İzlendi', '18']) {
        expect(find.descendant(of: find.byType(HomeStories), matching: find.text(s)), findsOneWidget, reason: s);
      }
      for (final s in ['Bugünün Görevleri', 'Sana Özel Fırsatlar', 'Kütüphanede kitap oku',
        'Kahve %20 indirim', 'Süresiz']) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      expect(find.text('Haftalık Lig'), findsNothing, reason: 'lig okunamadı → kart yok');
      for (final s in ['Harita', 'Etkinlikler', 'Havuzlar', 'Spor Okulları', 'Tenis', 'Gençlik Merkezleri', 'Oyunlar', 'Anketler']) {
        // "Etkinlikler" hikâye halkasının da adı.
        expect(find.descendant(of: find.byType(HomeShortcuts), matching: find.text(s)), findsOneWidget, reason: s);
      }
      Finder card(String text) => find.ancestor(of: find.text(text), matching: find.byType(AppCard));
      expect(tester.getSize(card('Kütüphanede kitap oku')).width, 158, reason: 'tasarımdaki görev kartı');
      expect(tester.getSize(card('Kahve %20 indirim')).width, 262, reason: 'tasarımdaki fırsat kartı');
      Finder shortcut(String label) => find.ancestor(of: find.text(label), matching: find.byType(Pressable)).first;
      expect(tester.getSize(shortcut('Oyunlar')).height, tester.getSize(shortcut('Tenis')).height);
      expect(find.text('Spor tesisi'), findsOneWidget);
      expect(find.textContaining(' m'), findsNothing, reason: 'mesafe bilinmiyor → "0 m" yazılmaz');
      expect(find.text('Haritada aç'), findsOneWidget);
      expect(find.text('Fırsat, etkinlik, yer ara…'), findsOneWidget);
      expect(find.byType(HomeEmptyCard), findsNothing);
    });
  });

  testWidgets('B1 Keşfet başlığı — canlı: puan ve seri okunamazsa çip yok; ad alt satıra inmez', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    for (final name in ['Deniz', 'Muhammed Mustafa']) {
      final feed = HomeFeed(user: HomeUser(firstName: name));
      for (final width in [320.0, 360.0, 393.0, 430.0]) {
        for (final dark in [false, true]) {
          final at = '$name, $width px';
          tester.view.physicalSize = Size(width, 300);
          await tester.pumpWidget(_app(HomeHeader(feed: feed, greeting: HomeGreeting.evening, topInset: 20), dark: dark));
          expect(find.byType(BuanBalanceChip), findsNothing, reason: at);
          expect(find.byType(StreakChip), findsNothing, reason: at);
          expect(find.textContaining('akında'), findsNothing, reason: at);
          expect(find.text(name), findsOneWidget);
          final bell = tester.getRect(find.byType(AppIconButton));
          expect(tester.getRect(find.text(name)).top, lessThan(bell.bottom), reason: 'ad avatarın yanında ($at)');
          expect(tester.takeException(), isNull, reason: at);
        }
      }
    }
  });

  testWidgets('B1 Keşfet başlığı — profil görseli oturumdan çizilir; görsel yoksa ve misafirde çizilmez', (tester) async {
    final session = _Session();
    Future<void> pump({String? url, HomeUser? user = const HomeUser(firstName: 'Deniz', lastName: 'Kaya')}) {
      when(() => session.user).thenReturn(SessionUser(id: 'u', firstName: 'Deniz', lastName: 'Kaya', avatarUrl: url));
      return tester.pumpWidget(
        ChangeNotifierProvider<SessionController>.value(
          key: UniqueKey(),
          value: session,
          child: _app(HomeHeader(feed: HomeFeed(user: user), greeting: HomeGreeting.day, topInset: 20), dark: false),
        ),
      );
    }

    await pump(url: 'https://hesap.test/a1.webp');
    expect(tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage)).imageUrl, 'https://hesap.test/a1.webp');
    expect(find.text('DK'), findsOneWidget, reason: 'yüklenirken baş harfler');
    await pump();
    expect(find.byType(CachedNetworkImage), findsNothing);
    expect(find.text('DK'), findsOneWidget);
    await pump(url: 'https://hesap.test/a1.webp', user: null);
    expect(find.byType(CachedNetworkImage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('B1 Keşfet başlığı — canlı: seri 0 iken de ateş çipi "0" ile; seri okunamazsa cüzdanın 0 serisi çip açmaz', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    const user = HomeUser(firstName: 'Deniz');
    for (final width in [360.0, 393.0]) {
      tester.view.physicalSize = Size(width, 300);
      await tester.pumpWidget(
        _app(const HomeHeader(feed: HomeFeed(user: user, streak: 0, wallet: HomeWallet(balance: 120)), greeting: HomeGreeting.evening, topInset: 20), dark: false),
      );
      expect(find.byType(StreakChip), findsOneWidget, reason: '$width px');
      expect(find.descendant(of: find.byType(StreakChip), matching: find.text('0')), findsOneWidget, reason: '$width px');
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _app(const HomeHeader(feed: HomeFeed(user: user, wallet: HomeWallet(balance: 120)), greeting: HomeGreeting.evening, topInset: 20), dark: false),
      );
      expect(find.byType(BuanBalanceChip), findsOneWidget);
      expect(find.byType(StreakChip), findsNothing, reason: 'seri okunamadı ($width px)');
    }
  });

  testWidgets('B1 Keşfet — canlı Kolay Mod: 5 büyük kısayol; görevler canlı, görev yoksa bölüm yok; "Yakında" yok', (tester) async {
    final saved = ApiConfig.backend;
    ApiConfig.backend = ApiBackend.live;
    addTearDown(() => ApiConfig.backend = saved);
    final withTask = HomeFeed(
      user: const HomeUser(firstName: 'Deniz'),
      shortcuts: LiveHomeService.shortcuts(),
      tasks: const [
        HomeTask(id: 'HAFTALIK_KITAP', title: 'Kütüphanede kitap oku', points: 50, link: AppLink(type: 'task', id: 'HAFTALIK_KITAP')),
      ],
    );
    for (final live in [withTask, withTask.copyWith(tasks: const [])]) {
      await _forEachVariant(tester, (dark) async {
        tester.view.physicalSize = Size(tester.view.physicalSize.width, 2400);
        await tester.pumpWidget(
          _app(HomeContent(feed: live, greeting: HomeGreeting.day, offline: false, onRefresh: () async {}), dark: dark, easy: true),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(HomeEasyContent), findsOneWidget);
        for (final s in ['Havuzlar', 'Spor Okulları', 'Tenis', 'Etkinlikler', 'Fırsatlar']) {
          expect(find.text(s), findsOneWidget, reason: s);
        }
        expect(find.text('Kütüphanede kitap oku'), live.tasks.isEmpty ? findsNothing : findsOneWidget);
        expect(find.textContaining('akında'), findsNothing);
      });
    }
  });

  testWidgets('B1 Keşfet içerik — 360 px, yazı ölçeği 1.35', (tester) async {
    tester.view.physicalSize = const Size(360, 2800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      _app(HomeContent(feed: feed, greeting: HomeGreeting.evening, offline: false, onRefresh: () async {}), dark: false),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final ctx = tester.element(find.byType(HomeContent));
    expect(MediaQuery.textScalerOf(ctx).scale(10), closeTo(13.5, .01));
  });

  // Taşma denetimi (test/audit) bulguları: dar ekranda ve büyük yazıda banner başlığı ve CTA kesilmez, hikâye adları
  // komşusunun üstüne binmez. Kaynak halkaları (tasarım A) dört eşit sütunda: ad ve çip kendi sütununda kalır; 393 px
  // ve ölçek 1'de halkalar 80 px, adlar tek satır. Eski tek hikâye akışı (beşten fazla halka) yatay kayar.
  testWidgets('B1 Keşfet — dar ekran ve büyük yazı: banner metni kesilmez, hikâye adları üst üste binmez', (tester) async {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final stories = feed.stories;
    expect(stories.map((s) => s.kind), ['opportunity', 'event', 'news', 'announcement'], reason: 'mock: dört kaynak');
    // Eski tek hikâye akışı: uzun bir sunucu adı da (iki satıra iner) komşusuna taşmamalı.
    final legacy = [
      for (final s in stories) HomeStory(id: s.id, label: s.id, icon: s.icon),
      const HomeStory(id: 'uzun', label: 'Uluslararası Gençlik Festivali', icon: 'music'),
    ];
    Iterable<RenderParagraph> texts(Type of) =>
        tester.renderObjectList<RenderParagraph>(find.descendant(of: find.byType(of), matching: find.byType(RichText)));
    // Boyanan alan: kutudan taşan metin dahil (FittedBox ölçeği de).
    Rect painted(RenderParagraph p) => MatrixUtils.transformRect(
      p.getTransformTo(null),
      Offset.zero & Size(math.max(p.size.width, p.textSize.width), math.max(p.size.height, p.textSize.height)),
    );
    for (final (width, scale) in [(393.0, 1.0), (360.0, 1.0), (360.0, 1.35), (320.0, 1.0), (320.0, 1.35)]) {
      final at = '$width px, ölçek $scale';
      tester.view.physicalSize = Size(width, 2600);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      // Öne çıkan tesis: fotoğraflı kart (dar metin sütunu, etiket + ad + ilçe + oklu CTA).
      const facility = HomeBanner(
        id: 'tesis',
        kicker: 'Gençlik Merkezi',
        title: 'Aşık Veysel Gençlik Merkezi',
        ctaLabel: 'Tesisi gör',
        tone: 'opportunity',
        link: AppLink(type: 'place', id: 'asik-veysel-genclik-merkezi'),
        image: 'https://genclik.bursa.bel.tr/api/v1/medya/m1/icerik?boy=800',
        place: 'Yıldırım',
        icon: 'building',
      );
      for (final banner in [...feed.banners, facility]) {
        await tester.pumpWidget(
          _app(
            HomeContent(
              feed: feed.copyWith(banners: [banner], stories: stories),
              greeting: HomeGreeting.day,
              offline: false,
              onRefresh: () async {},
            ),
            dark: false,
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        final card = tester.getRect(find.descendant(of: find.byType(HomeBannerCarousel), matching: find.byType(ClipRRect)).first);
        for (final p in texts(HomeBannerCarousel)) {
          final what = '"${p.text.toPlainText()}" ($at)';
          expect(p.textSize.height - p.size.height, lessThanOrEqualTo(1), reason: '$what dikeyde kesik');
          expect(p.didExceedMaxLines && p.overflow == TextOverflow.clip, isFalse, reason: '$what "…" olmadan kesik');
          final r = painted(p);
          expect(card.inflate(.5).contains(r.topLeft) && card.inflate(.5).contains(r.bottomRight), isTrue, reason: '$what kart dışında');
          if (p.text.toPlainText() == banner.title) {
            // Başlık sığmazsa yazı boyu küçülür; sözcük kaybolmaz. Tasarım ölçüsünde (393 px, ölçek 1) slayt başlığı
            // 27 px, tesis adı 22 px kalır.
            expect(p.didExceedMaxLines, isFalse, reason: '$what "…" ile kısalmış');
            if (width == 393 && scale == 1) expect(p.text.style?.fontSize, banner.image == null ? 27 : 22, reason: what);
          }
        }
      }
      // Kaynak halkaları: her yazı (ad, "N yeni" çipi, "İzlendi") kendi sütununda.
      final pitch = (width - 2 * HomeStories.side) / HomeStories.columns;
      final badges = texts(HomeStoryRing).toSet(); // takvimdeki gün
      expect(badges.map((p) => p.text.toPlainText()), ['18']);
      final groupTexts = texts(HomeStories).where((p) => !badges.contains(p)).toList();
      expect(groupTexts, hasLength(2 * stories.length), reason: 'ad + çip ($at)');
      for (final p in groupTexts) {
        final r = painted(p);
        final column = ((r.center.dx - HomeStories.side) / pitch).floor();
        final what = '"${p.text.toPlainText()}" ($at)';
        expect(r.left, greaterThanOrEqualTo(HomeStories.side + pitch * column - .5), reason: '$what soldaki sütuna biniyor');
        expect(r.right, lessThanOrEqualTo(HomeStories.side + pitch * (column + 1) + .5), reason: '$what sağdaki sütuna biniyor');
        if (width == 393 && scale == 1) expect(p.textSize.height, lessThan(24), reason: '$what tasarımda tek satır');
      }
      if (width == 393 && scale == 1) {
        final rings = tester.widgetList<HomeStoryRing>(find.byType(HomeStoryRing)).map((w) => tester.getRect(find.byWidget(w)));
        for (final (i, r) in rings.indexed) {
          expect(r.size, const Size(80, 80));
          expect(r.center.dx, closeTo(HomeStories.side + pitch * (i + .5), .01));
        }
      }

      await tester.pumpWidget(
        _app(
          HomeContent(
            feed: feed.copyWith(stories: legacy),
            greeting: HomeGreeting.day,
            offline: false,
            onRefresh: () async {},
          ),
          dark: false,
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      final labels = texts(HomeStories).map(painted).toList()..sort((a, b) => a.left.compareTo(b.left));
      expect(labels, hasLength(legacy.length));
      for (var i = 1; i < labels.length; i++) {
        expect(labels[i - 1].right, lessThanOrEqualTo(labels[i].left), reason: '$i. hikâye adı komşusuna biniyor ($at)');
      }
    }
  });

  // Kaydı açık programlar halkası (15 Ara 2026), açık ve koyu temada; Merkezler halkası kaldırıldı.
  testWidgets('B1 Keşfet — hikâyeler: Kayıt açık halkası', (tester) async {
    const stories = [
      HomeStory(id: 'firsatlar', label: 'firsatlar', kind: 'opportunity', slidesSeen: [false]),
      HomeStory(id: 'etkinlikler', label: 'etkinlikler', kind: 'event', badge: '19', slidesSeen: [true], seen: true),
      HomeStory(id: 'kayitlar', label: 'kayitlar', kind: 'registration', slidesSeen: [false, false, true]),
    ];
    for (final dark in [false, true]) {
      await tester.pumpWidget(_app(const HomeStories(stories: stories), dark: dark));
      await tester.pump();
      expect(find.byType(HomeStoryRing), findsNWidgets(3));
      for (final s in ['Kayıt açık', '2 yeni', 'İzlendi']) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
    }
  });

  // Görüntüleyicide izlenen dilimler dönüşte gri (15 Ara 2026): yalnız ilk dilim değil, ekrana gelen her dilim.
  testWidgets('B1 Keşfet — hikâyeler: görüntüleyicide izlenen dilimler dönüşte gri; yeni akış kendi durumunu taşır', (tester) async {
    const group = HomeStory(
      id: 'firsatlar',
      label: 'firsatlar',
      kind: 'opportunity',
      slidesSeen: [false, false, false],
    );
    await tester.pumpWidget(_app(const HomeStories(stories: [group]), dark: false));
    expect(find.text('3 yeni'), findsOneWidget);
    StoryEvents.slideViewed('firsatlar', 0);
    StoryEvents.slideViewed('firsatlar', 1);
    StoryEvents.slideViewed('etkinlikler', 2);
    await tester.pump();
    expect(find.text('1 yeni'), findsOneWidget);
    StoryEvents.slideViewed('firsatlar', 2);
    await tester.pump();
    expect(find.text('İzlendi'), findsOneWidget, reason: 'sonuna kadar izlenen halka');
    await tester.pumpWidget(_app(HomeStories(stories: [group.copyWith(icon: 'gift')]), dark: false));
    expect(find.text('3 yeni'), findsOneWidget);
  });

  // Başlıkta selam ve ad avatarın yanında tek satırda kalır (11 Ara 2026): yer darsa küçülür, en dar ekranda "…" ile
  // kısalabilir. Yalnız Kolay Modda sığmazsa avatarın altına iner. Avatar, BUAN çipi ve zil üst satırda yerinde kalır.
  testWidgets('B1 Keşfet — başlık: ad avatarın yanında tek satır (Kolay Modda sığmazsa alt satır); çip ve zil yerinde', (tester) async {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final header = find.byType(HomeHeader);
    RenderParagraph paragraph(String text) => tester.renderObject<RenderParagraph>(
      find.descendant(of: find.descendant(of: header, matching: find.text(text)), matching: find.byType(RichText)),
    );
    Rect painted(RenderParagraph p) => MatrixUtils.transformRect(p.getTransformTo(null), Offset.zero & p.size);
    for (final (width, scale, easy) in [
      (393.0, 1.0, false),
      (360.0, 1.35, false),
      (320.0, 1.0, false),
      (320.0, 1.35, false),
      (393.0, 1.5, true),
      (360.0, 1.5, true),
      (320.0, 1.5, true),
    ]) {
      for (final name in ['Ayşe', 'Mustafa', 'Muhammed']) {
        final at = '$name, $width px, ölçek $scale${easy ? ', Kolay Mod' : ''}';
        tester.view.physicalSize = Size(width, 1200);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        // _app'in Kolay Mod sağlayıcısı yalnız ilk kurulumda oluşur: her durum temiz ağaçta kurulur.
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          _app(
            HomeContent(
              feed: feed.copyWith(user: HomeUser(firstName: name)),
              greeting: HomeGreeting.evening,
              offline: false,
              onRefresh: () async {},
            ),
            dark: false,
            easy: easy,
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        final hello = paragraph(tester.element(header).l10n.homeGreetingEvening);
        final nameText = paragraph(name);
        // 360 px ve üstünde, ölçek 1'de selam ve ad "…" ile kesilmez; 320 px'te ya da büyük yazıda kısalabilir.
        if ((scale == 1 && width >= 360) || easy) {
          expect(hello.didExceedMaxLines, isFalse, reason: 'selam "…" ile kesik ($at)');
          expect(nameText.didExceedMaxLines, isFalse, reason: 'ad "…" ile kesik ($at)');
        }
        final title = painted(nameText);
        final nameScale = title.width / nameText.size.width;
        expect(nameScale, greaterThanOrEqualTo(HomeHeader.nameMinScale - .01), reason: 'ad fazla küçüldü ($at)');
        final bell = tester.getRect(find.descendant(of: header, matching: find.byType(AppIconButton)));
        final chip = tester.getRect(find.descendant(of: header, matching: find.byType(BuanBalanceChip)));
        expect(bell.right, closeTo(width - 20, .5), reason: 'zil sağ kenarda ($at)');
        expect(chip.right, lessThanOrEqualTo(bell.left), reason: 'çip zilin solunda ($at)');
        expect((chip.center.dy - bell.center.dy).abs(), lessThan(1), reason: 'çip ve zil aynı satırda ($at)');
        final stacked = title.top >= bell.bottom;
        if (stacked) {
          expect(painted(hello).left, closeTo(20, .5), reason: 'alt satırda selam sol kenarda ($at)');
        } else {
          expect(math.max(painted(hello).right, title.right), lessThanOrEqualTo(chip.left), reason: 'başlık çipe biniyor ($at)');
        }
        if (!easy) expect(stacked, isFalse, reason: 'ad avatarın yanında, alt satıra inmez ($at)');
        if (width == 393 && scale == 1 && name == 'Ayşe') expect(nameScale, 1, reason: 'tasarım ölçüsünde ad tam boy ($at)');
      }
    }
  });

  testWidgets('B1 Yakınındaki Yerler — konum kapalı: "Konumu aç" izin ister; verilirse akış yenilenir, kalıcı retten sonra ayarlar', (tester) async {
    const nearby = HomeNearby(
      places: [
        HomeNearbyPlace(id: 'a', name: 'Aşık Veysel Gençlik Merkezi', kind: 'building'),
        HomeNearbyPlace(id: 'b', name: 'Acemler Spor Tesisleri'),
        HomeNearbyPlace(id: 'c', name: 'Atıcılar Okçuluk Tesisi', kind: 'target'),
      ],
      moreCount: 21,
    );
    for (final (status, refreshes, settings) in [
      (LocationStatus.ok, 1, 0),
      (LocationStatus.deniedForever, 0, 1),
      (LocationStatus.denied, 0, 0),
    ]) {
      var refreshed = 0;
      final location = _FakeLocation(LocationResult(status, status == LocationStatus.ok ? const LatLng(40.2, 29.0) : null));
      await tester.pumpWidget(
        _app(
          SingleChildScrollView(
            child: HomeNearbyCard(nearby: nearby, onLocated: () async => refreshed++, location: location),
          ),
          dark: false,
        ),
      );
      expect(find.text('24 yer'), findsOneWidget);
      expect(find.text('Konumun kapalı'), findsOneWidget);
      expect(find.text('Aşık Veysel Gençlik Merkezi'), findsNothing, reason: 'konum yokken en yakın yer bilinmez');
      await tester.tap(find.text('Konumu aç'));
      await tester.pump();
      expect((location.asked, refreshed, location.settings), (1, refreshes, settings), reason: '$status');
      expect(find.text('Konum alınamadı. Konum servisini ve izni kontrol et.'), status == LocationStatus.denied ? findsOneWidget : findsNothing);
    }
  });

  testWidgets('B1 Keşfet — Kolay Mod (393 ve 360): 5 büyük kısayol, dikey görevler, "Daha fazla"', (tester) async {
    await _forEachVariant(tester, (dark) async {
      tester.view.physicalSize = Size(tester.view.physicalSize.width, 2400);
      await tester.pumpWidget(
        _app(HomeContent(feed: feed, greeting: HomeGreeting.day, offline: false, onRefresh: () async {}), dark: dark, easy: true),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(HomeEasyContent), findsOneWidget);
      for (final s in ['Havuzlar', 'Spor Okulları', 'Tenis', 'Etkinlikler', 'Fırsatlar']) {
        expect(find.text(s), findsOneWidget);
      }
      expect(find.byType(HomeEasyTaskRow), findsNWidgets(3));
      expect(find.byType(StreakChip), findsNothing);
      expect(find.text('Haftalık Lig · Gümüş'), findsNothing, reason: '"Daha fazla" altında');
      expect(find.byType(HomeNearbyMap), findsNothing, reason: 'Kolay Modda harita yok');
      await tester.tap(find.text('Daha fazla'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Daha az'), findsOneWidget);
      expect(find.text('Haftalık Lig · Gümüş'), findsOneWidget);
      expect(find.text('Sana Özel Fırsatlar'), findsOneWidget);
    });
  });

  testWidgets('S1 skeleton', (tester) async {
    await _forEachVariant(tester, (dark) async {
      await tester.pumpWidget(_app(const HomeSkeleton(), dark: dark));
      await tester.pump(const Duration(milliseconds: 600));
    });
  });

  testWidgets('S3 çevrimdışı (önbellek yok)', (tester) async {
    await _forEachVariant(tester, (dark) async {
      await tester.pumpWidget(_app(const HomeView(), dark: dark));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Bağlantı koptu'), findsOneWidget);
      expect(find.text('Kartımı göster'), findsOneWidget);
      expect(find.text('Çevrimdışısın · kayıtlı içerik gösteriliyor'), findsOneWidget);
    });
  });

  testWidgets('B2 Arama: öneriler → sonuçlar', (tester) async {
    await _forEachVariant(tester, (dark) async {
      await tester.pumpWidget(_app(const SearchView(), dark: dark));
      await tester.pump();
      expect(find.text('Son aramalar'), findsOneWidget);
      expect(find.text('#Teleferik'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Teleferik');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('FIRSATLAR'), findsOneWidget);
      expect(find.text('Tümü · 6'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Telefrik');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Sonuç yok'), findsOneWidget);
      expect(find.text('Bunu mu demek istedin?'), findsOneWidget);
      expect(find.text('Teleferik'), findsOneWidget);
      expect(find.text('#Konser'), findsOneWidget);
    });
  });

  testWidgets('B3 Bildirimler', (tester) async {
    await _forEachVariant(tester, (dark) async {
      await tester.pumpWidget(_app(const NotificationsView(), dark: dark));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Tümünü okundu yap'), findsOneWidget);
      expect(find.text('Yeni'), findsWidgets);
    });
  });

  testWidgets('B4 Hikâye', (tester) async {
    await _forEachVariant(tester, (dark) async {
      await tester.pumpWidget(_app(const StoryView(storyId: 'sto-genclik-kampi'), dark: dark));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Gençlik Kampı kayıtları açıldı!'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pump();
      expect(find.text('Kitaplarda %20 öğrenci indirimi'), findsOneWidget);
    });
  });

  testWidgets('B4 Hikâye — durdur düğmesi, klavye ve ekran okuyucu (WCAG 2.2.2 / 2.1.1)', (tester) async {
    Finder button(String label) => find.byWidgetPredicate((w) => w is AppIconButton && w.semanticLabel == label);
    const first = 'Gençlik Kampı kayıtları açıldı!', second = 'Kitaplarda %20 öğrenci indirimi';
    await tester.pumpWidget(_app(const StoryView(storyId: 'sto-genclik-kampi'), dark: false));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Durdurunca süre dolsa da dilim değişmez; başlatınca devam eder.
    await tester.tap(button('Otomatik geçişi durdur'));
    await tester.pump(const Duration(seconds: 7));
    expect(find.text(first), findsOneWidget);
    await tester.tap(button('Otomatik geçişi başlat'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 7));
    await tester.pump();
    expect(find.text(second), findsOneWidget);

    // Klavye: ← geri, → ileri.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(find.text(first), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text(second), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());

    // Ekran okuyucu açıkken otomatik geçiş yok, durdur düğmesi de gerekmez.
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(_app(const StoryView(storyId: 'sto-genclik-kampi'), dark: false));
    await tester.pump();
    await tester.pump(const Duration(seconds: 7));
    expect(find.text(first), findsOneWidget);
    expect(button('Otomatik geçişi durdur'), findsNothing);
  });
}

class _FakeLocation implements LocationProvider {
  _FakeLocation(this.result);

  final LocationResult result;
  int asked = 0, settings = 0;

  @override
  Future<LocationResult> current() async {
    asked++;
    return result;
  }

  @override
  Future<bool> openSettings() async {
    settings++;
    return true;
  }
}
