// Canlı BU'AN (cüzdan uçları yok): ana ekran bakiye yerine Bursa Hesabı notunu; seviye, seri, Pazar / Lig / Rozet
// sekmeleri ve karşılığı olmayan görevleri tasarımdaki yerinde "Yakında" (YAKINDA=false derlemede hiç); Lig, Rozetler
// ve kapalı Pazar kendi tasarımını "Yakında" hâlinde; görev detayı beyan metin alanını ve dış bağlantıyı, geçmiş durum
// etiketlerini iOS (393×852) ve Android (360×800) boyutlarında, açık/koyu temada ve Kolay Mod'da gerçek yazı
// tipleriyle taşmasız çizer. "Cüzdanı aç" uygulama içi Puanlarım'a gider; Puanlarım bakiyeyi hediye pazarı açıkken
// `hediye-bakiyem`'den gösterir.
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_league.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_transaction.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/badges/view/badges_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/badges/widgets/badge_tile.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/history/view/history_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/league/view/league_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/league/widgets/league_widgets.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/league/widgets/season_countdown.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/view/market_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/widgets/gift_market_entry.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/widgets/market_hero.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/widgets/reward_card.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/detail/view/task_detail_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/view/buan_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/widgets/buan_hero_parts.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/widgets/buan_soon_chip.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/widgets/streak_strip.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/widgets/task_card.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/points/view/points_view.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/points/widgets/points_summary.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'buan_fixtures.dart';

const _sizes = [Size(393, 852), Size(360, 800)];

const _declare = BuanTask(
  id: 'HAFTALIK_KITAP',
  type: BuanTaskType.declare,
  title: 'Kütüphanede kitap oku',
  subtitle: 'Kütüphaneden ödünç aldığın kitabı oku',
  points: 50,
  frequency: 'Haftada 2',
  progress: .5,
  requiresText: true,
  link: 'https://kutuphane.bursa.bel.tr',
  rules: ['Haftada en çok iki kez'],
  steps: ['Kütüphaneye git', 'Kitabını oku'],
);

const _spin = BuanTask(id: 'GUNLUK_SANS', type: BuanTaskType.spin, title: 'Günlük Şans', points: 10, pointsMax: 200);

const _survey = BuanTask(
  id: 'ANKET_1',
  type: BuanTaskType.survey,
  title: 'Program anketini yanıtla',
  points: 25,
  automatic: true,
  frequency: 'Ayda 4',
  dailyCap: 2,
  monthlyCap: 10,
);

void main() {
  late MockBuanRepository repo;
  late UiPrefsController prefs;
  late ApiBackend backend;
  late bool showSoon;

  Widget app(Widget child, {bool dark = false}) => ChangeNotifierProvider<UiPrefsController>.value(
    value: prefs,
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
      home: child,
    ),
  );

  Widget routerApp(GoRouter router) => ChangeNotifierProvider<UiPrefsController>.value(
    value: prefs,
    child: MaterialApp.router(
      theme: AppTheme.light,
      locale: const Locale('tr'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: router,
    ),
  );

  Future<void> forEachVariant(WidgetTester tester, Future<void> Function(bool dark) body) async {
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

  Future<void> pump(WidgetTester tester, Widget view, {bool dark = false}) async {
    await tester.pumpWidget(app(view, dark: dark));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(seconds: 1));
  }

  setUpAll(() async {
    registerFallbackValue(BuanTxFilter.all);
    registerFallbackValue(BuanLeagueScope.global);
    await initializeDateFormatting('tr');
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
    SharedPreferences.setMockInitialValues({});
    prefs = UiPrefsController(await CacheStore.create());
    repo = MockBuanRepository();
    when(() => repo.giftMarketEnabled()).thenAnswer((_) async => false);
    when(() => repo.wallet()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => repo.level()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => repo.streak()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => repo.tasks()).thenAnswer(
      (_) async => Success([
        const BuanTaskGroup(id: 'daily', title: 'Günlük', note: 'Gece 00:00’da yenilenir', tasks: [_spin]),
        const BuanTaskGroup(id: 'weekly', title: 'Haftalık', note: 'Pazartesi yenilenir', tasks: [_declare]),
        // Hero'nun kaydırmayla daralabilmesi için yeterince uzun liste.
        BuanTaskGroup(
          id: 'campaign',
          title: 'Özel Kampanyalar',
          tasks: [
            _survey,
            for (var i = 1; i <= 6; i++) BuanTask(id: 'KAMPANYA_$i', type: BuanTaskType.declare, title: 'Kampanya görevi $i', points: 20),
          ],
        ),
      ]),
    );
    when(
      () => repo.completeTask(any(), declared: any(named: 'declared'), text: any(named: 'text')),
    ).thenAnswer((_) async => const Success(TaskCompleteResult(status: BuanTaskStatus.done, awarded: 50)));
    when(() => repo.transactions(filter: any(named: 'filter'), cursor: any(named: 'cursor'))).thenAnswer(
      (_) async => Success(
        BuanTransactionPage(
          items: [
            BuanTransaction(
              id: 'g1',
              title: 'Kütüphanede kitap oku',
              amount: 50,
              createdAt: DateTime.now(),
              status: BuanTxStatus.pending,
            ),
            BuanTransaction(
              id: 'g2',
              title: 'Tanışma anketi',
              amount: 30,
              createdAt: DateTime.now().subtract(const Duration(days: 1)),
              status: BuanTxStatus.rejected,
              note: 'Kanıt eksik',
            ),
            BuanTransaction(id: 'g3', title: 'Günlük Şans', amount: 20, createdAt: DateTime.now().subtract(const Duration(days: 1))),
          ],
        ),
      ),
    );
    when(() => repo.points(page: any(named: 'page'))).thenAnswer(
      (_) async => Success(
        PointsPage(
          earned: 1250,
          pending: 50,
          items: [
            BuanTransaction(id: 'p1', title: 'Kütüphanede kitap oku', amount: 50, createdAt: DateTime.now(), status: BuanTxStatus.pending),
            BuanTransaction(
              id: 'p2',
              title: 'Yüzme Kursu',
              amount: 500,
              createdAt: DateTime.now().subtract(const Duration(days: 1)),
              source: BuanTxSource.program,
              forChild: true,
            ),
          ],
        ),
      ),
    );
    sl.registerSingleton<BuanRepository>(repo);
  });

  tearDownAll(sl.reset);

  setUp(() async {
    backend = ApiConfig.backend;
    showSoon = ApiConfig.showComingSoon;
    ApiConfig.backend = ApiBackend.live;
    ApiConfig.showComingSoon = true;
    await prefs.setEasyMode(false);
  });

  tearDown(() {
    ApiConfig.backend = backend;
    ApiConfig.showComingSoon = showSoon;
  });

  testWidgets('E1 canlı: üstte BU\'AN puanı (cüzdan notu yok); seviye ve seri kartı yerinde "Yakında"; Kazan / Pazar / Lig / Rozet sekmeleri', (
    tester,
  ) async {
    await forEachVariant(tester, (dark) async {
      await pump(tester, const BuanView(), dark: dark);
      // Hediye pazarı kapalı → `puanlarim` kazanılan toplamı.
      expect(tester.widget<HeroBalance>(find.byType(HeroBalance)).balance, 1250);
      expect(find.text('Cüzdanı aç'), findsNothing);
      expect(find.textContaining('cüzdan'), findsNothing);
      // Seviye kartı ve seri kartı tasarımdaki yerinde: seviye, gün sayısı yok; günler boş.
      expect(tester.widget<HeroLevelCard>(find.byType(HeroLevelCard)).level, isNull);
      expect(find.text('Seviye · Yakında'), findsOneWidget);
      expect(tester.widget<StreakStrip>(find.byType(StreakStrip)).streak, isNull);
      expect(find.text('Seri · Yakında'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^Sv \d|^Serin \d')), findsNothing);
      for (final s in ['Kazan', 'Pazar', 'Lig', 'Rozet']) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      // Pazar sekmesi varken ayrıca Hediye Pazarı girişi çizilmez.
      expect(find.byType(GiftMarketEntry, skipOffstage: false), findsNothing);
      expect(find.text('Günlük Şans'), findsOneWidget);
      expect(find.text('Kütüphanede kitap oku'), findsOneWidget);
    });
  });

  testWidgets('E1 canlı: İzle / Cevapla / Fikir / Çek Kazan tasarımdaki bölümünde "Yakında" kartı; sunucu görevleri önce', (
    tester,
  ) async {
    await forEachVariant(tester, (dark) async {
      // Listenin tamamı çizilsin.
      tester.view.physicalSize = Size(tester.view.physicalSize.width, 3000);
      await pump(tester, const BuanView(), dark: dark);
      final cards = find.byType(SoonTaskCard);
      expect(cards, findsNWidgets(4));
      for (final t in ['İzle Kazan', 'Cevapla Kazan', 'Fikrin ile Kazan', 'Çek Kazan']) {
        expect(find.descendant(of: cards, matching: find.text(t)), findsOneWidget, reason: t);
      }
      // Tutar, ilerleme ve sahte vaat yok; durumda "Yakında".
      expect(find.descendant(of: cards, matching: find.text('Yakında')), findsNWidgets(4));
      expect(find.descendant(of: cards, matching: find.byType(TaskPointsBadge)), findsNothing);
      expect(find.descendant(of: cards, matching: find.byType(AppProgressBar)), findsNothing);
      expect(find.descendant(of: cards, matching: find.textContaining(RegExp(r'\d'))), findsNothing);
      double y(String s) => tester.getTopLeft(find.text(s)).dy;
      expect(y('Günlük Şans'), lessThan(y('İzle Kazan')));
      expect(y('İzle Kazan'), lessThan(y('Haftalık')));
      expect(y('Kütüphanede kitap oku'), lessThan(y('Cevapla Kazan')));
      expect(y('Cevapla Kazan'), lessThan(y('Fikrin ile Kazan')));
      expect(y('Fikrin ile Kazan'), lessThan(y('Özel Kampanyalar')));
      expect(y('Kampanya görevi 6'), lessThan(y('Çek Kazan')));
    });
  });

  testWidgets('E1 canlı: "Yakında" görev kartı kendi sayfasını açar (Fikir, Çek Kazan sayfasının Fikir sekmesi)', (tester) async {
    tester.view.physicalSize = const Size(393, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (title, path) in [
      ('İzle Kazan', '${Routes.watchEarn}?'),
      ('Cevapla Kazan', '${Routes.quiz}?'),
      ('Fikrin ile Kazan', '${Routes.photoReport}?tur=idea'),
      ('Çek Kazan', '${Routes.photoReport}?'),
    ]) {
      Widget page(GoRouterState s) => Scaffold(body: Text('${s.uri.path}?${s.uri.query}'));
      final router = GoRouter(
        initialLocation: Routes.buan,
        routes: [
          GoRoute(path: Routes.buan, builder: (_, _) => const BuanView()),
          for (final r in [Routes.watchEarn, Routes.quiz, Routes.photoReport]) GoRoute(path: r, builder: (_, s) => page(s)),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(routerApp(router));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.descendant(of: find.byType(SoonTaskCard), matching: find.text(title)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(path), findsOneWidget, reason: title);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('E1 canlı YAKINDA=false: sekme, seviye / seri yer tutucusu ve "Yakında" görev kartı yok', (tester) async {
    ApiConfig.showComingSoon = false;
    for (final easy in [false, true]) {
      await prefs.setEasyMode(easy);
      await forEachVariant(tester, (dark) async {
        tester.view.physicalSize = Size(tester.view.physicalSize.width, 3000);
        await pump(tester, const BuanView(), dark: dark);
        expect(find.text('Cüzdanı aç'), findsNothing);
        expect(find.byType(HeroLevelCard), findsNothing);
        expect(find.byType(StreakStrip), findsNothing);
        expect(find.byType(SoonTaskCard), findsNothing);
        expect(find.textContaining('Yakında'), findsNothing);
        for (final s in ['Pazar', 'Lig', 'Rozet', 'BUAN Pazar', 'Haftalık Lig', 'Rozetler']) {
          expect(find.text(s), findsNothing, reason: s);
        }
        // Hediye pazarı girişi eskisi gibi (pazar kapalıyken boş, sıfır yükseklik).
        expect(find.byType(GiftMarketEntry, skipOffstage: false), findsOneWidget, reason: 'easy: $easy');
        expect(find.text('Günlük Şans'), findsOneWidget);
        expect(find.text('Kütüphanede kitap oku'), findsOneWidget);
      });
    }
  });

  testWidgets('E1 canlı: hediye pazarı açıkken üstte Bursa Hesabı harcanabilir puanı', (tester) async {
    when(() => repo.giftMarketEnabled()).thenAnswer((_) async => true);
    repo.balanceNotifier.value = 12450;
    addTearDown(() {
      when(() => repo.giftMarketEnabled()).thenAnswer((_) async => false);
      repo.balanceNotifier.value = null;
    });
    await pump(tester, const BuanView());
    expect(tester.widget<HeroBalance>(find.byType(HeroBalance)).balance, 12450);
    verify(() => repo.loadGiftBalance()).called(greaterThan(0));
  });

  testWidgets('E1 canlı Kolay Mod: cüzdan notu ve "Cüzdanı aç"; "Yakında" görev kartları; Pazar / Lig / Rozetler düğmeleri', (
    tester,
  ) async {
    await prefs.setEasyMode(true);
    await forEachVariant(tester, (dark) async {
      tester.view.physicalSize = Size(tester.view.physicalSize.width, 3000);
      await pump(tester, const BuanView(), dark: dark);
      expect(find.text('Cüzdanı aç'), findsNothing);
      expect(find.textContaining('cüzdan'), findsNothing);
      expect(find.text('Kütüphanede kitap oku'), findsOneWidget);
      expect(find.byType(SoonTaskCard), findsNWidgets(4));
      // Sunucu görevleri önce, "Yakında" kartları ardından.
      expect(
        tester.getTopLeft(find.text('Kampanya görevi 6')).dy,
        lessThan(tester.getTopLeft(find.text('İzle Kazan')).dy),
      );
      for (final s in ['BUAN Pazar', 'Haftalık Lig', 'Rozetler']) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      expect(find.byType(GiftMarketEntry, skipOffstage: false), findsNothing);
    });
  });

  group('canlı Pazar / Lig / Rozetler: sayfanın kendi tasarımı "Yakında" (hata ve ortak sayfa değil)', () {
    setUp(() {
      when(() => repo.leaderboard(scope: any(named: 'scope'), districtId: any(named: 'districtId'))).thenAnswer(
        (_) async => const Failure(UnavailableException()),
      );
      when(() => repo.badges()).thenAnswer((_) async => const Failure(UnavailableException()));
      when(() => repo.giftMarketEnabled()).thenAnswer((_) async => false);
      when(() => repo.market()).thenAnswer((_) async => const Failure(MaintenanceException(code: 'hediye.kapali')));
    });

    void expectNoError() {
      expect(find.byType(ComingSoonState), findsNothing);
      expect(find.byType(ErrorStateView), findsNothing);
      expect(find.text('Tekrar dene'), findsNothing);
    }

    testWidgets('E4 Lig: başlık, sayacın yerinde "Yakında", kapsam sekmeleri, kural kartında tek satır, boş podyum', (tester) async {
      await forEachVariant(tester, (dark) async {
        await pump(tester, const LeagueView(), dark: dark);
        expect(find.text('Haftalık Lig'), findsOneWidget);
        expect(find.byType(BuanSoonChip), findsOneWidget);
        expect(find.descendant(of: find.byType(BuanSoonChip), matching: find.text('Yakında')), findsOneWidget);
        expect(find.byType(SeasonCountdown), findsNothing);
        for (final s in ['Genel', 'İlçe', 'Arkadaşlar']) {
          expect(find.text(s), findsOneWidget, reason: s);
        }
        expect(find.text('Haftalık sıralama burada görünecek.'), findsOneWidget);
        expect(find.byType(LeaguePodium), findsOneWidget);
        expect(find.byType(LeagueRow), findsNothing);
        expect(find.byType(LeagueMeBar), findsNothing);
        // Sıra, puan, ad yok.
        expect(find.textContaining(RegExp(r'\d')), findsNothing);
        expectNoError();
      });
      // Kapsam sekmesi "Yakında"da yalnız seçimi değiştirir.
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester, const LeagueView());
      await tester.tap(find.text('Arkadaşlar'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Haftalık sıralama burada görünecek.'), findsOneWidget);
      expectNoError();
    });

    testWidgets('E5 Rozetler: başlık, sayının yerinde "Yakında", boş ilerleme çubuğu ve boş yuvalar, tek satır', (tester) async {
      await forEachVariant(tester, (dark) async {
        await pump(tester, const BadgesView(), dark: dark);
        expect(find.text('Rozetler'), findsOneWidget);
        expect(find.descendant(of: find.byType(BuanSoonChip), matching: find.text('Yakında')), findsOneWidget);
        expect(tester.widget<AppProgressBar>(find.byType(AppProgressBar)).value, 0);
        expect(find.byType(BadgeSlot), findsNWidgets(3));
        expect(find.byType(BadgeTile), findsNothing);
        expect(find.text('Kazandığın rozetler burada görünecek.'), findsOneWidget);
        expect(find.textContaining(RegExp(r'\d')), findsNothing);
        expectNoError();
      });
    });

    testWidgets('E2 Pazar (hediye pazarı kapalı): başlık, bakiyenin yerinde "Yakında", "Yakında" büyük kart, Tümü, kapalı anahtar', (
      tester,
    ) async {
      await forEachVariant(tester, (dark) async {
        await pump(tester, const MarketView(), dark: dark);
        expect(find.text('BUAN Pazar'), findsOneWidget);
        expect(find.byType(BuanBalanceChip), findsNothing);
        expect(find.descendant(of: find.byType(BuanSoonChip), matching: find.text('Yakında')), findsOneWidget);
        expect(tester.widget<MarketHero>(find.byType(MarketHero)).reward, isNull);
        expect(find.text('YAKINDA'), findsOneWidget);
        expect(find.text('Hediye Pazarı'), findsOneWidget);
        expect(find.text('Hediyeler burada listelenecek.'), findsOneWidget);
        expect(find.text('Tümü'), findsOneWidget);
        expect(find.text('Bakiyen yetiyor'), findsOneWidget);
        expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
        expect(find.byType(RewardCard), findsNothing);
        expect(find.text('Hediyelerim'), findsNothing);
        // Tutar, fiyat, stok yok.
        expect(find.textContaining(RegExp(r'\d')), findsNothing);
        expectNoError();
      });
    });

    testWidgets('E2 Pazar (açık): canlı katalog, bakiye ve Hediyelerim girişi', (tester) async {
      when(() => repo.giftMarketEnabled()).thenAnswer((_) async => true);
      when(() => repo.market()).thenAnswer((_) async => Success(market));
      repo.balanceNotifier.value = 12450;
      addTearDown(() {
        when(() => repo.giftMarketEnabled()).thenAnswer((_) async => false);
        repo.balanceNotifier.value = null;
      });
      await forEachVariant(tester, (dark) async {
        tester.view.physicalSize = Size(tester.view.physicalSize.width, 2000);
        await pump(tester, const MarketView(), dark: dark);
        expect(find.byType(BuanSoonChip), findsNothing);
        expect(find.byType(BuanBalanceChip), findsOneWidget);
        expect(tester.widget<MarketHero>(find.byType(MarketHero)).reward?.id, 'rwd-kapadokya');
        expect(find.byType(RewardCard), findsNWidgets(3));
        // Hediyelerim tasarımın üst yerleşimini bozmadan listenin sonunda (son ödül kartının altında).
        expect(find.text('Hediyelerim'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Hediyelerim')).dy,
          greaterThan(tester.getBottomLeft(find.byType(RewardCard).last).dy),
        );
        expectNoError();
      });
    });

    testWidgets('E2 Pazar (açık, canlı katalogda işaretli hediye yok): büyük ödül en yüksek puanlı, tükenmemiş hediye', (
      tester,
    ) async {
      final live = BuanMarket(
        categories: const [BuanRewardCategory(id: 'Deneyim', label: 'Deneyim')],
        items: [
          reward(id: 'h1', price: 800, cat: 'Deneyim'),
          reward(id: 'h2', price: 9000, cat: 'Deneyim', stock: 0),
          reward(id: 'h3', price: 5000, cat: 'Deneyim'),
        ],
      );
      when(() => repo.giftMarketEnabled()).thenAnswer((_) async => true);
      when(() => repo.market()).thenAnswer((_) async => Success(live));
      repo.balanceNotifier.value = 1250;
      addTearDown(() {
        when(() => repo.giftMarketEnabled()).thenAnswer((_) async => false);
        repo.balanceNotifier.value = null;
      });
      await forEachVariant(tester, (dark) async {
        tester.view.physicalSize = Size(tester.view.physicalSize.width, 2000);
        await pump(tester, const MarketView(), dark: dark);
        expect(tester.widget<MarketHero>(find.byType(MarketHero)).reward?.id, 'h3');
        expect(find.text('BÜYÜK ÖDÜL'), findsOneWidget);
        expect(find.byType(RewardCard), findsNWidgets(3));
        // Başlık 360 px'te de kesilmez (geri + başlık + bakiye; tasarımdaki gibi).
        expect(find.text('BUAN Pazar'), findsOneWidget);
        expect(tester.renderObject<RenderParagraph>(find.text('BUAN Pazar')).didExceedMaxLines, isFalse);
        expectNoError();
      });
    });
  });

  testWidgets('E13 canlı beyan: bağlantı, açıklama alanı; 10 karakterden önce gönderilmez, anında puan bildirimi', (tester) async {
    await forEachVariant(tester, (dark) async {
      await pump(tester, const TaskDetailView(taskId: 'HAFTALIK_KITAP'), dark: dark);
      expect(find.text('Bağlantıyı aç'), findsOneWidget);
      expect(find.text('Açıklama'), findsOneWidget);
      expect(find.text('En az 10 karakter yazmalısın.'), findsOneWidget);
      expect(find.text('Yaptım, bildir'), findsOneWidget);
    });

    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(tester, const TaskDetailView(taskId: 'HAFTALIK_KITAP'));
    await tester.tap(find.text('Yaptım, bildir'));
    await tester.pump();
    verifyNever(() => repo.completeTask(any(), declared: any(named: 'declared'), text: any(named: 'text')));
    await tester.enterText(find.byType(TextField), 'Kitabımı okudum, özetini yazdım');
    await tester.pump();
    await tester.tap(find.text('Yaptım, bildir'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    verify(() => repo.completeTask('HAFTALIK_KITAP', declared: true, text: 'Kitabımı okudum, özetini yazdım')).called(1);
    expect(find.text('+50 BU\'AN kazandın'), findsOneWidget);
  });

  testWidgets('E13 canlı otomatik görev: nasıl kazanıldığı, tavanlar, onay notu; "Yaptım" yok, anketlere götürür', (tester) async {
    await forEachVariant(tester, (dark) async {
      await pump(tester, const TaskDetailView(taskId: 'ANKET_1'), dark: dark);
      expect(find.text('Otomatik: bir anketi yanıtlayınca kazanılır'), findsOneWidget);
      expect(find.text('Sınır: günde en çok 2, ayda en çok 10'), findsOneWidget);
      expect(find.text("BU'AN, kazanım onaylanınca yüklenir."), findsOneWidget);
      expect(find.text('Anketlere git'), findsOneWidget);
      expect(find.text('Yaptım, bildir'), findsNothing);
    });
  });

  testWidgets('Puanlarım: kazanılan ve bekleyen toplam, program ve çocuk satırı; siteye giden "Cüzdanı aç" yok', (tester) async {
    clearInteractions(repo);
    await forEachVariant(tester, (dark) async {
      await pump(tester, const PointsView(), dark: dark);
      expect(find.text("Gençlik Kulübü'nde kazandığın puan"), findsOneWidget);
      expect(find.text('1.250'), findsOneWidget);
      expect(find.text('50 puan onay bekliyor'), findsOneWidget);
      // Hediye pazarı kapalı → bakiye okunmaz, not yazar.
      expect(find.text('Toplam bakiyen Bursa Hesabı cüzdanında.'), findsOneWidget);
      expect(find.text('Cüzdanı aç'), findsNothing);
      expect(find.textContaining('Program tamamlama · Çocuğunun hesabına'), findsOneWidget);
      expect(find.textContaining('Onay bekliyor'), findsOneWidget);
    });
    verifyNever(() => repo.loadGiftBalance());
  });

  testWidgets('Puanlarım: hediye pazarı açıkken Bursa Hesabı cüzdan bakiyesi notun yerinde', (tester) async {
    when(() => repo.giftMarketEnabled()).thenAnswer((_) async => true);
    repo.balanceNotifier.value = 12450;
    addTearDown(() {
      when(() => repo.giftMarketEnabled()).thenAnswer((_) async => false);
      repo.balanceNotifier.value = null;
    });
    await forEachVariant(tester, (dark) async {
      await pump(tester, const PointsView(), dark: dark);
      expect(find.text('Bakiyen'), findsOneWidget);
      expect(find.text('12.450 BUAN'), findsOneWidget);
      expect(find.text('Toplam bakiyen Bursa Hesabı cüzdanında.'), findsNothing);
      // Tutar kartın sağ iç kenarına yaslı (16 px iç boşluk).
      final card = tester.getRect(find.byType(PointsSummary));
      expect(card.right - tester.getRect(find.text('12.450 BUAN')).right, moreOrLessEquals(16, epsilon: 1));
    });
    verify(() => repo.loadGiftBalance()).called(greaterThan(0));
  });

  testWidgets('E6 canlı geçmiş: harcama süzgeci yok; durum etiketi ve ret gerekçesi', (tester) async {
    await forEachVariant(tester, (dark) async {
      await pump(tester, const HistoryView(), dark: dark);
      expect(find.text('Harcama'), findsNothing);
      expect(find.textContaining('Onay bekliyor'), findsOneWidget);
      expect(find.textContaining('Reddedildi'), findsOneWidget);
      expect(find.text('Kanıt eksik'), findsOneWidget);
      expect(find.text('Günlük Şans'), findsOneWidget);
    });
  });
}
