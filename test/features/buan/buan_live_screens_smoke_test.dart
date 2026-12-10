// Canlı BU'AN (cüzdan uçları yok): ana ekran bakiye yerine Bursa Hesabı notunu ve sekmesiz görev listesini, görev
// detayı beyan metin alanını ve dış bağlantıyı, geçmiş durum etiketlerini iOS (393×852) ve Android (360×800)
// boyutlarında, açık/koyu temada ve Kolay Mod'da gerçek yazı tipleriyle taşmasız çizer.
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_transaction.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/history/view/history_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/detail/view/task_detail_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/view/buan_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/widgets/buan_hero.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/widgets/buan_hero_parts.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/points/view/points_view.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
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
    ApiConfig.backend = ApiBackend.live;
    await prefs.setEasyMode(false);
  });

  tearDown(() => ApiConfig.backend = backend);

  testWidgets('E1 canlı: bakiye yerine Bursa Hesabı cüzdan notu; Pazar / Lig / Rozetler sekmeleri yok', (tester) async {
    await forEachVariant(tester, (dark) async {
      await pump(tester, const BuanView(), dark: dark);
      expect(find.byType(HeroWalletNote), findsOneWidget);
      expect(find.text('BU\'AN puanların Bursa Hesabı cüzdanında birikir.'), findsOneWidget);
      expect(find.text('Cüzdanı aç'), findsOneWidget);
      for (final s in ['Pazar', 'Lig', 'Rozetler', 'Kazan']) {
        expect(find.text(s), findsNothing, reason: s);
      }
      expect(find.text('Günlük Şans'), findsOneWidget);
      expect(find.text('Kütüphanede kitap oku'), findsOneWidget);
    });
  });

  testWidgets('E1 canlı: kaydırınca daralan çubukta bakiye yerine başlık', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(tester, const BuanView());
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getSize(find.byType(BuanHeroSurface)).height, BuanHeroDelegate.barHeight);
    expect(find.text('BU\'AN'), findsOneWidget);
  });

  testWidgets('E1 canlı Kolay Mod: cüzdan notu ve "Cüzdanı aç"; Pazar / Lig / Rozetler düğmeleri yok', (tester) async {
    await prefs.setEasyMode(true);
    await forEachVariant(tester, (dark) async {
      tester.view.physicalSize = Size(tester.view.physicalSize.width, 2400);
      await pump(tester, const BuanView(), dark: dark);
      expect(find.text('BU\'AN puanların Bursa Hesabı cüzdanında birikir.'), findsOneWidget);
      expect(find.text('Cüzdanı aç'), findsOneWidget);
      for (final s in ['Pazar', 'Lig', 'Rozetler']) {
        expect(find.text(s), findsNothing, reason: s);
      }
      expect(find.text('Kütüphanede kitap oku'), findsOneWidget);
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
