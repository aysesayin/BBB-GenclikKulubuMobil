import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game_settings.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/game_day_store.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/older/data/landmarks.dart';
import 'package:bbb_genclik_kulubu_app/features/games/older/view/older_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/older/view_model/older_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/older/widgets/older_header.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/game_next_button.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/data/word_rules.dart' show dayKeyOf, dayNumberOf;
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements GamesRepository {}

/// Panelde puanı açık oyun: günde bir kez 5 BU'AN.
const _paid = Game(id: GameIds.older, title: 'Hangisi Daha Eski?', kind: GameKind.older, reward: 5, playsPerDay: 1, playsLeft: 1);

const _intro1 = 'İki Bursa yapısından daha eski olana dokun.';

const _eventTr = {
  LandmarkEvent.built: 'yapımı',
  LandmarkEvent.opened: 'açılışı',
  LandmarkEvent.museum: 'müze olarak açılışı',
  LandmarkEvent.declared: 'milli park ilanı',
};

void main() {
  late _Repo repo;
  late CacheStore store;
  late UiPrefsController prefs;

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));

  setUp(() async {
    // Tanıtım görülmüş sayılır (yoksa alt sayfa oyunu örter); tanıtım testi kendi deposunu kurar.
    SharedPreferences.setMockInitialValues({GameIntro.storeKey(GameIds.older): true});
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
    bool easy = false,
    bool reduceMotion = false,
    bool dark = false,
    String locale = 'tr',
    Size size = const Size(360, 640),
    Game game = const Game(id: GameIds.older, title: 'Hangisi Daha Eski?', kind: GameKind.older),
  }) async {
    await prefs.setEasyMode(easy);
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
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: easy || reduceMotion),
            child: child!,
          ),
          home: OlderView(
            game: game,
            repository: repo,
            store: store,
          ),
        ),
      ),
    );
    await t.pump();
  }

  // Seri çipi ("3 seri") ile en iyi çipi ekran okuyucuda tek düğüm: "Seri: 3, En iyi: 5".
  Finder streakChip(int n) => find.bySemanticsLabel(RegExp('^Seri: $n, En iyi: \\d+\$'));

  List<Landmark> todayOrder() => OlderViewModel.dailyOrder(dayNumberOf(DateTime.now()), Landmarks.all);

  testWidgets('eskisine dokununca: gizli yıl ve "Doğru!" görünür, gösterimden sonra seri 1 ve alttaki kart üstte', (t) async {
    final order = todayOrder();
    final a = order[0];
    final b = order[1];
    final older = a.year < b.year ? a : b;
    await pumpView(t);

    expect(streakChip(0), findsOneWidget);
    expect(find.bySemanticsLabel('Seri: 0, En iyi: 0'), findsOneWidget);
    expect(find.bySemanticsLabel('${a.nameTr}, ${_eventTr[a.event]}: ${a.year}'), findsOneWidget);
    expect(find.bySemanticsLabel('${b.nameTr}, ${_eventTr[b.event]}, yılı gizli'), findsOneWidget);
    expect(find.text('${b.year}'), findsNothing);

    await t.tap(find.text(older.nameTr));
    await t.pump();
    expect(find.text('Doğru!'), findsOneWidget);
    expect(find.bySemanticsLabel('Doğru! Seri: 1'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 800)); // yıl kutusu döner, yıl sayarak açılır
    expect(find.text('${b.year}'), findsOneWidget);

    await t.pump(const Duration(milliseconds: 600)); // gösterim biter (1,3 sn)
    await t.pump(const Duration(milliseconds: 400)); // alttaki kart üste kayar, yenisi gelir
    expect(streakChip(1), findsOneWidget);
    expect(find.text('Doğru!'), findsNothing);
    expect(find.bySemanticsLabel('${b.nameTr}, ${_eventTr[b.event]}: ${b.year}'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^${RegExp.escape(order[2].nameTr)}, .*, yılı gizli\$')), findsOneWidget);
    expect(find.text(a.nameTr), findsNothing);
    verifyNever(() => repo.finish(any(), any()));
    expect(t.takeException(), isNull);
  });

  // En uzun ad ("Merinos Atatürk Kongre Kültür Merkezi") kartta, yıl açıkken ve renk gelince de taşmaz; 320 px'te
  // yazı 2.0'da ve koyu temada Kolay Mod'da da.
  for (final locale in ['tr', 'en']) {
    for (final (name, scale, easy, width, dark) in [
      ('yazı 1.0', 1.0, false, 360.0, false),
      ('yazı 1.35', 1.35, false, 360.0, false),
      ('Kolay Mod 1.5', 1.5, true, 360.0, false),
      ('yazı 2.0', 2.0, false, 320.0, false),
      ('koyu Kolay Mod 1.5', 1.5, true, 320.0, true),
    ]) {
      testWidgets('${width.round()}×640 $locale $name: uzun adlı kart, gösterim ve sonuç ekranı taşmaz', (t) async {
        final order = todayOrder();
        final i = order.indexWhere((x) => x.id == 'merinos-akkm');
        final streak = math.min(i, order.length - 2);
        await store.writeJson('${OlderViewModel.storagePrefixValue}${dayKeyOf(DateTime.now())}', {'v': 1, 'streak': streak, 'over': false});
        await pumpView(t, scale: scale, easy: easy, dark: dark, locale: locale, size: Size(width, 640));
        expect(t.takeException(), isNull);
        final merinos = Landmarks.all.firstWhere((x) => x.id == 'merinos-akkm');
        expect(find.text(merinos.name(locale)), findsOneWidget);

        // Yanlış seçim: iki yıl da açık, kartlar renkli; sonra sonuç ekranında son çift yıllarıyla.
        final known = order[streak];
        final challenger = order[streak + 1];
        final newer = known.year < challenger.year ? challenger : known;
        await t.ensureVisible(find.text(newer.name(locale)));
        await t.pump();
        await t.tap(find.text(newer.name(locale)));
        await t.pump();
        await t.pump(const Duration(milliseconds: 800));
        expect(t.takeException(), isNull);
        expect(find.text('${challenger.year}'), findsOneWidget);

        await t.pump(const Duration(milliseconds: 1200));
        await t.pump(GameScaffold.switchDuration); // oyun → sonuç geçişi
        await t.pump(GameScaffold.switchDuration);
        expect(t.takeException(), isNull);
        expect(find.bySemanticsLabel(locale == 'tr' ? 'Seri: $streak' : 'Streak: $streak'), findsOneWidget);
        expect(find.text('${known.year}'), findsOneWidget);
        expect(find.text('${challenger.year}'), findsOneWidget);
        expect(find.text(merinos.name(locale)), findsOneWidget);
        verify(() => repo.finish(GameIds.older, any())).called(1);
        await t.drag(find.byType(Scrollable).first, const Offset(0, -800));
        await t.pump(const Duration(seconds: 3)); // kutlama (seri ≥ 5) biter
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets('gösterim: gizli yıl kutusu döner ve sayarak açılır; seri ve renk yıl açılınca gelir, sonunda iki yıl da görünür', (t) async {
    final order = todayOrder();
    final a = order[0];
    final b = order[1];
    final older = a.year < b.year ? a : b;
    final palette = AppTheme.light.extension<AppPalette>()!;
    Color cardColor(String name) =>
        (t.widget<DecoratedBox>(find.ancestor(of: find.text(name), matching: find.byType(DecoratedBox)).first).decoration as BoxDecoration).color!;
    await pumpView(t);
    expect(find.text('?'), findsOneWidget);

    await t.tap(find.text(older.nameTr));
    await t.pump();
    // Dönüş başında yıl ve sonuç henüz görünmez: seri eski, kart renksiz.
    expect(find.text('?'), findsOneWidget);
    expect(find.text('${b.year}'), findsNothing);
    expect(streakChip(0), findsOneWidget);
    expect(cardColor(older.nameTr).toARGB32(), palette.sf.toARGB32());

    await t.pump(const Duration(milliseconds: 300));
    // Döndü: yıl yüzü sayıyor.
    expect(find.text('?'), findsNothing);
    expect(streakChip(0), findsOneWidget);

    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('${a.year}'), findsOneWidget);
    expect(find.text('${b.year}'), findsOneWidget);
    expect(streakChip(1), findsOneWidget);
    await t.pump(GameSurface.toneDuration); // karo rengi yumuşakça gelir
    expect(cardColor(older.nameTr).toARGB32(), palette.successSoft.toARGB32());
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('hareket azaltılmışsa son durum hemen gelir: iki yıl, renk, seri; sonra yeni çift kaymadan', (t) async {
    final order = todayOrder();
    final a = order[0];
    final b = order[1];
    final newer = a.year < b.year ? b : a;
    final older = a.year < b.year ? a : b;
    final palette = AppTheme.light.extension<AppPalette>()!;
    Color cardColor(String name) =>
        (t.widget<DecoratedBox>(find.ancestor(of: find.text(name), matching: find.byType(DecoratedBox)).first).decoration as BoxDecoration).color!;
    await pumpView(t, reduceMotion: true);

    await t.tap(find.text(newer.nameTr));
    await t.pump();
    expect(find.text('?'), findsNothing);
    expect(find.text('${a.year}'), findsOneWidget);
    expect(find.text('${b.year}'), findsOneWidget);
    expect(streakChip(0), findsOneWidget);
    expect(cardColor(newer.nameTr).toARGB32(), palette.errorSoft.toARGB32());
    expect(cardColor(older.nameTr).toARGB32(), palette.successSoft.toARGB32());
    final feedback = t.widget<Opacity>(find.ancestor(of: find.text('Yanlış!'), matching: find.byType(Opacity)).first);
    expect(feedback.opacity, 1);

    // Gösterim bitince sonuç ekranı hemen.
    await t.pump(const Duration(milliseconds: 1400));
    expect(find.text('Bu sefer olmadı'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('hareket azaltılmışsa doğru cevapta yeni çift kaymadan gelir', (t) async {
    final order = todayOrder();
    final a = order[0];
    final b = order[1];
    final older = a.year < b.year ? a : b;
    await pumpView(t, reduceMotion: true);

    await t.tap(find.text(older.nameTr));
    await t.pump();
    expect(find.text('${b.year}'), findsOneWidget);
    expect(streakChip(1), findsOneWidget);
    final feedback = t.widget<Opacity>(find.ancestor(of: find.text('Doğru!'), matching: find.byType(Opacity)).first);
    expect(feedback.opacity, 1);

    await t.pump(const Duration(milliseconds: 1400));
    // Aynı karede: çıkan kart yok, alttaki üstte, yenisi gizli.
    expect(find.text(a.nameTr), findsNothing);
    expect(find.text('Doğru!'), findsNothing);
    expect(find.text('${b.year}'), findsOneWidget);
    expect(find.text('?'), findsOneWidget);
    expect(find.text(order[2].nameTr), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('tanıtım yalnız ilk açılışta çıkar; "?" aynı adımları yeniden açar', (t) async {
    SharedPreferences.setMockInitialValues({});
    store = await CacheStore.create();
    await pumpView(t);
    await t.pumpAndSettle();
    expect(find.text(_intro1), findsOneWidget);
    expect(store.readBool(GameIntro.storeKey(GameIds.older)), isTrue);
    await t.ensureVisible(find.text('Anladım'));
    await t.tap(find.text('Anladım'));
    await t.pumpAndSettle();
    expect(find.text(_intro1), findsNothing);

    // Yeniden açılış: tanıtım yok.
    await t.pumpWidget(const SizedBox());
    await pumpView(t);
    await t.pumpAndSettle();
    expect(find.text(_intro1), findsNothing);

    await t.tap(find.bySemanticsLabel('Nasıl oynanır?'));
    await t.pumpAndSettle();
    expect(find.text(_intro1), findsOneWidget);
    await t.ensureVisible(find.text('Anladım'));
    await t.tap(find.text('Anladım'));
    await t.pumpAndSettle();
  });

  testWidgets('biten gün: sonuç paneli seri, en iyi ve süreyi sayarak gösterir, son çift yıllarıyla; günlük kayıt yoksa sıradaki oyun düğmesi yok', (t) async {
    final order = todayOrder();
    await store.writeJson('${OlderViewModel.storagePrefixValue}${dayKeyOf(DateTime.now())}', {
      'v': 1,
      'streak': 6,
      'over': true,
      'durationMs': 83000,
    });
    await store.writeString(OlderViewModel.bestKey, '9');
    await pumpView(t);
    await t.pump(AppDurations.countUp);
    await t.pump();
    expect(find.text('Üst üste 6 doğru!'), findsOneWidget);
    final older = order[6].year < order[7].year ? order[6] : order[7];
    expect(find.text('Daha eski olan: ${older.nameTr}'), findsOneWidget);
    expect(find.bySemanticsLabel('Seri: 6'), findsOneWidget);
    expect(find.bySemanticsLabel('En iyi: 9'), findsOneWidget);
    expect(find.bySemanticsLabel('Süre: 1:23'), findsOneWidget);
    expect(find.text('6'), findsOneWidget);
    expect(find.text('9'), findsOneWidget);
    expect(find.text('1:23'), findsOneWidget);
    expect(find.text('${order[6].year}'), findsOneWidget);
    expect(find.text('${order[7].year}'), findsOneWidget);
    expect(find.textContaining('Sıradaki'), findsNothing);
    expect(t.takeException(), isNull);
  });

  group('sıradaki oyun düğmesi', () {
    Finder nextButton() => find.descendant(of: find.byType(GameNextButton), matching: find.byType(AppButton));

    Future<GameDayController> registerDay() async {
      final day = GameDayController(store);
      await day.load(const [_paid, Game(id: GameIds.dailyWord, title: 'Kelime', kind: GameKind.dailyWord, reward: 5, playsPerDay: 1, playsLeft: 1)]);
      sl.registerSingleton<GameDayController>(day);
      return day;
    }

    testWidgets('günlük kayıt yoksa çizilmez', (t) async {
      await store.writeJson('${OlderViewModel.storagePrefixValue}${dayKeyOf(DateTime.now())}', {'v': 1, 'streak': 2, 'over': true});
      await pumpView(t, game: _paid);
      await t.pump(AppDurations.countUp);
      expect(find.byType(GameNextButton), findsOneWidget);
      expect(nextButton(), findsNothing);
    });

    testWidgets('puan alınmamış oyun varsa ona götürür; kalmadıysa "Oyunlara dön"', (t) async {
      final day = await registerDay();
      await store.writeJson('${OlderViewModel.storagePrefixValue}${dayKeyOf(DateTime.now())}', {'v': 1, 'streak': 2, 'over': true});
      await pumpView(t, game: _paid);
      await t.pump(AppDurations.countUp);
      expect(find.text('Sıradaki: Günün Kelimesi'), findsOneWidget);
      await day.markClaimed(GameIds.dailyWord);
      await t.pump();
      expect(find.text('Oyunlara dön'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('puan şartı', () {
    /// Panelin şartını kaydeder.
    void setThreshold(int v) => sl.registerSingleton<GameSettingsController>(
      GameSettingsController()..settings = GameSettings.of([GameSetting(gameId: GameIds.older, threshold: v)]),
    );

    /// Bitmiş günü [streak] seriyle açar ve sonuç panelini bekler.
    Future<void> pumpOver(WidgetTester t, int streak, {Game game = _paid}) async {
      await store.writeJson('${OlderViewModel.storagePrefixValue}${dayKeyOf(DateTime.now())}', {'v': 1, 'streak': streak, 'over': true});
      await pumpView(t, game: game);
      await t.pump(AppDurations.countUp);
    }

    for (final (streak, text) in [
      (2, 'Puan için en az 3 seri gerekiyordu, sen 2 seri yaptın.'),
      (0, 'Puan için en az 3 seri gerekiyordu, bu sefer ilk soruda kaldın.'),
    ]) {
      testWidgets('şart tutmadı (seri $streak): sonuçta nazik not', (t) async {
        await pumpOver(t, streak);
        expect(find.byType(GameThresholdNote), findsOneWidget);
        expect(find.text(text), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('şart tuttu (seri 3) ya da oyun puansız: not yok', (t) async {
      await pumpOver(t, 3);
      expect(find.text('Üst üste 3 doğru!'), findsOneWidget);
      expect(find.byType(GameThresholdNote), findsNothing);
      await t.pumpWidget(const SizedBox());
      await pumpOver(t, 1, game: _paid.copyWith(reward: 0));
      expect(find.byType(GameThresholdNote), findsNothing);
    });

    testWidgets('panelin şartı: 2 seri, şart 2 → not yok; şart 4 → "en az 4 seri"', (t) async {
      setThreshold(2);
      await pumpOver(t, 2);
      expect(find.byType(GameThresholdNote), findsNothing);
      await t.pumpWidget(const SizedBox());
      sl.unregister<GameSettingsController>();
      setThreshold(4);
      await pumpOver(t, 2);
      expect(find.text('Puan için en az 4 seri gerekiyordu, sen 2 seri yaptın.'), findsOneWidget);
    });

    testWidgets('panelin şartı gönderime gider: 3 seriyle success (şart 3)', (t) async {
      setThreshold(3);
      final order = todayOrder();
      await store.writeJson('${OlderViewModel.storagePrefixValue}${dayKeyOf(DateTime.now())}', {'v': 1, 'streak': 3, 'over': false});
      await pumpView(t, reduceMotion: true);
      final known = order[3];
      final challenger = order[4];
      final newer = known.year < challenger.year ? challenger : known;
      await t.ensureVisible(find.text(newer.nameTr));
      await t.tap(find.text(newer.nameTr));
      await t.pump();
      await t.pump(const Duration(seconds: 2));
      final f = verify(() => repo.finish(GameIds.older, captureAny())).captured.single as GameFinish;
      expect(f.score, 3);
      expect(f.success, isTrue);
      expect(f.contentKey, isNull);
      await t.pump(const Duration(seconds: 3));
    });

    testWidgets('oynarken ödül yolu: varsayılan 3 doğru; panel şartı 7 ise 7 doğru', (t) async {
      await pumpView(t, game: _paid);
      expect(find.text('Üst üste 3 doğruya +5 BUAN'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      setThreshold(7);
      await pumpView(t, game: _paid);
      expect(find.text('Üst üste 7 doğruya +5 BUAN'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('puansızsa ya da bugünün puanı alındıysa ödül yolu yok', (t) async {
      await pumpView(t);
      expect(find.byType(OlderRewardTrack), findsNothing);
      await t.pumpWidget(const SizedBox());
      await pumpView(t, game: _paid.copyWith(playsLeft: 0));
      expect(find.byType(OlderRewardTrack), findsNothing);
    });

    testWidgets('320 px, yazı 2.0: ödül yoluyla taşma yok', (t) async {
      await pumpView(t, scale: 2, size: const Size(320, 640), game: _paid);
      expect(find.byType(OlderRewardTrack), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
