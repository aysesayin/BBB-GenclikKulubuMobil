import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/app_button.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game_settings.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/tour_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/daily_tour_store.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/groups/data/group_bank.dart';
import 'package:bbb_genclik_kulubu_app/features/games/groups/view/groups_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/groups/view_model/groups_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/groups/widgets/mistake_dots.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/tour_next_button.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/data/word_rules.dart';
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
    // Tanıtım görülmüş: alt sayfa oyunu örtmesin (tanıtımın kendi testi bunu siler).
    SharedPreferences.setMockInitialValues({GameIntro.storeKey(GameIds.groups): true});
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
    Size size = const Size(360, 640),
    String locale = 'tr',
    bool dark = false,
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
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: easy),
            child: child!,
          ),
          home: GroupsView(repository: repo, store: store),
        ),
      ),
    );
    await t.pump();
  }

  // Görünüm kendi saatini kullanır: bugünün bulmacası.
  GroupPuzzle today() => GroupBank.daily(dayNumberOf(DateTime.now()));

  testWidgets('bir grubun 4 kelimesi seçilip Gönder\'e basılınca renkli şerit açılır', (t) async {
    await pumpView(t);
    expect(t.takeException(), isNull);
    expect(find.text('Dörtlü Bul'), findsOneWidget);
    expect(find.byType(GroupBand), findsNothing);
    expect(find.bySemanticsLabel('4 hata hakkın kaldı'), findsOneWidget);

    final group = today().groups[1];
    for (final w in group.words) {
      await t.tap(find.bySemanticsLabel(w));
      await t.pump();
    }
    for (final w in group.words) {
      expect(find.bySemanticsLabel('$w, seçili'), findsOneWidget);
    }
    await t.tap(find.text('Gönder'));
    // Gönderim artık kısa bir sıçrama ve toplanmayla açılıyor.
    await t.pumpAndSettle();

    expect(find.byType(GroupBand), findsOneWidget);
    expect(find.text(trUpper(group.category.titleTr)), findsOneWidget);
    expect(find.text(group.words.join(', ')), findsOneWidget);
    for (final w in group.words) {
      expect(find.bySemanticsLabel(w), findsNothing, reason: 'açılan kelime tahtadan kalkar');
    }
    expect(find.bySemanticsLabel('4 hata hakkın kaldı'), findsOneWidget);
    verifyNever(() => repo.finish(any(), any()));
    expect(t.takeException(), isNull);
  });

  testWidgets('320×568, Kolay Mod 1.5: yanlış tahmin uyarısıyla taşma yok', (t) async {
    await pumpView(t, scale: 1.5, easy: true, size: const Size(320, 568));
    final p = today();
    for (final w in [p.groups[0].words[0], p.groups[0].words[1], p.groups[3].words[0], p.groups[3].words[1]]) {
      await t.tap(find.bySemanticsLabel(w));
      await t.pump();
    }
    await t.ensureVisible(find.text('Gönder'));
    await t.tap(find.text('Gönder'));
    await t.pump();
    expect(find.text('Bu dördü aynı grupta değil.'), findsOneWidget);
    expect(find.bySemanticsLabel('3 hata hakkın kaldı'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  Future<void> tapWord(WidgetTester t, String w) async {
    await t.ensureVisible(find.bySemanticsLabel(w));
    await t.tap(find.bySemanticsLabel(w));
    await t.pump();
  }

  GroupsViewModel viewModel(WidgetTester t) => Provider.of<GroupsViewModel>(t.element(find.byType(MistakeDots)), listen: false);

  /// VM üzerinden dört farklı yanlış tahmin (grup 0 ve 1'den ikişer kelime): oyun kaybedilir.
  Future<void> loseByVm(WidgetTester t) async {
    final vm = viewModel(t);
    final a = today().groups[0].words, b = today().groups[1].words;
    for (var n = 0; n < 4; n++) {
      vm.clearSelection();
      for (final w in [a[n], a[(n + 1) % 4], b[n], b[(n + 1) % 4]]) {
        vm.toggle(w);
      }
      await vm.submitGuess();
    }
    expect(vm.lost, isTrue);
  }

  /// Her şeridin en yakın FadeTransition atasının saydamlığı (şerit sırasıyla).
  List<double> bandOpacities(WidgetTester t) => [
    for (final e in find.byType(GroupBand).evaluate())
      t.widget<FadeTransition>(find.ancestor(of: find.byWidget(e.widget), matching: find.byType(FadeTransition)).first).opacity.value,
  ];

  testWidgets('Karıştır: aynı 16 kelime aynı 16 yerde, yalnız sıraları değişir', (t) async {
    await pumpView(t);
    final words = today().board;
    Map<String, Offset> centers() => {
      for (final w in words)
        w: Offset(t.getCenter(find.bySemanticsLabel(w)).dx.roundToDouble(), t.getCenter(find.bySemanticsLabel(w)).dy.roundToDouble()),
    };
    final before = centers();
    await t.tap(find.text('Karıştır'));
    await t.pump();
    // Karolar kayarak gidiyor.
    expect(t.hasRunningAnimations, isTrue);
    await t.pumpAndSettle();
    final after = centers();
    expect(after.values.toSet(), before.values.toSet());
    expect(words.where((w) => after[w] != before[w]), isNotEmpty);
    expect(viewModel(t).board, unorderedEquals(words));
    expect(t.takeException(), isNull);
  });

  testWidgets('Seçimi kaldır: tüm seçim kalkar', (t) async {
    await pumpView(t);
    final b = today().board;
    for (final w in b.take(3)) {
      await tapWord(t, w);
    }
    expect(find.bySemanticsLabel(RegExp(r', seçili$')), findsNWidgets(3));
    await t.tap(find.text('Seçimi kaldır'));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp(r', seçili$')), findsNothing);
    for (final w in b.take(3)) {
      expect(find.bySemanticsLabel(w), findsOneWidget);
    }
    expect(viewModel(t).selected, isEmpty);
  });

  testWidgets('doğru grup: önce sıçrayıp toplanır, sonra şerit belirir; kalan 12 karo şeridin altında', (t) async {
    await pumpView(t);
    final p = today();
    final group = p.groups[2];
    for (final w in group.words) {
      await tapWord(t, w);
    }
    await t.tap(find.text('Gönder'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 200));
    // Sıçrama sürüyor: şerit yok, karolar seçili.
    expect(find.byType(GroupBand), findsNothing);
    for (final w in group.words) {
      expect(find.bySemanticsLabel('$w, seçili'), findsOneWidget);
    }
    await t.pump(const Duration(milliseconds: 300));
    // Toplanma başladı: şerit henüz yok.
    expect(find.byType(GroupBand), findsNothing);
    await t.pumpAndSettle();

    expect(find.byType(GroupBand), findsOneWidget);
    expect(find.text(trUpper(group.category.titleTr)), findsOneWidget);
    for (final w in group.words) {
      expect(find.bySemanticsLabel(w), findsNothing);
    }
    final bandBottom = t.getBottomLeft(find.byType(GroupBand)).dy;
    for (final w in p.board.where((w) => !group.words.contains(w))) {
      expect(t.getTopLeft(find.bySemanticsLabel(w)).dy, greaterThan(bandBottom), reason: w);
    }
    expect(find.bySemanticsLabel('4 hata hakkın kaldı'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('hareketi azalt (Kolay Mod): doğru tahmin ve kayıp tek karede son hâlinde', (t) async {
    await pumpView(t, easy: true);
    final g = today().groups[3];
    for (final w in g.words) {
      await tapWord(t, w);
    }
    await t.ensureVisible(find.text('Gönder'));
    await t.tap(find.text('Gönder'));
    await t.pump();
    expect(find.byType(GroupBand), findsOneWidget);
    expect(find.text(trUpper(g.category.titleTr)), findsOneWidget);
    for (final w in g.words) {
      expect(find.bySemanticsLabel(w), findsNothing);
    }

    await loseByVm(t);
    await t.pump();
    expect(find.text('Yarın yine dene'), findsOneWidget);
    expect(find.byType(GroupBand), findsNWidgets(4));
    expect(bandOpacities(t), everyElement(1.0));
    expect(t.takeException(), isNull);
  });

  testWidgets('kaybedince bulunamayan gruplar sırayla açılır', (t) async {
    await pumpView(t);
    await loseByVm(t);
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
    expect(find.byType(GroupBand), findsNWidgets(4));
    final mid = bandOpacities(t);
    expect(mid.first, greaterThan(0));
    expect(mid.last, 0);
    await t.pumpAndSettle();
    expect(bandOpacities(t), everyElement(1.0));
    expect(t.takeException(), isNull);
  });

  testWidgets('yanlış tahminde yalnız seçili karolar sallanır', (t) async {
    await pumpView(t);
    final p = today();
    final sel = [p.groups[0].words[0], p.groups[0].words[1], p.groups[1].words[0], p.groups[1].words[1]];
    for (final w in sel) {
      await tapWord(t, w);
    }
    await t.pumpAndSettle();
    final other = p.groups[2].words.first;
    final before = {for (final w in [...sel, other]) w: t.getTopLeft(find.bySemanticsLabel(w == other ? w : '$w, seçili'))};
    await t.tap(find.text('Gönder'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 340)); // sıçrama bitti, tahmin işlendi
    await t.pump(); // sallanma kurulur
    await t.pump(const Duration(milliseconds: 16)); // ilk kare: sallanmanın başlangıcı
    await t.pump(const Duration(milliseconds: 30));
    final moved = [for (final w in sel) t.getTopLeft(find.bySemanticsLabel('$w, seçili')).dx != before[w]!.dx];
    expect(moved, everyElement(isTrue));
    expect(t.getTopLeft(find.bySemanticsLabel(other)), before[other]);
    await t.pumpAndSettle();
    for (final w in sel) {
      expect(t.getTopLeft(find.bySemanticsLabel('$w, seçili')), before[w]);
    }
    expect(find.bySemanticsLabel('3 hata hakkın kaldı'), findsOneWidget);
  });

  testWidgets('tanıtım yalnız ilk açılışta çıkar; "?" yeniden açar', (t) async {
    SharedPreferences.setMockInitialValues({});
    store = await CacheStore.create();
    prefs = UiPrefsController(store);
    await pumpView(t);
    await t.pumpAndSettle();
    expect(find.text('Anladım'), findsOneWidget);
    expect(find.text('16 kelimenin içinde 4 gizli grup var, her grupta 4 kelime.'), findsOneWidget);
    expect(store.readBool(GameIntro.storeKey(GameIds.groups)), isTrue);
    await t.ensureVisible(find.text('Anladım'));
    await t.tap(find.text('Anladım'));
    await t.pumpAndSettle();
    expect(find.text('Anladım'), findsNothing);

    // Yeniden açılış: tanıtım yok.
    await t.pumpWidget(const SizedBox());
    await pumpView(t);
    await t.pumpAndSettle();
    expect(find.text('Anladım'), findsNothing);

    // "?" aynı adımları açar.
    await t.tap(find.bySemanticsLabel('Nasıl oynanır?'));
    await t.pumpAndSettle();
    expect(find.text('Anladım'), findsOneWidget);
  });

  testWidgets('sonuç paneli: bulunan grup, hata ve süre; gruplar önizlemede', (t) async {
    await pumpView(t);
    await loseByVm(t);
    await t.pumpAndSettle();
    expect(find.byType(GameResultPanel), findsOneWidget);
    expect(find.bySemanticsLabel('Doğru: 0/4'), findsOneWidget);
    expect(find.bySemanticsLabel('Hata: 4'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Süre: \d+:\d\d$')), findsOneWidget);
    expect(find.byType(GroupBand), findsNWidgets(4));
    expect(find.text('Gönder'), findsNothing, reason: 'alt şerit kalkar');
    expect(t.takeException(), isNull);
  });

  group('Günün Turu düğmesi', () {
    Finder tourButton() => find.descendant(of: find.byType(TourNextButton), matching: find.byType(AppButton));

    testWidgets('tur kayıtlı değilse çizilmez', (t) async {
      await pumpView(t);
      await loseByVm(t);
      await t.pumpAndSettle();
      expect(find.byType(TourNextButton), findsOneWidget);
      expect(tourButton(), findsNothing);
    });

    testWidgets('oyun bugünün turunda değilse çizilmez', (t) async {
      final tour = DailyTourController(store);
      await tour.load(const [Game(id: GameIds.dailyWord, title: 'Kelime'), Game(id: GameIds.puzzle, title: 'Yapboz')]);
      sl.registerSingleton<DailyTourController>(tour);
      await pumpView(t);
      await loseByVm(t);
      await tour.markFinished(GameIds.groups, const GameFinish(sessionId: 's', durationMs: 0));
      await t.pumpAndSettle();
      expect(tour.today?.contains(GameIds.groups), isFalse);
      expect(tourButton(), findsNothing);
    });

    testWidgets('turdaysa bitince sıradaki oyunu gösterir', (t) async {
      final tour = DailyTourController(store);
      await tour.load(const [Game(id: GameIds.groups, title: 'Dörtlü'), Game(id: GameIds.dailyWord, title: 'Kelime')]);
      sl.registerSingleton<DailyTourController>(tour);
      await pumpView(t);
      await loseByVm(t);
      await tour.markFinished(GameIds.groups, const GameFinish(sessionId: 's', durationMs: 0));
      await t.pumpAndSettle();
      expect(tourButton(), findsOneWidget);
      expect(find.textContaining('Sıradaki'), findsOneWidget);
    });
  });

  for (final (locale, dark, easy) in [('tr', false, false), ('en', true, false), ('tr', true, true)]) {
    final scale = easy ? 1.5 : 2.0;
    testWidgets('320×568, yazı $scale${easy ? ' (Kolay Mod)' : ''}, $locale${dark ? ', koyu' : ''}: oyun ve sonuçta taşma yok', (t) async {
      await pumpView(t, scale: scale, easy: easy, size: const Size(320, 568), locale: locale, dark: dark);
      final p = today();
      for (final w in [p.groups[0].words[0], p.groups[0].words[1], p.groups[3].words[0], p.groups[3].words[1]]) {
        await tapWord(t, w);
      }
      final en = locale == 'en';
      final submit = find.text(en ? 'Submit' : 'Gönder');
      await t.ensureVisible(submit);
      await t.tap(submit);
      await t.pumpAndSettle();
      expect(find.text(en ? 'These four aren’t a group.' : 'Bu dördü aynı grupta değil.'), findsOneWidget);
      // Yan düğmeler büyük yazıda alt alta.
      final shuffle = find.text(en ? 'Shuffle' : 'Karıştır');
      final clear = find.text(en ? 'Deselect all' : 'Seçimi kaldır');
      expect(t.getTopLeft(clear).dy, greaterThan(t.getBottomLeft(shuffle).dy));
      expect(t.takeException(), isNull);

      await loseByVm(t);
      await t.pumpAndSettle();
      expect(find.byType(GameResultPanel), findsOneWidget);
      expect(find.byType(GroupBand), findsNWidgets(4));
      expect(t.takeException(), isNull);
    });
  }

  group('"doğru" şartı: oyun ekranındaki satır ve sonuç notu', () {
    /// Dörtlü Bul'un (ve Günün Kelimesi'nin) olduğu tur; puan kuralı var ki tur kartı "kaçtı"yı yazsın.
    Future<DailyTourController> registerTour() async {
      final tour = DailyTourController(store);
      await tour.load(const [Game(id: GameIds.groups, title: 'Dörtlü'), Game(id: GameIds.dailyWord, title: 'Kelime')]);
      tour.rules = const TourRewardRules(daily: TourRewardRule(amount: 15));
      sl.registerSingleton<DailyTourController>(tour);
      return tour;
    }

    void registerThreshold(int value) => sl.registerSingleton<GameSettingsController>(
      GameSettingsController()..settings = GameSettings.of([GameSetting(gameId: GameIds.groups, threshold: value)]),
    );

    // Bitmiş gün: 4 grup 2 hatayla bulundu, şart 1 hata.
    Future<void> seedWon({int mistakes = 2}) {
      final p = today();
      return store.writeJson('${GroupsViewModel.storagePrefixValue}${dayKeyOf(DateTime.now())}', {
        'v': 1,
        'puzzle': [for (final g in p.groups) g.words.join(',')].join('|'),
        'solved': [0, 1, 2, 3],
        'mistakes': mistakes,
        'threshold': 1,
        'guesses': <List<int>>[],
        'tried': <String>[],
        'result': const GameScoreResult().toJson(),
      });
    }

    testWidgets('varsayılan şart (3 hata) oyunun sınırı: turda da satır yok', (t) async {
      await registerTour();
      await pumpView(t);
      expect(find.byType(GameRuleHint), findsNothing);
    });

    testWidgets('turda, panel şartı 1 hata: satır görünür; ikinci hatada sınırın geçildiğini söyler', (t) async {
      registerThreshold(1);
      await registerTour();
      await pumpView(t);
      expect(find.text('Tur için en çok 1 hata'), findsOneWidget);
      final vm = viewModel(t);
      final a = today().groups[0].words, b = today().groups[1].words;
      for (var n = 0; n < 2; n++) {
        vm.clearSelection();
        for (final w in [a[n], a[(n + 1) % 4], b[n], b[(n + 1) % 4]]) {
          vm.toggle(w);
        }
        await vm.submitGuess();
        await t.pump();
      }
      expect(find.text('Tur için hata sınırını geçtin; bulmacayı yine bitirebilirsin.'), findsOneWidget);
      expect(t.widget<GameRuleHint>(find.byType(GameRuleHint)).exceeded, isTrue);
      expect(t.takeException(), isNull);
    });

    testWidgets('turda değilse panel şartı olsa da satır yok', (t) async {
      registerThreshold(0);
      await pumpView(t);
      expect(find.byType(GameRuleHint), findsNothing);
    });

    testWidgets('turda: şart tutmadan bulunan gruplar kutlanır, altında tur notu; tur kartı da "kaçtı" der', (t) async {
      final tour = await registerTour();
      await tour.markFinished(GameIds.groups, const GameFinish(sessionId: 'g', durationMs: 1, success: false));
      await seedWon();
      await pumpView(t);
      await t.pump(AppDurations.countUp);
      expect(find.text('Tebrikler!'), findsOneWidget);
      expect(find.text('Hepsini buldun! Günün Turu için en çok 1 hata yapabilirdin, 2 hata yaptın.'), findsOneWidget);
      expect(find.textContaining('kaçtı'), findsWidgets);
      expect(t.takeException(), isNull);
    });

    testWidgets('turda değil: not turdan söz etmez; şart tuttuysa not yok', (t) async {
      await seedWon();
      await pumpView(t);
      await t.pump(AppDurations.countUp);
      expect(find.text('Hepsini buldun! Doğru sayılması için en çok 1 hata yapabilirdin, 2 hata yaptın.'), findsOneWidget);

      await t.pumpWidget(const SizedBox());
      await seedWon(mistakes: 1);
      await pumpView(t);
      await t.pump(AppDurations.countUp);
      expect(find.text('Tebrikler!'), findsOneWidget);
      expect(find.byType(GameThresholdNote), findsNothing);
    });

    testWidgets('320×568, yazı 2.0: satır ve not taşmaz', (t) async {
      registerThreshold(0);
      await registerTour();
      await pumpView(t, scale: 2, size: const Size(320, 568));
      expect(find.text('Tur için hatasız bitir'), findsOneWidget);
      expect(t.takeException(), isNull);

      await t.pumpWidget(const SizedBox());
      await seedWon();
      await pumpView(t, scale: 2, size: const Size(320, 568), locale: 'en');
      await t.pump(AppDurations.countUp);
      expect(find.byType(GameThresholdNote), findsOneWidget);
      await t.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await t.pump();
      expect(t.takeException(), isNull);
    });
  });
}
