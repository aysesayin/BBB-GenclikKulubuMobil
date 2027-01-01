import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/router/main_shell.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/features/tour/app_tour.dart';
import 'package:bbb_genclik_kulubu_app/features/tour/tour_target.dart';
import 'package:bbb_genclik_kulubu_app/features/tour/widgets/tour_host.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late CacheStore store;

  Future<void> useStore(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    store = CacheStore(await SharedPreferences.getInstance());
    await sl.reset();
    sl.registerSingleton<CacheStore>(store);
  }

  setUp(() => useStore({}));
  tearDown(() async {
    AppTour.active.value = false;
    await sl.reset();
  });

  /// Ana kabuğun küçük kopyası: gövdede Etkinlikler kısayolu ([events]), altta sekme çubuğu.
  Widget app({
    bool events = true,
    bool belowFold = false,
    bool homeActive = true,
    Locale locale = const Locale('tr'),
    double scale = 1,
    bool easy = false,
    ThemeData? theme,
  }) => ChangeNotifierProvider(
    create: (_) {
      final prefs = UiPrefsController(store);
      if (easy) prefs.setEasyMode(true);
      return prefs;
    },
    child: MaterialApp(
      theme: theme ?? AppTheme.light,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: TourHost(
        homeActive: homeActive,
        child: Scaffold(
          body: belowFold
              ? ListView(
                  children: const [
                    SizedBox(height: 700),
                    TourTarget(spot: TourSpot.events, child: SizedBox(height: 80, child: Text('Etkinlikler'))),
                    SizedBox(height: 900),
                  ],
                )
              : Align(
                  alignment: const Alignment(-.8, -.4),
                  child: events
                      ? const TourTarget(spot: TourSpot.events, child: SizedBox(width: 72, height: 80, child: Text('Etkinlikler')))
                      : const SizedBox.shrink(),
                ),
          bottomNavigationBar: AppTabBar(index: homeActive ? 0 : 4, onTap: (_) {}),
        ),
      ),
    ),
  );

  Future<void> wait(WidgetTester t, [int polls = 1]) async {
    for (var i = 0; i < polls; i++) {
      await t.pump(const Duration(milliseconds: 700));
    }
    await t.pumpAndSettle();
  }

  testWidgets('ilk açılışta altı adım sırayla; "Başla" kapatır ve bir daha gösterilmez', (t) async {
    await t.pumpWidget(app());
    expect(find.text('1 / 6'), findsNothing);
    await wait(t, 2);
    expect(AppTour.active.value, isTrue);
    expect(store.readBool(AppTour.storeKey), isTrue, reason: 'gösterildiği an görüldü yazılır');
    const titles = ['Burası ana sayfan', 'Etkinliğe buradan başvur', "İndirimler Fırsatlar'da", 'QR kartın burada', 'Görev yap, BUAN kazan', 'Hesabın ve başvuruların'];
    for (final (i, title) in titles.indexed) {
      expect(find.text('${i + 1} / 6'), findsOneWidget);
      expect(find.text(title), findsOneWidget);
      expect(find.text('Geç'), i == 5 ? findsNothing : findsOneWidget);
      await t.tap(find.text(i == 5 ? 'Başla' : 'İleri'));
      await t.pumpAndSettle();
    }
    expect(find.text('Hesabın ve başvuruların'), findsNothing);
    expect(AppTour.active.value, isFalse);

    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(app());
    await wait(t, 6);
    expect(find.text('Burası ana sayfan'), findsNothing);
  });

  for (final dark in [false, true]) {
    testWidgets('erişilebilirlik (${dark ? 'koyu' : 'açık'}): dokunma hedefi, etiket ve karşıtlık', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(app(theme: dark ? AppTheme.dark : AppTheme.light));
      await wait(t, 2);
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  }

  testWidgets('"Geç" turu kapatır; misafire Profil adımında giriş anlatılır', (t) async {
    await t.pumpWidget(app());
    await wait(t, 2);
    for (var i = 0; i < 5; i++) {
      await t.tap(find.text('İleri'));
      await t.pumpAndSettle();
    }
    expect(find.textContaining('Giriş yapmak ya da üye olmak için'), findsOneWidget);

    await useStore({});
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(app());
    await wait(t, 2);
    await t.tap(find.text('Geç'));
    await t.pumpAndSettle();
    expect(find.text('Burası ana sayfan'), findsNothing);
    expect(AppTour.active.value, isFalse);
    expect(store.readBool(AppTour.storeKey), isTrue);
  });

  testWidgets('boşluğa dokunmak ilerletir; geri tuşu kapatır', (t) async {
    await t.pumpWidget(app());
    await wait(t, 2);
    await t.tapAt(const Offset(200, 20));
    await t.pumpAndSettle();
    expect(find.text('2 / 6'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('2 / 6'), findsNothing);
  });

  testWidgets('ana sayfa içeriği gelmezse etkinlik adımı olmadan beş adımla başlar', (t) async {
    await t.pumpWidget(app(events: false));
    await wait(t, 2);
    expect(find.text('Burası ana sayfan'), findsNothing, reason: 'içerik bekleniyor');
    await wait(t, 2);
    expect(find.text('1 / 5'), findsOneWidget);
    await t.tap(find.text('İleri'));
    await t.pumpAndSettle();
    expect(find.text("İndirimler Fırsatlar'da"), findsOneWidget);
  });

  testWidgets('Etkinlikler kısayolu ekranın altındaysa adımı gelince ana sayfa ona kayar', (t) async {
    await t.pumpWidget(app(belowFold: true));
    await wait(t, 2);
    expect(find.text('1 / 6'), findsOneWidget);
    expect(t.getRect(find.text('Etkinlikler', skipOffstage: false)).top, greaterThan(600));
    await t.tap(find.text('İleri'));
    await t.pumpAndSettle();
    expect(find.text('Etkinliğe buradan başvur'), findsOneWidget);
    final rect = t.getRect(find.text('Etkinlikler'));
    expect(rect.top, greaterThan(0));
    expect(rect.bottom, lessThan(500));
    expect(t.takeException(), isNull);
  });

  testWidgets('başka sekmede başlamaz; daha önce görüldüyse ya da depo yoksa gösterilmez', (t) async {
    await t.pumpWidget(app(homeActive: false));
    await wait(t, 6);
    expect(find.text('Burası ana sayfan'), findsNothing);
    expect(store.readBool(AppTour.storeKey), isNull);
    // Ana sayfaya dönünce başlar.
    await t.pumpWidget(app());
    await wait(t, 2);
    expect(find.text('Burası ana sayfan'), findsOneWidget);

    await useStore({AppTour.storeKey: true});
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(app());
    await wait(t, 6);
    expect(find.text('Burası ana sayfan'), findsNothing);

    await sl.reset();
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(app());
    await wait(t, 6);
    expect(find.text('Burası ana sayfan'), findsNothing);
  });

  testWidgets('ayarlardan istenince görülmüş tur yeniden ve yalnız bir kez açılır; ana sayfa öne gelene kadar bekler', (t) async {
    await useStore({AppTour.storeKey: true});
    await t.pumpWidget(app(homeActive: false));
    AppTour.replay();
    await wait(t, 4);
    expect(find.text('1 / 6'), findsNothing, reason: 'ana sayfa önde değil');
    await t.pumpWidget(app());
    await wait(t, 2);
    expect(find.text('1 / 6'), findsOneWidget);
    await t.tap(find.text('Geç'));
    await t.pumpAndSettle();

    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(app());
    await wait(t, 6);
    expect(find.text('1 / 6'), findsNothing);

    // Ana sayfa zaten öndeyken istenirse de açılır.
    AppTour.replay();
    await wait(t, 2);
    expect(find.text('1 / 6'), findsOneWidget);
  });

  for (final (name, size) in [('360×640', const Size(360, 640)), ('640×360 yatay', const Size(640, 360))]) {
    testWidgets('Kolay görünüm, İngilizce, yazı 2.0, koyu tema, $name: taşma yok, düğmeler dokunulur', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(app(locale: const Locale('en'), scale: 2, easy: true, theme: AppTheme.dark));
      await wait(t, 2);
      for (var i = 0; i < 6; i++) {
        expect(t.takeException(), isNull);
        expect(find.text('${i + 1} / 6'), findsOneWidget);
        await t.tap(find.text(i == 5 ? 'Get started' : 'Next'));
        await t.pumpAndSettle();
      }
      expect(find.text('6 / 6'), findsNothing);
    });
  }
}
