import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/data/word_rules.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/view/daily_word_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/view_model/daily_word_view_model.dart';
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
    SharedPreferences.setMockInitialValues({});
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
          theme: AppTheme.light,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: easy),
            child: child!,
          ),
          home: DailyWordView(game: game),
        ),
      ),
    );
    await t.pump();
  }

  String today() => dailyAnswer(DateTime.now());

  Future<void> tapWord(WidgetTester t, String word) async {
    for (final ch in word.split('')) {
      await t.tap(find.bySemanticsLabel(RegExp('^${RegExp.escape(ch)}(,|\$)')).last);
      await t.pump();
    }
    await t.tap(find.bySemanticsLabel('Gir'));
    await t.pump();
  }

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
      expect(find.text('Kazanırsan +20 BUAN'), shown ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('320×568 yazı 1.35 de taşmaz', (t) async {
    await pumpView(t, scale: 1.35, size: const Size(320, 568));
    expect(t.takeException(), isNull);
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
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Buldun!'), findsOneWidget);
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
    expect(find.text('Bu sefer olmadı'), findsOneWidget);
    expect(find.bySemanticsLabel('Günün kelimesi: $word'), findsOneWidget);
    expect(find.textContaining('Yeni kelime'), findsOneWidget);
    verifyNever(() => repo.finish(any(), any()));
    await t.drag(find.byType(Scrollable).first, const Offset(0, -600));
    await t.pump();
    expect(t.takeException(), isNull);
  });
}
