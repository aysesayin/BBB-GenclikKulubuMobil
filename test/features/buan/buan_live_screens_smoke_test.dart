// Canlı BU'AN (cüzdan uçları yok): ana ekran okunamayan parçayı (seviye, seri, kapalı Pazar) çizmez, uygulamada
// "Yakında" yazmaz (11 Ara 2026); ucu kapalı Lig, Rozetler ve Pazar sayfası açık durmaz, BU'AN'a döner; görev detayı beyan metin alanını ve dış bağlantıyı, geçmiş durum
// etiketlerini iOS (393×852) ve Android (360×800) boyutlarında, açık/koyu temada ve Kolay Mod'da gerçek yazı
// tipleriyle taşmasız çizer. "Cüzdanı aç" uygulama içi Puanlarım'a gider; Puanlarım bakiyeyi hediye pazarı açıkken
// `hediye-bakiyem`'den gösterir.
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/secure_storage.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_league.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_transaction.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/badges/view/badges_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/history/view/history_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/league/view/league_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/view/market_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/view_model/gift_goal_store.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/widgets/gift_market_entry.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/widgets/market_goal_card.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/widgets/reward_card.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/points/buan_pending_notice.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/detail/view/task_detail_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/view/buan_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/widgets/buan_hero_parts.dart';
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

class _MockSecure extends Mock implements SecureStorage {}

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
    sl
      ..registerSingleton<BuanRepository>(repo)
      ..registerSingleton<GiftGoalStore>(GiftGoalStore(repo));
  });

  tearDownAll(sl.reset);

  setUp(() async {
    backend = ApiConfig.backend;
    ApiConfig.backend = ApiBackend.live;
    await prefs.setEasyMode(false);
  });

  tearDown(() => ApiConfig.backend = backend);

  testWidgets('E1 canlı: üstte BU\'AN puanı (cüzdan notu yok); okunamayan seviye ve seri çizilmez; kapalı Pazar sekmesi yok', (
    tester,
  ) async {
    for (final easy in [false, true]) {
      await prefs.setEasyMode(easy);
      await forEachVariant(tester, (dark) async {
        tester.view.physicalSize = Size(tester.view.physicalSize.width, 3000);
        await pump(tester, const BuanView(), dark: dark);
        // Hediye pazarı kapalı → `puanlarim` kazanılan toplamı (Kolay Modda üst kart yok).
        if (!easy) expect(tester.widget<HeroBalance>(find.byType(HeroBalance)).balance, 1250);
        expect(find.text('Cüzdanı aç'), findsNothing);
        expect(find.textContaining('cüzdan'), findsNothing);
        expect(find.byType(HeroLevelCard), findsNothing);
        expect(find.byType(StreakStrip), findsNothing);
        expect(find.textContaining('akında'), findsNothing);
        expect(find.textContaining('AKINDA'), findsNothing);
        // Karşılığı olmayan tasarım görevleri çizilmez; yalnız sunucu görevleri.
        for (final t in ['Adım At', 'İzle Kazan', 'Cevapla Kazan', 'Fikrin ile Kazan', 'Çek Kazan']) {
          expect(find.text(t), findsNothing, reason: t);
        }
        expect(find.text('Günlük Şans'), findsOneWidget);
        expect(find.descendant(of: find.byType(TaskCard), matching: find.text('Kütüphanede kitap oku')), findsOneWidget);
        // Onay bekleyen puan: üstte "yolda" uyarısı, hangi görevin puanı olduğu ve 24 saat notuyla.
        final notice = find.byType(BuanPendingNotice);
        expect(find.descendant(of: notice, matching: find.text("50 BU'AN yolda")), findsOneWidget);
        expect(find.descendant(of: notice, matching: find.text('Kütüphanede kitap oku')), findsOneWidget);
        expect(find.descendant(of: notice, matching: find.text('Onay bekliyor')), findsOneWidget);
        // Pazar kapalı: sekmesi / düğmesi ve ayrı giriş yok; Lig ve Rozetler canlı uçlara bağlı.
        final labels = easy ? ['BUAN Pazar', 'Haftalık Lig', 'Rozetler'] : ['Pazar', 'Lig', 'Rozet'];
        expect(find.text(labels[0]), findsNothing, reason: labels[0]);
        expect(find.text(labels[1]), findsOneWidget, reason: labels[1]);
        expect(find.text(labels[2]), findsOneWidget, reason: labels[2]);
        expect(find.byType(GiftMarketEntry, skipOffstage: false), findsNothing);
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

  testWidgets('E1 canlı misafir: seviye ve seri oturum isterse hata yok; puan yerine giriş çağrısı, görevler görünür', (
    tester,
  ) async {
    when(() => repo.level()).thenAnswer((_) async => const Failure(UnauthorizedException()));
    when(() => repo.streak()).thenAnswer((_) async => const Failure(UnauthorizedException()));
    addTearDown(() {
      when(() => repo.level()).thenAnswer((_) async => const Failure(UnavailableException()));
      when(() => repo.streak()).thenAnswer((_) async => const Failure(UnavailableException()));
    });
    // Geri yüklenmemiş oturum misafirdir.
    final guest = SessionController(secure: _MockSecure(), cache: await CacheStore.create());
    for (final easy in [false, true]) {
      await prefs.setEasyMode(easy);
      await forEachVariant(tester, (dark) async {
        await tester.pumpWidget(
          ChangeNotifierProvider<SessionController>.value(value: guest, child: app(const BuanView(), dark: dark)),
        );
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(ErrorStateView), findsNothing);
        expect(find.text('Bir şeyler ters gitti'), findsNothing);
        expect(find.text("Giriş yap, görevlerle BU'AN biriktir"), findsOneWidget);
        expect(find.text('Giriş yap / Üye ol'), findsOneWidget);
        expect(find.byType(HeroBalance), findsNothing);
        expect(find.text('Geçmiş'), findsNothing);
        expect(find.text('Günlük Şans'), findsOneWidget);
      });
    }
    await prefs.setEasyMode(false);
  });

  group('canlı Pazar / Lig / Rozetler: uç kapalıyken sayfa açık durmaz ("Yakında" ve hata yok)', () {
    setUp(() {
      when(() => repo.leaderboard(scope: any(named: 'scope'), districtId: any(named: 'districtId'))).thenAnswer(
        (_) async => const Failure(UnavailableException()),
      );
      when(() => repo.badges()).thenAnswer((_) async => const Failure(UnavailableException()));
      when(() => repo.giftMarketEnabled()).thenAnswer((_) async => false);
      when(() => repo.market()).thenAnswer((_) async => const Failure(MaintenanceException(code: 'hediye.kapali')));
    });

    void expectNoError() {
      expect(find.byType(ErrorStateView), findsNothing);
      expect(find.text('Tekrar dene'), findsNothing);
      expect(find.textContaining('akında'), findsNothing);
    }

    testWidgets('E4 Lig, E5 Rozetler, E2 kapalı Pazar: BU\'AN\'a döner', (tester) async {
      for (final (path, page) in [
        (Routes.league, const LeagueView()),
        (Routes.badges, const BadgesView()),
        (Routes.market, const MarketView()),
      ]) {
        final router = GoRouter(
          initialLocation: path,
          routes: [
            GoRoute(path: Routes.buan, builder: (_, _) => const Scaffold(body: Text('Kazan sayfası'))),
            GoRoute(path: path, builder: (_, _) => page),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(routerApp(router));
        await tester.pump(const Duration(milliseconds: 50));
        // Veri yüklenir → sayfa çıkar; geçiş animasyonu biter.
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Kazan sayfası'), findsOneWidget, reason: path);
        expect(find.byWidget(page), findsNothing, reason: path);
        expectNoError();
        await tester.pumpWidget(const SizedBox.shrink());
      }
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
        expect(find.byType(BuanBalanceChip), findsOneWidget);
        // Hedef: bakiyenin (12.450) yetmediği en ucuz hediye.
        expect(tester.widget<MarketGoalCard>(find.byType(MarketGoalCard)).reward.id, 'rwd-yemek');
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

    testWidgets('E2 Pazar (açık, canlı katalog): hedef tükenmemiş en ucuz alınamayan hediye; tükenen kartta "Tükendi"', (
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
        expect(tester.widget<MarketGoalCard>(find.byType(MarketGoalCard)).reward.id, 'h3');
        expect(find.text('Tükendi'), findsOneWidget);
        expect(find.byType(RewardCard), findsNWidgets(3));
        // Başlık 360 px'te de kesilmez (geri + başlık + bakiye; tasarımdaki gibi).
        expect(find.text('BUAN Pazar'), findsOneWidget);
        expect(tester.renderObject<RenderParagraph>(find.text('BUAN Pazar')).didExceedMaxLines, isFalse);
        expectNoError();
      });
    });

    testWidgets('E2 Pazar (açık, canlı katalog): Elden teslim / Kargo süzgeci yok, hediyelerin hepsi listede', (tester) async {
      // Canlıda kategori boş, teslim türü dolu (17 elden · 3 kargo); süzgeç 28 Ara 2026'da kaldırıldı.
      final live = BuanMarket(
        items: [
          reward(id: 'h1', price: 20000).copyWith(delivery: GiftDelivery.inPerson),
          reward(id: 'h2', price: 120000).copyWith(delivery: GiftDelivery.cargo),
          reward(id: 'h3', price: 1200000).copyWith(delivery: GiftDelivery.inPerson),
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
        tester.view.physicalSize = Size(tester.view.physicalSize.width, 2400);
        await pump(tester, const MarketView(), dark: dark);
        expect(find.byType(FilterPill), findsNothing);
        expect(find.text('Teslim türleri'), findsNothing);
        expect(find.byType(RewardCard), findsNWidgets(3));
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
      // Yolda puan: vurgulu uyarı, 24 saat içinde yükleneceğini yazar.
      expect(find.text("50 BU'AN yolda"), findsOneWidget);
      expect(find.textContaining('24 saat içinde hesabına yüklenecek'), findsOneWidget);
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
      // Sitedeki gibi: ret gerekçesi "Gerekçe: …", her satırda tür ("Görev") ve durum ("Puan yüklendi" dahil).
      expect(find.text('Gerekçe: Kanıt eksik'), findsOneWidget);
      expect(find.text('Günlük Şans'), findsOneWidget);
      expect(find.textContaining('· Görev · Puan yüklendi'), findsOneWidget);
    });
  });
}
