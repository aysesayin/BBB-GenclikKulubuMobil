import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game_settings.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/daily_tour_store.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/target/data/target_puzzle.dart';
import 'package:bbb_genclik_kulubu_app/features/games/target/view/target_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements GamesRepository {}

/// Yuvalar: 2, 3, 4, 5, 25, 100. Çözüm: 100 + 4 = 104, 104 × 3 = 312.
const _puzzle = TargetPuzzle(
  numbers: [2, 3, 4, 5, 25, 100],
  target: 312,
  solution: [TargetStep(100, TargetOp.add, 4, 104), TargetStep(104, TargetOp.multiply, 3, 312)],
);

void main() {
  late _Repo repo;
  late CacheStore store;
  late UiPrefsController prefs;

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));

  setUp(() async {
    // Tanıtım görülmüş sayılır (yoksa alt sayfa oyunu örter); tanıtım testi kendi deposunu kurar.
    SharedPreferences.setMockInitialValues({GameIntro.storeKey(GameIds.target): true});
    store = await CacheStore.create();
    prefs = UiPrefsController(store);
    repo = _Repo();
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult()));
    await sl.reset();
    sl
      ..registerSingleton<CacheStore>(store)
      ..registerSingleton<GamesRepository>(repo);
  });

  tearDown(() => sl.reset());

  Future<void> pumpView(
    WidgetTester t, {
    double scale = 1,
    bool reduceMotion = false,
    bool dark = false,
    String locale = 'tr',
    Size size = const Size(360, 640),
  }) async {
    t.view
      ..physicalSize = size * 3
      ..devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ChangeNotifierProvider<UiPrefsController>.value(
        value: prefs,
        child: MaterialApp(
          theme: dark ? AppTheme.dark : AppTheme.light,
          locale: Locale(locale),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: reduceMotion),
            child: child!,
          ),
          home: TargetView(
            game: const Game(id: GameIds.target, title: 'Hedef Sayı', kind: GameKind.target),
            repository: repo,
            store: store,
            puzzleOf: (_) => _puzzle,
          ),
        ),
      ),
    );
    await t.pump();
  }

  Future<void> tapLabel(WidgetTester t, String label) async {
    final f = find.bySemanticsLabel(label);
    await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    await t.pump();
  }

  Future<void> toResult(WidgetTester t) async {
    await t.pump(GameScaffold.switchDuration);
    await t.pump(GameScaffold.switchDuration);
  }

  testWidgets('sayı → işlem → sayı: adım listesi, yakınlık; hedefe ulaşınca "Tam isabet!" ve sonuç paneli', (t) async {
    await pumpView(t);
    expect(find.text('312'), findsOneWidget);
    expect(find.bySemanticsLabel('Hedef sayı 312. En yakın 100 · hedefe 212 kaldı'), findsOneWidget);
    for (final n in _puzzle.numbers) {
      expect(find.bySemanticsLabel('Sayı $n'), findsOneWidget);
    }
    expect(find.text('Bir sayıya dokun'), findsOneWidget);

    await tapLabel(t, 'Sayı 100');
    expect(find.bySemanticsLabel('Sayı 100, seçili'), findsOneWidget);
    expect(find.text('Şimdi bir işlem seç'), findsOneWidget);
    await tapLabel(t, 'Artı');
    expect(find.text('100 + ?'), findsOneWidget);
    await tapLabel(t, 'Sayı 4');
    await t.pump(const Duration(milliseconds: 400));
    expect(find.bySemanticsLabel('Sayı 104, seçili'), findsOneWidget);
    expect(find.bySemanticsLabel('Sayı 100'), findsNothing);
    expect(find.bySemanticsLabel('100 artı 4 eşittir 104'), findsOneWidget);
    expect(find.text('Adımların'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('hedefe 208 kaldı')), findsOneWidget);

    await tapLabel(t, 'Çarpı');
    await tapLabel(t, 'Sayı 3');
    await toResult(t);
    expect(find.text('Tam isabet!'), findsOneWidget);
    expect(find.text('Hedefe 2 adımda ulaştın.'), findsOneWidget);
    expect(find.text('Senin çözümün'), findsOneWidget);
    expect(find.bySemanticsLabel('104 çarpı 3 eşittir 312'), findsOneWidget);
    verify(() => repo.finish(GameIds.target, any())).called(1);
    await t.pump(const Duration(seconds: 4)); // kutlama ve sayaçlar biter
    expect(t.takeException(), isNull);
  });

  testWidgets('kural dışı işlem yapılmaz: açıklama yazar; Geri al ve Baştan', (t) async {
    await pumpView(t);
    await tapLabel(t, 'Sayı 2');
    await tapLabel(t, 'Eksi');
    await tapLabel(t, 'Sayı 100');
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Sonuç eksi olamaz: büyük sayıdan küçüğü çıkar.'), findsOneWidget);
    expect(find.bySemanticsLabel('Sayı 2, seçili'), findsOneWidget);
    expect(find.bySemanticsLabel('Sayı 100'), findsOneWidget);

    await tapLabel(t, 'Sayı 2, seçili'); // bırak
    expect(find.text('Sonuç eksi olamaz: büyük sayıdan küçüğü çıkar.'), findsNothing);
    await tapLabel(t, 'Sayı 25');
    await tapLabel(t, 'Çarpı');
    await tapLabel(t, 'Sayı 4');
    await t.pump(const Duration(milliseconds: 400));
    expect(find.bySemanticsLabel('Sayı 100, seçili'), findsOneWidget);
    expect(find.bySemanticsLabel('Sayı 25'), findsNothing);

    await t.ensureVisible(find.text('Geri al'));
    await t.tap(find.text('Geri al'));
    await t.pump();
    expect(find.bySemanticsLabel('Sayı 25'), findsOneWidget);
    expect(find.bySemanticsLabel('Sayı 4'), findsOneWidget);
    expect(find.text('Adımların'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Pes et onayla: "Yarın yine dene", en yakın sayı ve günün çözümü', (t) async {
    await pumpView(t);
    await tapLabel(t, 'Sayı 100');
    await tapLabel(t, 'Çarpı');
    await tapLabel(t, 'Sayı 3'); // 300
    await t.ensureVisible(find.text('Pes et · çözümü göster'));
    await t.tap(find.text('Pes et · çözümü göster'));
    await t.pumpAndSettle();
    expect(find.text('Çözümü görmek istiyor musun?'), findsOneWidget);
    await t.tap(find.text('Çözümü göster'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400)); // alt sayfa kapanır
    await toResult(t);
    expect(find.text('Yarın yine dene'), findsOneWidget);
    expect(find.text('En yakın 300 sayısına ulaştın, hedefe 12 uzaktaydın.'), findsOneWidget);
    expect(find.text('Günün çözümü'), findsOneWidget);
    expect(find.bySemanticsLabel('100 artı 4 eşittir 104'), findsOneWidget);
    expect(find.bySemanticsLabel('104 çarpı 3 eşittir 312'), findsOneWidget);
    verify(() => repo.finish(GameIds.target, any())).called(1);
    expect(t.takeException(), isNull);
  });

  // 360 px'te (ve 320 px'te) büyük yazıda, koyu temada, İngilizcede oyun ve sonuç ekranı taşmaz.
  for (final locale in ['tr', 'en']) {
    for (final (name, scale, width, dark, still) in [
      ('yazı 1.0', 1.0, 360.0, false, false),
      ('yazı 1.5 koyu', 1.5, 360.0, true, false),
      ('yazı 2.0 hareketsiz', 2.0, 360.0, false, true),
      ('yazı 2.0 koyu', 2.0, 320.0, true, false),
    ]) {
      testWidgets('${width.round()}×640 $locale $name: oyun ve sonuç taşmaz', (t) async {
        final en = locale == 'en';
        await pumpView(t, scale: scale, dark: dark, locale: locale, reduceMotion: still, size: Size(width, 640));
        expect(t.takeException(), isNull);
        await tapLabel(t, en ? 'Number 100' : 'Sayı 100');
        await tapLabel(t, en ? 'Plus' : 'Artı');
        await tapLabel(t, en ? 'Number 4' : 'Sayı 4');
        await tapLabel(t, en ? 'Times' : 'Çarpı');
        await tapLabel(t, en ? 'Number 25' : 'Sayı 25'); // 104 × 25 = 2.600 (büyük sayı karoya sığar)
        await t.pump(const Duration(milliseconds: 600));
        expect(t.takeException(), isNull);
        expect(find.bySemanticsLabel(en ? 'Number 2.600, selected' : 'Sayı 2.600, seçili'), findsOneWidget);

        await t.ensureVisible(find.text(en ? 'Give up · show solution' : 'Pes et · çözümü göster'));
        await t.tap(find.text(en ? 'Give up · show solution' : 'Pes et · çözümü göster'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.ensureVisible(find.text(en ? 'Show solution' : 'Çözümü göster'));
        await t.pump();
        await t.tap(find.text(en ? 'Show solution' : 'Çözümü göster'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
        await toResult(t);
        await t.pump(const Duration(seconds: 2));
        expect(t.takeException(), isNull);
        expect(find.text(en ? "Today's solution" : 'Günün çözümü'), findsOneWidget);
        await t.drag(find.byType(Scrollable).first, const Offset(0, -900));
        await t.pump(const Duration(seconds: 1));
        expect(t.takeException(), isNull);
      });
    }
  }

  group('"doğru" eşiği (hedefe en çok uzaklık)', () {
    void setThreshold(int value) => sl.registerSingleton<GameSettingsController>(
      GameSettingsController()..settings = GameSettings.of([GameSetting(gameId: GameIds.target, threshold: value)]),
    );

    void registerTour({required bool inTour}) {
      var d = DateTime.now();
      while (DailyTourController.pick(d, DailyTourController.pool).contains(GameIds.target) != inTour) {
        d = d.add(const Duration(days: 1));
      }
      sl.registerSingleton<DailyTourController>(DailyTourController(store, clock: () => d));
    }

    /// 100 × 3 = 300, 300 + 4 = 304: hedefe 8 uzak.
    Future<void> reach304(WidgetTester t, {bool en = false}) async {
      await tapLabel(t, en ? 'Number 100' : 'Sayı 100');
      await tapLabel(t, en ? 'Times' : 'Çarpı');
      await tapLabel(t, en ? 'Number 3' : 'Sayı 3');
      await tapLabel(t, en ? 'Plus' : 'Artı');
      await tapLabel(t, en ? 'Number 4' : 'Sayı 4');
      await t.pump(const Duration(milliseconds: 400));
    }

    testWidgets('turda, eşik 10: şart satırı; yeterince yakınca "304 ile bitir" Pes et\'in yerine; onayla → "Çok yakın!"', (t) async {
      setThreshold(10);
      registerTour(inTour: true);
      await pumpView(t);
      expect(find.text('Tur için hedefe 10 yakınlık yeter'), findsOneWidget);
      expect(find.text('Pes et · çözümü göster'), findsOneWidget);
      await reach304(t);
      expect(find.text('Tur için yeterince yakınsın: 304 ile bitirebilirsin'), findsOneWidget);
      expect(find.text('Pes et · çözümü göster'), findsNothing);
      await t.ensureVisible(find.text('304 ile bitir'));
      await t.tap(find.text('304 ile bitir'));
      await t.pumpAndSettle();
      expect(find.text('304 ile bitirilsin mi?'), findsOneWidget);
      await t.tap(find.text('Bitir'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await toResult(t);
      expect(find.text('Çok yakın!'), findsOneWidget);
      expect(find.text('304 ile bitirdin, hedefe 8 uzaktaydın.'), findsOneWidget);
      expect(find.text('Günün çözümü'), findsOneWidget);
      expect(find.byType(GameThresholdNote), findsNothing);
      final f = verify(() => repo.finish(GameIds.target, captureAny())).captured.single as GameFinish;
      expect(f.success, isTrue);
      await t.pump(const Duration(seconds: 4));
      expect(t.takeException(), isNull);
    });

    testWidgets('onay sayfasında vazgeçince oyun sürer', (t) async {
      setThreshold(10);
      registerTour(inTour: true);
      await pumpView(t);
      await reach304(t);
      await t.ensureVisible(find.text('304 ile bitir'));
      await t.tap(find.text('304 ile bitir'));
      await t.pumpAndSettle();
      await t.tap(find.text('Oynamaya devam et'));
      await t.pumpAndSettle();
      expect(find.text('304 ile bitir'), findsOneWidget);
      verifyNever(() => repo.finish(any(), any()));
    });

    testWidgets('turda değilse klasik: şart satırı ve "… ile bitir" yok', (t) async {
      setThreshold(10);
      registerTour(inTour: false);
      await pumpView(t);
      await reach304(t);
      expect(find.byType(GameRuleHint), findsNothing);
      expect(find.text('304 ile bitir'), findsNothing);
      expect(find.text('Pes et · çözümü göster'), findsOneWidget);
    });

    testWidgets('turda, eşik 0 (varsayılan): şart satırı yok', (t) async {
      registerTour(inTour: true);
      await pumpView(t);
      expect(find.byType(GameRuleHint), findsNothing);
    });

    testWidgets('turda, eşik 5, pes edilince: "Yarın yine dene" ve nazik not', (t) async {
      setThreshold(5);
      registerTour(inTour: true);
      await pumpView(t);
      await reach304(t);
      expect(find.text('304 ile bitir'), findsNothing);
      await t.ensureVisible(find.text('Pes et · çözümü göster'));
      await t.tap(find.text('Pes et · çözümü göster'));
      await t.pumpAndSettle();
      await t.tap(find.text('Çözümü göster'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await toResult(t);
      expect(find.text('Yarın yine dene'), findsOneWidget);
      expect(find.text('Günün Turu için hedefe 5 yakınlık yeterdi.'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('İngilizce, yazı 2.0, 320 px: şart satırı, bitir düğmesi ve sonuç taşmaz', (t) async {
      setThreshold(10);
      registerTour(inTour: true);
      await pumpView(t, scale: 2, locale: 'en', size: const Size(320, 640), dark: true);
      expect(find.text('Within 10 of the target counts for the Tour'), findsOneWidget);
      await reach304(t, en: true);
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.text('Finish with 304'));
      await t.tap(find.text('Finish with 304'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.text('Finish'));
      await t.tap(find.text('Finish'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await toResult(t);
      await t.pump(const Duration(seconds: 2));
      expect(find.text('So close!'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('tanıtım yalnız ilk açılışta çıkar; "?" yeniden açar', (t) async {
    SharedPreferences.setMockInitialValues({});
    store = await CacheStore.create();
    await pumpView(t);
    await t.pumpAndSettle();
    const intro1 = 'Altı sayıyı dört işlemle birleştirip üstteki hedef sayıya ulaş.';
    expect(find.text(intro1), findsOneWidget);
    expect(find.bySemanticsLabel('50 çarpı 4 eşittir 200'), findsOneWidget);
    expect(store.readBool(GameIntro.storeKey(GameIds.target)), isTrue);
    await t.ensureVisible(find.text('Anladım'));
    await t.tap(find.text('Anladım'));
    await t.pumpAndSettle();
    expect(find.text(intro1), findsNothing);

    await t.pumpWidget(const SizedBox());
    await pumpView(t);
    await t.pumpAndSettle();
    expect(find.text(intro1), findsNothing);
    await t.tap(find.bySemanticsLabel('Nasıl oynanır?'));
    await t.pumpAndSettle();
    expect(find.text(intro1), findsOneWidget);
  });
}
