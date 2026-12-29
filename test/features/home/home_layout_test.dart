// Panelden yönetilen Keşfet düzeni (`GET mobil/kesfet`): çözümleme, cihazda saklama ve sayfaya uygulanışı.
import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_feed.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_layout.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_home_service.dart';
import 'package:bbb_genclik_kulubu_app/features/home/home_layout_controller.dart';
import 'package:bbb_genclik_kulubu_app/features/home/view_model/home_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_content.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_events.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_shortcuts.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_stories.dart';
import 'package:bbb_genclik_kulubu_app/features/home/widgets/home_tasks.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _area(String code, {bool open = true, String who = 'HERKES'}) => {'kod': code, 'acik': open, 'kimler': who};

/// Sunucunun varsayılan sırası.
const _codes = ['serit', 'hikayeler', 'gorevler', 'slider', 'kisayollar', 'projeler', 'firsatlar', 'etkinlikler', 'yakindakiler', 'lig', 'haberler', 'gorsel'];

Map<String, dynamic> _body({List<Map<String, dynamic>>? areas, List<Map<String, dynamic>> shortcuts = const []}) => {
  'alanlar': areas ?? [for (final c in _codes) _area(c, who: c == 'gorevler' || c == 'lig' ? 'UYE' : 'HERKES')],
  'kisayollar': shortcuts,
};

void main() {
  group('HomeLayout', () {
    test('panelde kaydedilmemiş (boş) ya da bozuk yanıt: düzen yok', () {
      expect(HomeLayout.parse({'alanlar': <Object>[], 'kisayollar': <Object>[]}), isNull);
      expect(HomeLayout.parse(null), isNull);
      expect(HomeLayout.parse({'alanlar': 'x'}), isNull);
    });

    test('sıra listedeki gibidir; kapalı alan ve kişiye uymayan alan çıkar', () {
      final layout = HomeLayout.parse(
        _body(
          areas: [
            _area('serit', open: false),
            _area('etkinlikler'),
            _area('gorevler', who: 'UYE'),
            _area('slider', who: 'MISAFIR'),
            _area('hikayeler'),
            for (final c in _codes.skip(4).where((c) => c != 'etkinlikler')) _area(c, open: false),
          ],
        ),
      )!;
      expect(layout.areasFor(member: true), [HomeArea.events, HomeArea.tasks, HomeArea.stories]);
      expect(layout.areasFor(member: false), [HomeArea.events, HomeArea.slider, HomeArea.stories]);
    });

    test('bilinmeyen kod atlanır, bilinmeyen kimler herkes sayılır, listede olmayan alan açık sayılıp sona eklenir', () {
      final layout = HomeLayout.parse(
        _body(areas: [_area('yeni-alan'), _area('lig', who: 'BASKA'), _area('lig', open: false), _area('haberler')]),
      )!;
      final areas = layout.areasFor(member: false);
      expect(areas.take(2), [HomeArea.league, HomeArea.news]);
      expect(areas.toSet(), HomeArea.values.toSet());
    });

    test('kapatılan kısayol listeden çıkar', () {
      final all = LiveHomeService.shortcuts();
      final layout = HomeLayout.parse(
        _body(shortcuts: [{'kod': 'tenis', 'acik': false}, {'kod': 'harita', 'acik': true}, {'kod': 'yok', 'acik': false}]),
      )!;
      final ids = layout.shortcutsOf(all).map((s) => s.id);
      expect(ids, isNot(contains('app.tennis')));
      expect(ids.length, all.length - 1);
      expect(HomeLayout.parse(_body())!.shortcutsOf(all), same(all));
    });
  });

  group('HomeLayoutController', () {
    late CacheStore cache;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      cache = await CacheStore.create();
    });

    test('yanıtı saklar: sonraki açılışta sunucu beklenmeden aynı düzen gelir', () async {
      final first = HomeLayoutController(cache, () async => Success(_body(areas: [_area('serit'), _area('lig')])));
      expect(first.layout, isNull);
      var notified = 0;
      first.addListener(() => notified++);
      await first.load();
      expect(first.layout!.areasFor(member: true).take(2), [HomeArea.strip, HomeArea.league]);
      expect(notified, 1);

      final next = HomeLayoutController(cache, () async => const Failure(NetworkException()));
      expect(next.layout!.areasFor(member: true).take(2), [HomeArea.strip, HomeArea.league]);
      await next.load();
      expect(next.layout, isNotNull, reason: 'hata eldeki düzeni silmez');
    });

    test('panelde düzen sıfırlanmışsa (boş yanıt) uygulama kendi sırasına döner', () async {
      await cache.writeJson(HomeLayoutController.cacheKey, _body());
      final c = HomeLayoutController(cache, () async => const Success({'alanlar': <Object>[], 'kisayollar': <Object>[]}));
      expect(c.layout, isNotNull);
      await c.load();
      expect(c.layout, isNull);
    });
  });

  group('HomeContent', () {
    final feed = HomeFeed.fromJson(
      ((jsonDecode(File('assets/mock/home.json').readAsStringSync()) as Map)['data'] as Map).cast<String, dynamic>(),
    );
    late CacheStore cache;

    setUpAll(() async {
      SharedPreferences.setMockInitialValues({});
      cache = await CacheStore.create();
      await initializeDateFormatting('tr');
    });

    Future<void> pump(WidgetTester tester, Map<String, dynamic>? body) async {
      tester.view.physicalSize = const Size(393, 5200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      if (body != null) {
        await cache.writeJson(HomeLayoutController.cacheKey, body);
        sl.registerSingleton<HomeLayoutController>(HomeLayoutController(cache, () async => Success(body)));
        addTearDown(() => sl.unregister<HomeLayoutController>());
      }
      await tester.pumpWidget(
        ChangeNotifierProvider<UiPrefsController>(
          create: (_) => UiPrefsController(cache),
          child: MaterialApp(
            theme: AppTheme.light,
            locale: const Locale('tr'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(
              body: HomeContent(feed: feed, greeting: HomeGreeting.day, offline: false, onRefresh: () async {}),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }

    double top(WidgetTester tester, Type type) => tester.getTopLeft(find.byType(type)).dy;

    testWidgets('düzen yokken uygulamanın kendi sırası: hikâyeler üstte, etkinlikler kısayolların altında', (tester) async {
      await pump(tester, null);
      expect(top(tester, HomeStories), lessThan(top(tester, HomeShortcuts)));
      expect(top(tester, HomeShortcuts), lessThan(top(tester, HomeEvents)));
    });

    testWidgets('paneldeki sıra uygulanır, kapalı alan çizilmez, kapalı kısayol ızgarada yoktur', (tester) async {
      await pump(
        tester,
        _body(
          areas: [
            _area('serit'),
            _area('etkinlikler'),
            _area('kisayollar'),
            _area('hikayeler', open: false),
            for (final c in _codes.where((c) => !{'serit', 'etkinlikler', 'kisayollar', 'hikayeler'}.contains(c))) _area(c),
          ],
          shortcuts: [{'kod': 'etkinlikler', 'acik': false}],
        ),
      );
      expect(find.byType(HomeStories), findsNothing);
      expect(top(tester, HomeEvents), lessThan(top(tester, HomeShortcuts)));
      final grid = tester.widget<HomeShortcuts>(find.byType(HomeShortcuts));
      expect(grid.items.length, feed.shortcuts.length - (feed.shortcuts.any((s) => s.id == 'app.events') ? 1 : 0));
      expect(grid.items.map((s) => s.id), isNot(contains('app.events')));
    });

    testWidgets('yalnız üyelere açık alan misafire çizilmez', (tester) async {
      // Testte oturum sağlayıcısı yok: sayfa kişiyi misafir sayar.
      await pump(tester, _body());
      expect(find.byType(HomeTasks), findsNothing);
      expect(find.byType(HomeShortcuts), findsOneWidget);
    });
  });
}
