import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/tour_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/daily_tour_store.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/game_seen_store.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/game_reward_note.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/tour_result_note.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Oyun sonu ekranındaki tur notu: turda olmayan / bitmemiş oyunda boş; sürüyor, kaçtı, bitti ama hatasız değil,
/// hatasız (puan işleniyor → puan), hafta bonusu, kural yok, tekrar (daha önce çözülen içerik); büyük yazıda ve Kolay
/// Modda sığar.
///
/// Turun oyunları güne göre seçilir: adımlar sabit yazılmaz, `tour.today` ile okunur.
void main() {
  late DailyTourController tour;
  late CacheStore store;
  late AppLocalizations l;
  late DateTime now;

  // Çarşamba: haftanın pazartesi ve salısı oynanmadı (bonus yetişmez).
  final wednesday = DateTime(2026, 12, 16, 10);
  final monday = DateTime(2026, 12, 14, 10);
  final sunday = DateTime(2026, 12, 20, 10);
  const rules = TourRewardRules(daily: TourRewardRule(amount: 15), weekly: TourRewardRule(amount: 95));

  setUpAll(() async => l = await AppLocalizations.delegate.load(const Locale('tr')));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await sl.reset();
    now = wednesday;
    store = await CacheStore.create();
    tour = DailyTourController(store, clock: () => now);
    sl.registerSingleton<DailyTourController>(tour);
  });

  tearDown(() => sl.reset());

  List<String> ids() => [for (final s in tour.today!.steps) s.gameId];

  Future<void> finish(WidgetTester t, String id, {bool success = true, String? contentKey}) =>
      t.runAsync(() => tour.markFinished(id, GameFinish(sessionId: id, durationMs: 1, success: success, contentKey: contentKey)));

  /// [id]'nin [key] içeriği daha önceki bir günde doğru çözülmüştü: bugün yeniden gelirse adım tekrar.
  Future<void> solvedBefore(WidgetTester t, String id, String key) =>
      t.runAsync(() => GameSeenStore(store).add(id, key, DateTime(2026, 12, 1)));

  Future<void> finishAll(WidgetTester t, {List<bool> results = const [true, true, true]}) async {
    for (final (i, id) in ids().indexed) {
      await finish(t, id, success: results[i]);
    }
  }

  Future<void> save(WidgetTester t, TourRewardKind kind, GameScoreResult r) => t.runAsync(() => tour.saveClaim(kind, r));

  Future<void> pumpNote(
    WidgetTester t,
    String gameId, {
    String locale = 'tr',
    double scale = 1,
    bool easy = false,
    bool dark = false,
    Size size = const Size(360, 640),
  }) async {
    final prefs = UiPrefsController(store);
    await t.runAsync(() => prefs.setEasyMode(easy));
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
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: easy),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: TourResultNote(gameId: gameId),
            ),
          ),
        ),
      ),
    );
  }

  Finder text(String s) => find.text(s);
  final pending = find.text('Tur puanın işleniyor…');

  testWidgets('tur kayıtlı değilse (DI yok) hiçbir şey çizmez', (t) async {
    await sl.reset();
    await pumpNote(t, GameIds.puzzle);
    expect(t.getSize(find.byType(TourResultNote)).height, 0);
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('turda olmayan oyun bitse de, turdaki oyun bitmeden boş', (t) async {
    tour.rules = rules;
    final outside = DailyTourController.pool.firstWhere((id) => !ids().contains(id));
    await finish(t, outside);
    await pumpNote(t, outside);
    expect(t.getSize(find.byType(TourResultNote)).height, 0);
    expect(find.byType(Text), findsNothing);

    await pumpNote(t, ids().first);
    expect(t.getSize(find.byType(TourResultNote)).height, 0, reason: 'turdaki oyun henüz bitmedi');
    await finish(t, ids().first);
    await t.pump();
    expect(text('Günün Turu: 1/3 doğru'), findsOneWidget, reason: 'bitiş yazılınca kendiliğinden görünür');
  });

  testWidgets('sürüyor 1/3: başlık, işaretler ve hedef; ekran okuyucuya tek özet', (t) async {
    tour.rules = rules;
    await finish(t, ids().first);
    await pumpNote(t, ids().first);
    expect(text('Günün Turu: 1/3 doğru'), findsOneWidget);
    expect(text('3 oyunun hepsi doğru biterse +15 BUAN.'), findsOneWidget);
    expect(find.bySemanticsLabel('Günün Turu: 3 oyundan 1 tanesi doğru, 2 tanesi sırada'), findsOneWidget);
    expect(pending, findsNothing);
    expect(find.byType(GameRewardNote), findsNothing);
    expect(find.textContaining('Bu hafta'), findsNothing, reason: 'hafta satırı yalnız hatasız turda');
  });

  testWidgets('bugünün hakkı yoksa (başka cihazda alındı) hedef yazılmaz', (t) async {
    tour.rules = const TourRewardRules(daily: TourRewardRule(amount: 15, available: false));
    await finish(t, ids().first);
    await pumpNote(t, ids().first);
    expect(text('Günün Turu: 1/3 doğru'), findsOneWidget);
    expect(find.textContaining('BUAN'), findsNothing);
  });

  testWidgets('bu oyun kaçtı: bugün tur puanı yok, cesaret veren metin', (t) async {
    tour.rules = rules;
    await finish(t, ids().first, success: false);
    await pumpNote(t, ids().first);
    expect(text('Günün Turu: 0/3 doğru'), findsOneWidget);
    expect(text('Bu oyun kaçtı: bugün tur puanı yok. Turu yine bitirebilirsin.'), findsOneWidget);
    expect(find.bySemanticsLabel('Günün Turu: 3 oyundan 0 tanesi doğru, 1 tanesi kaçtı, 2 tanesi sırada'), findsOneWidget);
    expect(find.textContaining('+15'), findsNothing);
  });

  testWidgets('önceki oyun kaçtı, bu oyun doğru: "Bir oyun kaçtı"', (t) async {
    tour.rules = rules;
    final [first, second, _] = ids();
    await finish(t, first, success: false);
    await finish(t, second);
    await pumpNote(t, second);
    expect(text('Günün Turu: 1/3 doğru'), findsOneWidget);
    expect(text('Bir oyun kaçtı: bugün tur puanı yok. Turu yine bitirebilirsin.'), findsOneWidget);
  });

  testWidgets('tur bitti ama hatasız değil: puan yok, yarın yeni tur', (t) async {
    tour.rules = rules;
    await finishAll(t, results: [true, false, true]);
    await pumpNote(t, ids().last);
    expect(text('Günün Turu: 2/3 doğru'), findsOneWidget);
    expect(text('Tur bitti. Bugün puan yok, yarın yeni tur.'), findsOneWidget);
    expect(find.bySemanticsLabel('Günün Turu: 3 oyundan 2 tanesi doğru, 1 tanesi kaçtı'), findsOneWidget);
    expect(pending, findsNothing);
    expect(find.textContaining('Bu hafta'), findsNothing);
  });

  testWidgets('hatasız: önce "işleniyor", puan gelince +15 BUAN (canlı bölge); hafta satırında bonus hedefi', (t) async {
    now = monday;
    tour.rules = rules;
    await finishAll(t);
    await pumpNote(t, ids().last);
    expect(text('Günün Turu: 3/3 doğru'), findsOneWidget);
    expect(pending, findsOneWidget);
    expect(t.getSemantics(pending), containsSemantics(isLiveRegion: true));
    expect(text('Bu hafta 1/7 hatasız gün · 7/7 olursa +95 bonus'), findsOneWidget);
    expect(find.bySemanticsLabel('Bu hafta 7 günden 1 günü hatasız. 7 günün hepsi hatasız olursa +95 BUAN bonus'), findsOneWidget);

    await save(t, TourRewardKind.daily, const GameScoreResult(awarded: 15));
    await t.pump();
    expect(pending, findsNothing);
    expect(find.byType(GameRewardNote), findsOneWidget);
    expect(text('+15 BUAN'), findsOneWidget);
    expect(t.getSemantics(text('+15 BUAN')), containsSemantics(isLiveRegion: true));
    expect(find.textContaining('hafta bonusu'), findsNothing, reason: 'bonus henüz yok');
  });

  testWidgets('hatasız ama haftada kaçan gün var: hafta satırında bonus hedefi yok', (t) async {
    tour.rules = rules;
    await finishAll(t);
    await save(t, TourRewardKind.daily, const GameScoreResult(awarded: 15));
    await pumpNote(t, ids().first);
    expect(text('+15 BUAN'), findsOneWidget);
    expect(text('Bu hafta 1/7 hatasız gün'), findsOneWidget, reason: 'pazartesi ve salı oynanmadı');
  });

  testWidgets('günlük puanın diğer yanıtları: giriş yap, onay bekliyor, zaten alındı (turun metniyle)', (t) async {
    tour.rules = rules;
    await finishAll(t);
    await save(t, TourRewardKind.daily, const GameScoreResult(signInRequired: true));
    await pumpNote(t, ids().first);
    expect(text(l.gameRewardSignIn), findsOneWidget);

    // Kaydedilen yanıt bellekteki "giriş yap"ın önüne geçer.
    await save(t, TourRewardKind.daily, const GameScoreResult(pending: true));
    await t.pump();
    expect(text(l.gameRewardPending), findsOneWidget);

    await save(t, TourRewardKind.daily, const GameScoreResult(alreadyClaimed: true));
    await t.pump();
    expect(text('Bugünün tur puanını zaten almıştın.'), findsOneWidget);
    expect(text(l.gameRewardAlreadyClaimed), findsNothing, reason: 'oyunun "Bu oyunun puanını…" metni tura uymaz');
  });

  testWidgets('7/7 hatasız pazar: hafta bonusu işleniyor, sonra "+95 BUAN hafta bonusu"', (t) async {
    tour.rules = rules;
    for (var i = 0; i < 6; i++) {
      now = DateTime(monday.year, monday.month, monday.day + i, 10);
      await finishAll(t);
    }
    now = sunday;
    await finishAll(t);
    expect(tour.week.perfectCount, 7);
    await pumpNote(t, ids().last);
    expect(pending, findsOneWidget);
    expect(text('Hafta bonusun işleniyor…'), findsOneWidget);

    await save(t, TourRewardKind.daily, const GameScoreResult(awarded: 15));
    await t.pump();
    expect(text('+15 BUAN'), findsOneWidget);
    expect(text('Hafta bonusun işleniyor…'), findsOneWidget);

    await save(t, TourRewardKind.weekly, const GameScoreResult(awarded: 95));
    await t.pump();
    expect(text('+95 BUAN hafta bonusu'), findsOneWidget);
    expect(t.getSemantics(text('+95 BUAN hafta bonusu')), containsSemantics(isLiveRegion: true));
    expect(text('Hafta bonusun işleniyor…'), findsNothing);
    expect(text('Bu hafta 7/7 hatasız gün'), findsOneWidget, reason: 'bonus kazanıldı: "olursa" parçası yok');
  });

  testWidgets('kural yok: yalnız başlık satırı, puan sözü yok', (t) async {
    await finishAll(t);
    await pumpNote(t, ids().last);
    expect(text('Günün Turu: 3/3 doğru'), findsOneWidget);
    expect(find.byType(Text), findsOneWidget);

    await t.runAsync(() => store.remove(DailyTourController.keyOf(now)));
    await finish(t, ids().first, success: false);
    await pumpNote(t, ids().first);
    expect(text('Günün Turu: 0/3 doğru'), findsOneWidget);
    expect(find.byType(Text), findsOneWidget, reason: 'kaçtı metni puandan söz eder: kural yokken yazılmaz');
  });

  group('tekrar', () {
    testWidgets('bu oyun tekrar (tur sürüyor): puan yok açıklaması, hedef yok; yine bitirilebilir', (t) async {
      tour.rules = rules;
      await solvedBefore(t, ids().first, 'ESKI');
      await finish(t, ids().first, contentKey: 'ESKI');
      await pumpNote(t, ids().first);
      expect(text('Günün Turu: 1/3 doğru'), findsOneWidget, reason: 'tekrar da doğru sayılır');
      expect(text('Bu bulmacayı daha önce çözmüştün: bugün tur puanı yok. Turu yine bitirebilirsin.'), findsOneWidget);
      expect(find.textContaining('+15'), findsNothing);
    });

    testWidgets('önceki adım tekrardı, bu oyun yeni: "Turdaki bir bulmacayı…"', (t) async {
      tour.rules = rules;
      final [first, second, _] = ids();
      await solvedBefore(t, first, 'ESKI');
      await finish(t, first, contentKey: 'ESKI');
      await finish(t, second, contentKey: 'YENI');
      await pumpNote(t, second);
      expect(text('Turdaki bir bulmacayı daha önce çözmüştün: bugün tur puanı yok. Turu yine bitirebilirsin.'), findsOneWidget);
    });

    testWidgets('3/3 doğru ama biri tekrar: puan istenmez, işleniyor / hafta satırı yok; "yarın yeni tur"', (t) async {
      now = monday;
      tour.rules = rules;
      await solvedBefore(t, ids().last, 'ESKI');
      await finish(t, ids()[0], contentKey: 'A');
      await finish(t, ids()[1]);
      await finish(t, ids()[2], contentKey: 'ESKI');
      expect((tour.today!.perfect, tour.dailyClaimDue), (true, false));
      await pumpNote(t, ids().last);
      expect(text('Günün Turu: 3/3 doğru'), findsOneWidget);
      expect(text('Bu bulmacayı daha önce çözmüştün: bugün tur puanı yok. Yarın yeni tur seni bekliyor.'), findsOneWidget);
      expect(pending, findsNothing);
      expect(find.byType(GameRewardNote), findsNothing);
      expect(find.textContaining('Bu hafta'), findsNothing);
      await pumpNote(t, ids().first);
      expect(text('Turdaki bir bulmacayı daha önce çözmüştün: bugün tur puanı yok. Yarın yeni tur seni bekliyor.'), findsOneWidget);
    });

    testWidgets('kayıp da varsa kayıp metni; kural yokken puan sözü olmadan tekrar açıklaması', (t) async {
      tour.rules = rules;
      final [first, second, _] = ids();
      await solvedBefore(t, first, 'ESKI');
      await finish(t, first, contentKey: 'ESKI');
      await finish(t, second, success: false);
      await pumpNote(t, second);
      expect(text('Bu oyun kaçtı: bugün tur puanı yok. Turu yine bitirebilirsin.'), findsOneWidget);
      expect(find.textContaining('daha önce çözmüştün'), findsNothing);

      tour.rules = TourRewardRules.none;
      await t.runAsync(() => store.remove(DailyTourController.keyOf(now)));
      await finish(t, first, contentKey: 'ESKI');
      await pumpNote(t, first);
      expect(text('Bu bulmacayı daha önce çözmüştün: bugün hatasız gün sayılmaz.'), findsOneWidget);
      expect(find.textContaining('puan'), findsNothing);
      await finish(t, second);
      await pumpNote(t, second);
      expect(text('Turdaki bir bulmacayı daha önce çözmüştün: bugün hatasız gün sayılmaz.'), findsOneWidget);
    });

    for (final (locale, easy) in [('tr', true), ('en', false)]) {
      testWidgets('320×568, yazı 2.0, $locale${easy ? ', Kolay Mod' : ''}: tekrar açıklaması sığar', (t) async {
        tour.rules = rules;
        await solvedBefore(t, ids().first, 'ESKI');
        await finish(t, ids().first, contentKey: 'ESKI');
        await pumpNote(t, ids().first, locale: locale, easy: easy, scale: 2, size: const Size(320, 568));
        expect(t.takeException(), isNull);
        expect(
          text(
            locale == 'en'
                ? 'You solved this puzzle before: no tour points today. You can still finish the tour.'
                : 'Bu bulmacayı daha önce çözmüştün: bugün tur puanı yok. Turu yine bitirebilirsin.',
          ),
          findsOneWidget,
        );
      });
    }
  });

  testWidgets('Kolay Mod: hafta satırı yok, puan ve başlık var', (t) async {
    now = monday;
    tour.rules = rules;
    await finishAll(t);
    await save(t, TourRewardKind.daily, const GameScoreResult(awarded: 15));
    await pumpNote(t, ids().last, easy: true, scale: 1.5, size: const Size(320, 568));
    expect(text('Günün Turu: 3/3 doğru'), findsOneWidget);
    expect(text('+15 BUAN'), findsOneWidget);
    expect(find.textContaining('Bu hafta'), findsNothing);
    expect(t.takeException(), isNull);
  });

  for (final (locale, dark) in [('tr', false), ('en', true)]) {
    testWidgets('320×568, yazı 2.0, $locale${dark ? ', koyu' : ''}: tüm parçalarla taşma yok', (t) async {
      tour.rules = rules;
      for (var i = 0; i < 6; i++) {
        now = DateTime(monday.year, monday.month, monday.day + i, 10);
        await finishAll(t);
      }
      now = sunday;
      await finishAll(t);
      await save(t, TourRewardKind.daily, const GameScoreResult(awarded: 15));
      await save(t, TourRewardKind.weekly, const GameScoreResult(awarded: 95));
      await pumpNote(t, ids().last, locale: locale, dark: dark, scale: 2, size: const Size(320, 568));
      expect(t.takeException(), isNull);
      final en = locale == 'en';
      expect(text(en ? 'Daily Tour: 3/3 right' : 'Günün Turu: 3/3 doğru'), findsOneWidget);
      expect(text(en ? '+95 BUAN weekly bonus' : '+95 BUAN hafta bonusu'), findsOneWidget);
      expect(text(en ? 'This week: 7/7 perfect days' : 'Bu hafta 7/7 hatasız gün'), findsOneWidget);

      // Kaçan oyun metni de dar ekranda sığar.
      now = wednesday;
      await finish(t, ids().first, success: false);
      await pumpNote(t, ids().first, locale: locale, dark: dark, scale: 2, size: const Size(320, 568));
      expect(t.takeException(), isNull);
    });
  }
}
