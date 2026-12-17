import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/view_model/memory_game_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/memory_game_view.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements GamesRepository {}

/// Sembolün iki kartının yeri.
(int, int) _pairOf(MemoryGameViewModel vm, int symbol) {
  final idx = [
    for (var i = 0; i < vm.deck.length; i++)
      if (vm.deck[i] == symbol) i,
  ];
  return (idx[0], idx[1]);
}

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
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult()));
    await sl.reset();
    sl
      ..registerSingleton<CacheStore>(store)
      ..registerSingleton<GamesRepository>(repo);
  });

  tearDown(() => sl.reset());

  group('MemoryGameViewModel', () {
    MemoryGameViewModel make({DateTime Function()? clock, Duration delay = Duration.zero}) =>
        MemoryGameViewModel(repo, gameId: GameIds.memory, pairs: 2, store: store, random: math.Random(1), clock: clock, mismatchDelay: delay);

    Future<void> play(MemoryGameViewModel vm, {required bool miss}) async {
      final (a0, a1) = _pairOf(vm, 0);
      final (b0, b1) = _pairOf(vm, 1);
      if (miss) {
        await vm.flip(a0);
        await vm.flip(b0);
      }
      for (final i in [a0, a1, b0, b1]) {
        await vm.flip(i);
      }
    }

    test('rekor: en az hamle cihazda saklanır, yalnız geçilince yenilenir', () async {
      final vm = make();
      expect(vm.best, isNull);
      await play(vm, miss: true);
      expect(vm.moves, 3);
      expect(vm.best, 3);
      expect(vm.isNewBest, isFalse, reason: 'ilk bitiş rekor sayılmaz');
      expect(store.readString(MemoryGameViewModel.bestKey), '3');

      final again = make();
      expect(again.best, 3, reason: 'rekor cihazdan okunur');
      await play(again, miss: false);
      expect(again.best, 2);
      expect(again.isNewBest, isTrue);
      expect(store.readString(MemoryGameViewModel.bestKey), '2');

      again.restart();
      expect(again.isNewBest, isFalse);
      await play(again, miss: true);
      expect(again.best, 2);
      expect(again.isNewBest, isFalse);
      expect(store.readString(MemoryGameViewModel.bestKey), '2');
    });

    test('süre ilk kartla başlar, son eşleşmede durur; gönderilen süre değişmez', () async {
      var now = DateTime(2026, 12, 16, 10);
      final vm = make(clock: () => now);
      expect(vm.started, isFalse);
      expect(vm.elapsed, Duration.zero);
      final (a0, a1) = _pairOf(vm, 0);
      final (b0, b1) = _pairOf(vm, 1);
      await vm.flip(a0);
      now = now.add(const Duration(seconds: 5));
      expect(vm.elapsed, const Duration(seconds: 5));
      await vm.flip(a1);
      await vm.flip(b0);
      now = now.add(const Duration(seconds: 7));
      await vm.flip(b1);
      expect(vm.finished, isTrue);
      now = now.add(const Duration(minutes: 1));
      expect(vm.elapsed, const Duration(seconds: 12));
      final sent = verify(() => repo.finish(GameIds.memory, captureAny())).captured.single as GameFinish;
      expect(sent.durationMs, 12000);
      expect(sent.moves, 2);
    });

    test('eşleşmeyen çift kapanmayı beklerken işaretlidir', () async {
      final vm = make(delay: const Duration(milliseconds: 10));
      final (a0, _) = _pairOf(vm, 0);
      final (b0, _) = _pairOf(vm, 1);
      await vm.flip(a0);
      final closing = vm.flip(b0);
      expect(vm.isMismatched(a0) && vm.isMismatched(b0), isTrue);
      await closing;
      expect(vm.isMismatched(a0), isFalse);
      expect(vm.isFaceUp(a0) || vm.isFaceUp(b0), isFalse);
    });
  });

  group('MemoryGameView', () {
    const game = Game(id: GameIds.memory, title: 'Hafıza', kind: GameKind.memory);
    final board = find.byType(MemoryGameBoard);
    Finder card(int i) => find.descendant(of: board, matching: find.byType(Pressable)).at(i);
    final backs = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_CardBack');
    Finder backOf(int i) => find.descendant(of: card(i), matching: backs);
    final checks = find.descendant(of: board, matching: find.byWidgetPredicate((w) => w is AppIcon && w.path == AppIcons.check));
    // Üst şeritteki "?" düğmesinin ikonu (düğmenin türünden bağımsız).
    final help = find.byWidgetPredicate((w) => w is AppIcon && w.path == AppIcons.question);
    const intro1 = 'Bir karta dokunup çevir, sonra eşini bul.';

    Iterable<Transform> transforms(WidgetTester t, int i) => t.widgetList<Transform>(find.descendant(of: card(i), matching: find.byType(Transform)));

    /// Kart Y ekseninde dönüyor (perspektifli dönüş matrisinde sin terimi).
    bool turning(WidgetTester t, int i) => transforms(t, i).any((w) => w.transform.entry(0, 2).abs() > .01);

    /// Kart yatay sallanıyor.
    bool shaking(WidgetTester t, int i) => transforms(t, i).any((w) => w.transform.entry(0, 3).abs() > 1);

    /// Kartın büyüme oranı (nabız).
    double scaleOf(WidgetTester t, int i) => transforms(t, i).map((w) => w.transform.entry(1, 1)).reduce(math.max);

    /// Karta dokunur; dönüş başlamış olur (ilk karede geçen süre 0), sonraki `pump(d)` d kadar ilerletir.
    Future<void> tapCard(WidgetTester t, int i) async {
      await t.tap(card(i));
      await t.pump();
      await t.pump();
    }

    MemoryGameViewModel vmOf(WidgetTester t) => Provider.of<MemoryGameViewModel>(t.element(board), listen: false);

    /// Oyunu tam sayfa ([MemoryGameView]) kurar (tanıtım önceden görülmüş sayılır; yoksa ilk açılışta üstte durur).
    Future<MemoryGameViewModel> open(
      WidgetTester t, {
      double scale = 1,
      bool still = false,
      bool easy = false,
      String locale = 'tr',
      bool dark = false,
      Size size = const Size(400, 900),
      bool introSeen = true,
      Game pageGame = game,
    }) async {
      if (introSeen) await store.writeBool(GameIntro.storeKey(GameIds.memory), value: true);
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
              data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: still || easy),
              child: child!,
            ),
            home: MemoryGameView(game: pageGame, repository: repo, store: store),
          ),
        ),
      );
      await t.pumpAndSettle();
      return vmOf(t);
    }

    /// Kalan çiftleri görünüm modeliyle eşleştirir.
    Future<void> finish(MemoryGameViewModel vm) async {
      for (var s = 0; s < vm.pairs; s++) {
        final (x, y) = _pairOf(vm, s);
        if (!vm.isFaceUp(x)) await vm.flip(x);
        if (!vm.isFaceUp(y)) await vm.flip(y);
      }
    }

    testWidgets('kart perspektifle döner; çift eşleşince nabız atar ve "tamam" görünümünde açık kalır', (t) async {
      final semantics = t.ensureSemantics();
      final vm = await open(t);
      final (a0, a1) = _pairOf(vm, 0);
      expect(backs, findsNWidgets(12));

      await tapCard(t, a0);
      await t.pump(const Duration(milliseconds: 90));
      expect(turning(t, a0), isTrue, reason: 'anında değil, dönerek açılır');
      expect(backOf(a0), findsOneWidget, reason: 'dönüşün ilk yarısında arka yüz');
      await t.pump(const Duration(milliseconds: 200));
      expect(turning(t, a0), isFalse);
      expect(backOf(a0), findsNothing);
      expect(find.bySemanticsLabel('Koza'), findsOneWidget);

      await tapCard(t, a1);
      await t.pump(const Duration(milliseconds: 250)); // ikinci kart açıldı, nabız başlıyor
      await t.pump(const Duration(milliseconds: 110));
      expect(scaleOf(t, a0), greaterThan(1.03), reason: 'iki kart birlikte nabız atar');
      expect(scaleOf(t, a1), greaterThan(1.03));

      await t.pumpAndSettle();
      expect(scaleOf(t, a1), 1);
      expect(find.bySemanticsLabel('Koza, eşleşti'), findsNWidgets(2));
      expect(t.widgetList<AnimatedOpacity>(find.ancestor(of: checks, matching: find.byType(AnimatedOpacity))).map((w) => w.opacity), [1, 1]);
      expect(backs, findsNWidgets(10));
      expect(find.bySemanticsLabel('Hamle: 1'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('eşleşmeyen çift açılınca sallanır, kısa bekler, sonra dönerek kapanır', (t) async {
      final semantics = t.ensureSemantics();
      final vm = await open(t);
      final (a0, _) = _pairOf(vm, 0);
      final (b0, _) = _pairOf(vm, 1);

      await tapCard(t, a0);
      await t.pump(const Duration(milliseconds: 300));
      await tapCard(t, b0);
      await t.pump(const Duration(milliseconds: 300));
      expect(backs, findsNWidgets(10), reason: 'iki kart da açık bekliyor');
      expect(vm.isMismatched(a0) && vm.isMismatched(b0), isTrue);
      await t.pump();
      await t.pump(const Duration(milliseconds: 32));
      expect(shaking(t, a0) && shaking(t, b0), isTrue, reason: 'ikinci kart açılınca ikisi sallanır');

      await t.pump(vm.mismatchDelay - const Duration(milliseconds: 332)); // görünüm modeli kapatır
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(turning(t, a0) && turning(t, b0), isTrue, reason: 'anında değil, dönerek kapanır');

      await t.pumpAndSettle();
      expect(backs, findsNWidgets(12));
      expect(find.bySemanticsLabel('Kapalı kart ${a0 + 1}'), findsOneWidget);
      expect(find.bySemanticsLabel('Hamle: 1'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('titreşim: ilk kart seçim, eşleşmeyen yanlış, eşleşme doğru, son çift kazanma', (t) async {
      final haptics = <Object?>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments);
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      final vm = await open(t, still: true);
      final (a0, a1) = _pairOf(vm, 0);
      final (b0, _) = _pairOf(vm, 1);

      await t.tap(card(a0));
      await t.pump();
      expect(haptics.last, 'HapticFeedbackType.selectionClick');
      await t.tap(card(b0));
      await t.pump();
      expect(haptics.last, isNull, reason: 'yanlış: düz titreşim');
      await t.pump(vm.mismatchDelay);
      await t.tap(card(a0));
      await t.pump();
      await t.tap(card(a1));
      await t.pump();
      expect(haptics.last, 'HapticFeedbackType.mediumImpact');
      for (var s = 1; s < vm.pairs; s++) {
        final (x, y) = _pairOf(vm, s);
        await t.tap(card(x));
        await t.pump();
        await t.tap(card(y));
        await t.pump();
      }
      expect(haptics.last, 'HapticFeedbackType.heavyImpact');
      expect(haptics.where((h) => h == 'HapticFeedbackType.heavyImpact'), hasLength(1));
    });

    testWidgets('bitince ortak sonuç paneli: hamle, süre, rekor; Tekrar oyna yeni dağıtım açar', (t) async {
      final semantics = t.ensureSemantics();
      await store.writeString(MemoryGameViewModel.bestKey, '99');
      final vm = await open(t);
      expect(find.bySemanticsLabel('En iyi: 99 hamle'), findsOneWidget);

      for (var s = 0; s < vm.pairs; s++) {
        final (x, y) = _pairOf(vm, s);
        await t.tap(card(x));
        await t.pump();
        await t.tap(card(y));
        await t.pump();
      }
      await t.pump(const Duration(milliseconds: 250));
      expect(find.byType(GameResultPanel), findsNothing, reason: 'sonuç son çift görüldükten sonra gelir');

      await t.pumpAndSettle();
      expect(find.byType(GameResultPanel), findsOneWidget);
      expect(board, findsNothing);
      expect(find.text('Yeni rekor!'), findsOneWidget);
      expect(find.text('Hepsini eşleştirdin!'), findsOneWidget);
      expect(find.bySemanticsLabel('Hamle: 6'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Süre: \d+:\d\d$')), findsOneWidget);
      expect(find.bySemanticsLabel('En iyi: 6'), findsOneWidget);
      expect(find.text('Sonucu paylaş'), findsOneWidget);
      expect(store.readString(MemoryGameViewModel.bestKey), '6');
      final sent = verify(() => repo.finish(GameIds.memory, captureAny())).captured.single as GameFinish;
      expect(sent.moves, 6);

      await t.ensureVisible(find.text('Tekrar oyna'));
      await t.tap(find.text('Tekrar oyna'));
      await t.pumpAndSettle();
      expect(find.byType(GameResultPanel), findsNothing);
      expect(backs, findsNWidgets(12), reason: 'yeni dağıtım kapalı başlar');
      expect(find.bySemanticsLabel('Hamle: 0'), findsOneWidget);
      expect(find.bySemanticsLabel('En iyi: 6 hamle'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('puan gönderilemezse panel Tekrar dene gösterir, Tekrar oyna gizlenir; puansız oyunda Tekrar oyna kalır', (t) async {
      when(() => repo.finish(any(), any())).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = await open(t, pageGame: game.copyWith(reward: 50));
      await finish(vm);
      await t.pumpAndSettle();
      expect(find.text('Tekrar oyna'), findsNothing);
      when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult()));
      await t.ensureVisible(find.text('Tekrar dene'));
      await t.tap(find.text('Tekrar dene'));
      await t.pumpAndSettle();
      expect(vm.submitFailed, isFalse);
      expect(find.text('Tekrar oyna'), findsOneWidget);

      when(() => repo.finish(any(), any())).thenAnswer((_) async => const Failure(NetworkException()));
      await t.pumpWidget(const SizedBox());
      final free = await open(t); // puansız (reward 0): panel puan satırı çizmez
      await finish(free);
      await t.pumpAndSettle();
      expect(free.submitFailed, isTrue);
      expect(find.text('Tekrar dene'), findsNothing);
      expect(find.text('Tekrar oyna'), findsOneWidget);
    });

    testWidgets('hareketi azalt: dönüş, nabız ve sonuç beklemeden son hâlinde', (t) async {
      final vm = await open(t, still: true);
      final (a0, a1) = _pairOf(vm, 0);
      final (b0, b1) = _pairOf(vm, 1);
      final (c0, _) = _pairOf(vm, 2);

      await t.tap(card(a0));
      await t.pump();
      expect(backOf(a0), findsNothing);
      expect(turning(t, a0), isFalse);

      await t.tap(card(a1));
      await t.pump();
      expect(t.widgetList<AnimatedOpacity>(find.ancestor(of: checks, matching: find.byType(AnimatedOpacity))).map((w) => w.opacity), [1, 1]);
      expect(scaleOf(t, a1), 1);

      await t.tap(card(b0));
      await t.pump();
      await t.tap(card(c0));
      await t.pump();
      expect(backs, findsNWidgets(8));
      expect(shaking(t, b0), isFalse);
      await t.pump(vm.mismatchDelay);
      expect(backs, findsNWidgets(10), reason: 'eşleşmeyen çift hemen kapandı');

      await t.tap(card(b0));
      await t.pump();
      await t.tap(card(b1));
      await t.pump();
      for (var s = 2; s < vm.pairs; s++) {
        final (x, y) = _pairOf(vm, s);
        await t.tap(card(x));
        await t.pump();
        await t.tap(card(y));
        await t.pump();
      }
      expect(find.text('Hepsini eşleştirdin!'), findsOneWidget, reason: 'sonuç beklemeden');
      expect(board, findsNothing);
    });

    testWidgets('tanıtım yalnız ilk açılışta; ? düğmesi yeniden açar', (t) async {
      await open(t, introSeen: false);
      expect(find.text(intro1), findsOneWidget);
      expect(store.readBool(GameIntro.storeKey(GameIds.memory)), isTrue);
      await t.tap(find.text('Anladım'));
      await t.pumpAndSettle();
      expect(find.text(intro1), findsNothing);

      await t.pumpWidget(const SizedBox());
      await open(t, introSeen: false);
      expect(board, findsOneWidget);
      expect(find.text(intro1), findsNothing, reason: 'ikinci açılışta tanıtım yok');

      await t.tap(help);
      await t.pumpAndSettle();
      expect(find.text(intro1), findsOneWidget);
    });

    testWidgets('tam sayfa (GameScaffold): ? düğmesi, oyun alanı, sonuç paneli', (t) async {
      final vm = await open(t);
      expect(find.byType(GameScaffold), findsOneWidget);
      expect(find.text('Hafıza Kartları'), findsOneWidget);
      expect(help, findsOneWidget);
      await finish(vm);
      await t.pumpAndSettle();
      expect(find.byType(GameResultPanel), findsOneWidget);
      await t.ensureVisible(find.text('Tekrar oyna'));
      await t.tap(find.text('Tekrar oyna'));
      await t.pumpAndSettle();
      expect(backs, findsNWidgets(12));
    });

    for (final (locale, dark, easy) in [('tr', false, false), ('en', true, true), ('tr', true, true), ('en', false, false)]) {
      testWidgets('320 px, yazı ×2: $locale ${dark ? 'koyu' : 'açık'}${easy ? ', Kolay Mod' : ''} — oyun, tanıtım ve sonuç sığar', (t) async {
        await store.writeString(MemoryGameViewModel.bestKey, '99');
        final vm = await open(t, scale: 2, easy: easy, locale: locale, dark: dark, size: const Size(320, 1600), introSeen: false);
        final gotIt = find.text(locale == 'tr' ? 'Anladım' : 'Got it');
        expect(gotIt, findsOneWidget);
        expect(t.takeException(), isNull);
        await t.ensureVisible(gotIt);
        await t.tap(gotIt);
        await t.pumpAndSettle();
        expect(gotIt, findsNothing);
        final (a0, a1) = _pairOf(vm, 0);
        await vm.flip(a0);
        await vm.flip(a1);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await finish(vm);
        await t.pumpAndSettle();
        expect(find.text(locale == 'tr' ? 'Tekrar oyna' : 'Play again'), findsOneWidget);
        expect(find.text(locale == 'tr' ? 'Yeni rekor!' : 'New best!'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  });
}
