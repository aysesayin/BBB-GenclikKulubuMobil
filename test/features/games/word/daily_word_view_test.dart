import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game_settings.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/tour_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/daily_tour_store.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/data/word_rules.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/view/daily_word_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/view_model/daily_word_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/widgets/word_keyboard.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/widgets/word_tile.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements GamesRepository {}

void main() {
  late _Repo repo;
  late CacheStore store;
  late UiPrefsController prefs;

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));

  setUp(() async {
    // Tanıtım görülmüş sayılır: ilk açılış sayfası oyunu örtmesin (tanıtımın kendi testi anahtarı siler).
    SharedPreferences.setMockInitialValues({GameIntro.storeKey(GameIds.dailyWord): true});
    store = await CacheStore.create();
    prefs = UiPrefsController(store);
    repo = _Repo();
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 20)));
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
    bool? reduceMotion,
    bool dark = false,
    String locale = 'tr',
    Size size = const Size(360, 640),
    Game game = const Game(id: GameIds.dailyWord, title: 'Günün Kelimesi', reward: 20),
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
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: reduceMotion ?? easy),
            child: child!,
          ),
          home: DailyWordView(game: game),
        ),
      ),
    );
    await t.pump();
  }

  String today() => dailyAnswer(DateTime.now());

  Future<void> tapWord(WidgetTester t, String word, {String enter = 'Gir'}) async {
    for (final ch in word.split('')) {
      await t.tap(find.bySemanticsLabel(RegExp('^${RegExp.escape(ch)}(,|\$)')).last);
      await t.pump();
    }
    await t.tap(find.bySemanticsLabel(enter));
    await t.pump();
  }

  // Bugünün kelimesi olmayan, klavyede yazılabilen bir tahmin.
  String wrongWord() => today() == 'HAMAM' ? 'KUBBE' : 'HAMAM';

  AppPalette palette(WidgetTester t) => t.element(find.byType(WordKeyboard)).palette;

  // Izgaradaki k. kutunun (satır satır) çizilen dolgu rengi (karonun arka plan süslemesi).
  Color? fillOf(WidgetTester t, int k) {
    final boxes = t.widgetList<DecoratedBox>(find.descendant(of: find.byType(WordTile).at(k), matching: find.byType(DecoratedBox)));
    return (boxes.firstWhere((b) => b.position == DecorationPosition.background).decoration as BoxDecoration).color;
  }

  // Bitmiş günün kaydı (sonuç ekranı doğrudan açılır, gönderim yapılmaz).
  Future<void> seedFinished(List<String> guesses, {int? durationMs}) =>
      store.writeJson('${DailyWordViewModel.storagePrefix}${dayKeyOf(DateTime.now())}', {
        'guesses': guesses,
        'max': 6,
        'durationMs': ?durationMs,
        'result': const GameScoreResult(awarded: 20).toJson(),
      });

  for (final (name, scale, easy) in [('yazı 1.0', 1.0, false), ('yazı 1.35', 1.35, false), ('Kolay Mod 1.5', 1.5, true)]) {
    testWidgets('360×640 $name: ızgara ve klavye taşmadan çizilir', (t) async {
      await pumpView(t, scale: scale, easy: easy);
      expect(t.takeException(), isNull);
      expect(find.text('Günün Kelimesi'), findsOneWidget);
      expect(find.bySemanticsLabel('Gir'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^\d\. tahmin\n1\. harf boş')), findsNWidgets(easy ? 8 : 6));
    });
  }

  // Hak bittiyse (başka cihazda oynandı, dönem dolu) oyun pratik: "Kazanırsan +X" yazmaz.
  for (final (name, perDay, left, shown) in [('hak var', 1, 1, true), ('hak bitti', 1, 0, false), ('sınırsız', null, 0, true)]) {
    testWidgets('"Kazanırsan +X" ipucu: $name', (t) async {
      await pumpView(t, game: Game(id: GameIds.dailyWord, title: 'Günün Kelimesi', reward: 20, playsPerDay: perDay, playsLeft: left));
      expect(find.bySemanticsLabel('Kazanırsan +20 BUAN'), shown ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('320×568 yazı 1.35 de taşmaz', (t) async {
    await pumpView(t, scale: 1.35, size: const Size(320, 568));
    expect(t.takeException(), isNull);
  });

  // 320 px, yazı 2.0: uyarı ve açılan satırla birlikte; tr/en, normal/Kolay Mod, açık/koyu.
  for (final (locale, easy, dark) in [('tr', false, false), ('tr', true, true), ('en', true, false), ('en', false, true)]) {
    testWidgets('320×568 yazı 2.0 $locale${easy ? ' Kolay Mod' : ''}${dark ? ' koyu' : ''}: ızgara, uyarı ve klavye taşmaz', (t) async {
      final enter = locale == 'tr' ? 'Gir' : 'Enter';
      await pumpView(t, scale: 2, easy: easy, dark: dark, locale: locale, size: const Size(320, 568));
      expect(t.takeException(), isNull);
      expect(find.bySemanticsLabel(enter), findsOneWidget);
      expect(find.byType(WordTile), findsNWidgets(5 * (easy ? 8 : 6)));
      await tapWord(t, 'K', enter: enter);
      expect(find.text(locale == 'tr' ? 'Kelime 5 harf olmalı' : 'The word must have 5 letters'), findsOneWidget);
      expect(t.takeException(), isNull);
      await tapWord(t, wrongWord().substring(1), enter: enter);
      await t.pump(const Duration(milliseconds: 500));
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 2));
      expect(t.takeException(), isNull);
    });
  }

  // 320 px, yazı 2.0: sonuç ekranı (aşağı kaydırarak) ve "Nasıl oynanır?" sayfası; tr/en, normal/Kolay Mod, açık/koyu.
  for (final (locale, easy, dark) in [('tr', false, true), ('tr', true, false), ('en', true, true), ('en', false, false)]) {
    testWidgets('320×568 yazı 2.0 $locale${easy ? ' Kolay Mod' : ''}${dark ? ' koyu' : ''}: sonuç ekranı ve tanıtım taşmaz', (t) async {
      await seedFinished([wrongWord(), today()], durationMs: 83000);
      await pumpView(t, scale: 2, easy: easy, dark: dark, locale: locale, size: const Size(320, 568));
      await t.pump(AppDurations.countUp);
      expect(find.text(locale == 'tr' ? 'Tebrikler!' : 'Well done!'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await t.pump();
      expect(t.takeException(), isNull);
      await t.tap(find.bySemanticsLabel(locale == 'tr' ? 'Nasıl oynanır?' : 'How to play'));
      await t.pump(const Duration(milliseconds: 400));
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 1));
    });
  }

  testWidgets('Gir: kutular sırayla döner, sonunda son renkler; klavye açılış bitince renklenir, bu arada giriş yok', (t) async {
    await pumpView(t);
    final wrong = wrongWord();
    final ev = evaluateGuess(wrong, today());
    final p = palette(t);
    final first = wrong[0];
    await tapWord(t, wrong);
    // Açılış başladı: hiçbir kutu henüz renkli değil, klavye de değil.
    for (var i = 0; i < 5; i++) {
      expect(fillOf(t, i), p.sf, reason: '$i. kutu');
    }
    await t.pump(const Duration(milliseconds: 350));
    expect(fillOf(t, 0), WordColors.fill(p, ev[0]), reason: 'ilk kutu döndü');
    expect(fillOf(t, 4), p.sf, reason: 'son kutu henüz dönmedi');
    expect(find.bySemanticsLabel(first), findsOneWidget, reason: 'klavye açılış bitmeden renklenmez');
    // Açılış sürerken yazılan harf yok sayılır.
    await t.tap(find.bySemanticsLabel(RegExp(r'^Z(,|$)')).last);
    await t.pump();

    // Kare kare (60 fps'e yakın) ilerle: kutular tek tek döner.
    for (var ms = 0; ms < WordReveal.reveal; ms += 16) {
      await t.pump(const Duration(milliseconds: 16));
    }
    for (var i = 0; i < 5; i++) {
      expect(fillOf(t, i), WordColors.fill(p, ev[i]), reason: '$i. kutu son renginde');
    }
    expect(find.bySemanticsLabel(RegExp('^${RegExp.escape(first)}, ')), findsOneWidget, reason: 'klavye renklendi');
    expect(find.bySemanticsLabel('1. harf Z'), findsNothing);
    await t.pump(const Duration(milliseconds: 300));
    expect(t.takeException(), isNull);
  });

  testWidgets('"Hareketi azalt": kutular ve klavye son hâliyle hemen, kazanınca sonuç hemen', (t) async {
    await pumpView(t, reduceMotion: true);
    final wrong = wrongWord();
    final ev = evaluateGuess(wrong, today());
    final p = palette(t);
    await tapWord(t, wrong);
    for (var i = 0; i < 5; i++) {
      expect(fillOf(t, i), WordColors.fill(p, ev[i]), reason: '$i. kutu');
    }
    expect(find.bySemanticsLabel(RegExp('^${RegExp.escape(wrong[0])}, ')), findsOneWidget);

    await tapWord(t, today());
    expect(find.text('Tebrikler!'), findsOneWidget);
    await t.pump(const Duration(seconds: 3)); // kutlama biter
  });

  testWidgets('eksik harfte uyarı; doğru kelimede sonuç ekranı, puan satırı ve paylaşım', (t) async {
    await pumpView(t, scale: 1.35);
    await t.tap(find.bySemanticsLabel(RegExp(r'^K(,|$)')).last);
    await t.pump();
    await t.tap(find.bySemanticsLabel('Gir'));
    await t.pump();
    expect(find.text('Kelime 5 harf olmalı'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Sil'));
    await t.pump();

    await tapWord(t, today());
    // Önce satır açılır ve dalgalanır, sonuç ekranı ardından gelir.
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Tebrikler!'), findsNothing);
    await t.pump(const Duration(milliseconds: WordReveal.wonTotal));
    await t.pump(GameScaffold.switchDuration);
    await t.pump(GameScaffold.switchDuration); // giden oyun gövdesi (üstteki "+20 BUAN" çipiyle) ağaçtan çıkar
    expect(find.text('Tebrikler!'), findsOneWidget);
    expect(find.text('Sonucu paylaş'), findsOneWidget);
    expect(find.text('+20 BUAN'), findsOneWidget);
    verify(() => repo.finish(GameIds.dailyWord, any())).called(1);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 3)); // kutlama biter
  });

  testWidgets('kaybedilmiş gün açılınca sonuç ve kelime gösterilir, taşma yok', (t) async {
    final word = today();
    final wrong = word == 'HAMAM' ? 'KUBBE' : 'HAMAM';
    await store.writeJson('${DailyWordViewModel.storagePrefix}${dayKeyOf(DateTime.now())}', {
      'guesses': List.filled(6, wrong),
      'max': 6,
      'result': const GameScoreResult().toJson(),
    });
    await pumpView(t, scale: 1.5, easy: true);
    expect(find.text('Yarın yine dene'), findsOneWidget);
    expect(find.bySemanticsLabel('Günün kelimesi: $word'), findsOneWidget);
    expect(find.textContaining('Yeni bulmaca'), findsOneWidget);
    verifyNever(() => repo.finish(any(), any()));
    await t.drag(find.byType(Scrollable).first, const Offset(0, -600));
    await t.pump();
    expect(t.takeException(), isNull);
  });
  testWidgets('tanıtım ilk açılışta bir kez; "?" aynı adımları açar', (t) async {
    await store.remove(GameIntro.storeKey(GameIds.dailyWord));
    await pumpView(t);
    await t.pump(); // ilk kareden sonra açılır
    await t.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('kelimesini 6 tahminde bul'), findsOneWidget);
    expect(find.text('Kelimede yok'), findsOneWidget);
    await t.ensureVisible(find.text('Anladım'));
    await t.tap(find.text('Anladım'));
    await t.pump(); // kapanış başlar
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Anladım'), findsNothing);

    // Yeniden açılış: tanıtım yok.
    await t.pumpWidget(const SizedBox());
    await pumpView(t);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Anladım'), findsNothing);

    // "?" düğmesi aynı sayfayı açar.
    await t.tap(find.bySemanticsLabel('Nasıl oynanır?'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('kelimesini 6 tahminde bul'), findsOneWidget);
    await t.ensureVisible(find.text('Anladım'));
    await t.tap(find.text('Anladım'));
    await t.pump(); // kapanış başlar
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Anladım'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('sonuç ekranı: tahmin ve süre istatistikleri, küçük ızgara, paylaş; turda değilse "Sıradaki" yok', (t) async {
    final wrong = wrongWord();
    await seedFinished([wrong, today()], durationMs: 83000);
    await pumpView(t, scale: 1.35);
    await t.pump(AppDurations.countUp);
    expect(find.text('Tebrikler!'), findsOneWidget);
    expect(find.text('Günün kelimesini 2/6 tahminde bildin.'), findsOneWidget);
    expect(find.text('Tahmin'), findsOneWidget);
    expect(find.text('2/6'), findsOneWidget);
    expect(find.text('Süre'), findsOneWidget);
    expect(find.text('1:23'), findsOneWidget);
    expect(find.byType(WordRow), findsNWidgets(2));
    expect(find.text('Sonucu paylaş'), findsOneWidget);
    expect(find.textContaining('Sıradaki'), findsNothing, reason: 'tur DI\'da yok');
    verifyNever(() => repo.finish(any(), any()));
    expect(t.takeException(), isNull);
  });

  group('Günün Turu düğmesi', () {
    // Tur havuzu büyüse de: Günün Kelimesi'nin turda olmadığı ilk gün ve turda olup sıradakinin Nerede Bu? olduğu ilk gün.
    DateTime dayWhere(bool Function(List<String> steps) ok) {
      for (var i = 0; i < 60; i++) {
        final d = DateTime(2026, 12, 1 + i, 10);
        if (ok(DailyTourController.pick(d, DailyTourController.pool))) return d;
      }
      throw StateError('uygun gün yok');
    }

    final notInTour = dayWhere((s) => !s.contains(GameIds.dailyWord));
    final inTour = dayWhere((s) {
      final i = s.indexOf(GameIds.dailyWord);
      return i >= 0 && s[(i + 1) % s.length] == GameIds.whereIsIt;
    });
    for (final (name, day, shown) in [('turda değil → yok', notInTour, false), ('turda → Sıradaki', inTour, true)]) {
      testWidgets(name, (t) async {
        final tour = DailyTourController(store, clock: () => day);
        sl.registerSingleton<DailyTourController>(tour);
        await tour.markFinished(GameIds.dailyWord, const GameFinish(sessionId: 'word', durationMs: 1, success: true, summary: 'Günün Kelimesi · 2/6'));
        await seedFinished([wrongWord(), today()]);
        await pumpView(t);
        await t.pump(AppDurations.countUp);
        expect(find.text('Tebrikler!'), findsOneWidget);
        expect(find.text('Sıradaki: Nerede Bu?'), shown ? findsOneWidget : findsNothing);
        expect(t.takeException(), isNull);
      });
    }
  });

  group('"doğru" şartı: oyun ekranındaki satır ve sonuç notu', () {
    String key() => '${DailyWordViewModel.storagePrefix}${dayKeyOf(DateTime.now())}';

    /// Günün Kelimesi'nin (ve Nerede Bu?'nun) olduğu tur; puan kuralı var ki tur kartı "kaçtı"yı yazsın.
    Future<DailyTourController> registerTour() async {
      final tour = DailyTourController(store);
      await tour.load(const [Game(id: GameIds.dailyWord, title: 'Kelime'), Game(id: GameIds.whereIsIt, title: 'Nerede')]);
      tour.rules = const TourRewardRules(daily: TourRewardRule(amount: 15));
      sl.registerSingleton<DailyTourController>(tour);
      return tour;
    }

    void registerThreshold(int value) => sl.registerSingleton<GameSettingsController>(
      GameSettingsController()..settings = GameSettings.of([GameSetting(gameId: GameIds.dailyWord, threshold: value)]),
    );

    // Kelime 3. tahminde bulundu, şart 2 tahmin.
    Future<void> seedLate() => store.writeJson(key(), {
      'guesses': [wrongWord(), wrongWord(), today()],
      'max': 6,
      'threshold': 2,
      'result': const GameScoreResult().toJson(),
    });

    testWidgets('turda: şarttan sonra bulunan kelime kutlanır, altında tur notu; tur kartı da "kaçtı" der', (t) async {
      final tour = await registerTour();
      await tour.markFinished(GameIds.dailyWord, const GameFinish(sessionId: 'word', durationMs: 1, success: false));
      await seedLate();
      await pumpView(t);
      await t.pump(AppDurations.countUp);
      expect(find.text('Tebrikler!'), findsOneWidget);
      expect(find.text('Buldun! Günün Turu için en çok 2 tahminde bulman gerekiyordu, 3 tahminde buldun.'), findsOneWidget);
      expect(find.textContaining('kaçtı'), findsWidgets);
      expect(t.takeException(), isNull);
    });

    testWidgets('turda değil: not turdan söz etmez', (t) async {
      await seedLate();
      await pumpView(t);
      await t.pump(AppDurations.countUp);
      expect(find.text('Tebrikler!'), findsOneWidget);
      expect(find.text('Buldun! Doğru sayılması için en çok 2 tahminde bulman gerekiyordu, 3 tahminde buldun.'), findsOneWidget);
      expect(find.textContaining('Günün Turu için'), findsNothing);
    });

    testWidgets('şart tuttuysa ya da kelime bulunamadıysa not yok', (t) async {
      await seedFinished([wrongWord(), today()]);
      await pumpView(t);
      await t.pump(AppDurations.countUp);
      expect(find.byType(GameThresholdNote), findsNothing);

      await t.pumpWidget(const SizedBox());
      await store.writeJson(key(), {'guesses': List.filled(6, wrongWord()), 'max': 6, 'threshold': 2, 'result': const GameScoreResult().toJson()});
      await pumpView(t);
      expect(find.text('Yarın yine dene'), findsOneWidget);
      expect(find.byType(GameThresholdNote), findsNothing);
    });

    testWidgets('oynarken: şart hak sayısına eşitse satır yok; Kolay Modda (8 hak) "en çok 6 tahmin"', (t) async {
      await registerTour();
      await pumpView(t);
      expect(find.byType(GameRuleHint), findsNothing);

      await t.pumpWidget(const SizedBox());
      await pumpView(t, easy: true);
      expect(find.text('Tur için en çok 6 tahmin'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('oynarken: panel eşiği satıra gelir; turda değilse satır yok', (t) async {
      registerThreshold(3);
      await pumpView(t);
      expect(find.byType(GameRuleHint), findsNothing, reason: 'tur kayıtlı değil');

      await t.pumpWidget(const SizedBox());
      await registerTour();
      await pumpView(t);
      expect(find.text('Tur için en çok 3 tahmin'), findsOneWidget);
    });

    testWidgets('oynarken: tur hakkı bitince satır sınırın geçildiğini söyler; 320 px yazı 2.0 Kolay Modda taşmaz', (t) async {
      await registerTour();
      await store.writeJson(key(), {'guesses': List.filled(6, wrongWord()), 'max': 8});
      await pumpView(t, easy: true, scale: 2, size: const Size(320, 568));
      expect(find.text('Tur sınırını geçtin; kelimeyi yine bul.'), findsOneWidget);
      expect(find.byType(WordTile), findsNWidgets(5 * 8));
      expect(t.takeException(), isNull);
    });
  });
}
