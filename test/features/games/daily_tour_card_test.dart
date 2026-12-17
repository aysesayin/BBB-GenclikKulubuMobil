import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/tour_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/daily_tour_store.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/daily_tour_card.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/hub/tour_reward_line.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/hub/tour_step_row.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/hub/tour_week_strip.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Günün Turu kartının puan satırı ve hafta şeridi (karar 17 Ara): kural yok / sürüyor / kayıp / tekrar /
/// hatasız-işleniyor / kazanıldı / giriş / alındı; şerit durumları, bonus satırı, ekran okuyucu özeti; adımdaki "Tekrar"
/// etiketi; 320 px ve yazı 2.0'da taşma yok.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr');
    await initializeDateFormatting('en');
  });

  // 16 Aralık 2026 çarşamba; hafta 14 Aralık pazartesi başlar.
  final today = DateTime(2026, 12, 16);
  const ids = [GameIds.puzzle, GameIds.groups, GameIds.older];
  const rules = TourRewardRules(daily: TourRewardRule(amount: 15), weekly: TourRewardRule(amount: 95));

  /// Adımlar: null bitmedi, true kazanıldı, false kaybedildi.
  DailyTour tourOf(List<bool?> results) => DailyTour(
    date: today,
    steps: [
      for (var i = 0; i < ids.length; i++)
        TourStep(gameId: ids[i], finished: results[i] != null, success: results[i] ?? false, summary: results[i] == null ? null : 'x · 1:0$i'),
    ],
  );

  /// [tourOf] gibi; [repeatAt] sıradaki adım (doğru bittiyse) tekrar: içerik daha önceki bir günde çözülmüştü.
  DailyTour repeatTourOf(List<bool?> results, {int repeatAt = 0}) => DailyTour(
    date: today,
    steps: [
      for (final (i, s) in tourOf(results).steps.indexed)
        TourStep(gameId: s.gameId, finished: s.finished, success: s.success, summary: s.summary, repeat: i == repeatAt && s.success),
    ],
  );

  /// Pazartesiden itibaren verilen durumlar; [todayIndex]'teki gün bugün.
  TourWeek weekOf(List<TourDayState> states, {int todayIndex = 2}) => TourWeek(
    days: [for (var i = 0; i < 7; i++) TourWeekDay(date: DateTime(2026, 12, 14 + i), state: states[i], isToday: i == todayIndex)],
  );

  final midWeek = weekOf(const [
    TourDayState.perfect,
    TourDayState.perfect,
    TourDayState.open,
    TourDayState.future,
    TourDayState.future,
    TourDayState.future,
    TourDayState.future,
  ]);

  Future<void> pumpCard(
    WidgetTester t, {
    required DailyTour tour,
    TourWeek? week,
    TourRewardRules rules = TourRewardRules.none,
    TourClaim claim = TourClaim.empty,
    String locale = 'tr',
    double width = 400,
    double scale = 1,
    ThemeData? theme,
    UiPrefsController? prefs,
  }) async {
    t.view
      ..physicalSize = Size(width, 2400) * 3
      ..devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final app = MaterialApp(
      theme: theme ?? AppTheme.light,
      locale: Locale(locale),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: true),
        child: child!,
      ),
      home: Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [DailyTourCard(tour: tour, week: week ?? midWeek, rules: rules, claim: claim, onOpen: (_) {}, onLocked: (_) {}, onShare: () {})],
        ),
      ),
    );
    await t.pumpWidget(prefs == null ? app : ChangeNotifierProvider.value(value: prefs, child: app));
    await t.pumpAndSettle();
  }

  Finder inCard(Finder f) => find.descendant(of: find.byType(DailyTourCard), matching: f);

  group('durum kuralları', () {
    test('günlük satır: sonuç varsa o; yoksa kural → hak → kayıp → hatasız → sürüyor', () {
      TourRewardStatus of(DailyTour tour, {TourRewardRule? rule = const TourRewardRule(amount: 15), GameScoreResult? result}) =>
          TourRewardStatus.of(tour: tour, rule: rule, result: result);
      final open = tourOf([true, null, null]);
      expect(of(open, rule: null), TourRewardStatus.none, reason: 'kural yok: tur puansız');
      expect(of(open), TourRewardStatus.earn);
      expect(of(tourOf([true, false, null])), TourRewardStatus.lost);
      expect(of(tourOf([true, false, true])), TourRewardStatus.lost);
      expect(of(tourOf([true, true, true])), TourRewardStatus.processing);
      expect(of(open, rule: const TourRewardRule(amount: 15, available: false)), TourRewardStatus.claimed, reason: 'başka cihazda alındı');
      final perfect = tourOf([true, true, true]);
      expect(of(perfect, result: const GameScoreResult(awarded: 15)), TourRewardStatus.won);
      expect(of(perfect, rule: null, result: const GameScoreResult(awarded: 15)), TourRewardStatus.won, reason: 'kazanılan puan kural kapansa da görünür');
      expect(of(perfect, result: const GameScoreResult(signInRequired: true)), TourRewardStatus.signIn);
      expect(of(perfect, result: const GameScoreResult(pending: true)), TourRewardStatus.pending);
      expect(of(perfect, result: const GameScoreResult(alreadyClaimed: true)), TourRewardStatus.claimed);
      expect(of(perfect, result: const GameScoreResult()), TourRewardStatus.none, reason: 'puansız sonuç');
    });

    test('tekrar: tur sürerken de bitince de "tekrar"; kayıp önce gelir; kural yoksa yok', () {
      TourRewardStatus of(DailyTour tour, {TourRewardRule? rule = const TourRewardRule(amount: 15)}) => TourRewardStatus.of(tour: tour, rule: rule);
      expect(of(repeatTourOf([true, null, null])), TourRewardStatus.repeat);
      expect(of(repeatTourOf([true, true, true], repeatAt: 2)), TourRewardStatus.repeat, reason: 'hatasız ama tekrar: işleniyor değil');
      expect(of(repeatTourOf([true, false, null])), TourRewardStatus.lost);
      expect(of(repeatTourOf([true, null, null]), rule: null), TourRewardStatus.none);
      expect(of(repeatTourOf([true, null, null]), rule: const TourRewardRule(amount: 15, available: false)), TourRewardStatus.claimed);
      final t = repeatTourOf([true, true, true]);
      expect((t.perfect, t.hasRepeat, t.rewardable), (true, true, false));
      expect(repeatTourOf([false, null, null]).hasRepeat, isFalse, reason: 'kaybedilen adım tekrar sayılmaz');
    });

    test('hafta: tekrarlı gün hatasız sayılmaz, bonus kaçar', () {
      final week = weekOf(const [
        TourDayState.perfect,
        TourDayState.repeat,
        TourDayState.open,
        TourDayState.future,
        TourDayState.future,
        TourDayState.future,
        TourDayState.future,
      ]);
      expect((week.perfectCount, week.bonusReachable, week.bonusEarned), (1, false, false));
      expect(TourBonusStatus.of(week: week, rule: const TourRewardRule(amount: 95)), TourBonusStatus.missed);
    });

    test('hafta bonusu: ulaşılabilir, kaçtı, eşik tuttu (işleniyor), kazanıldı, alındı', () {
      const rule = TourRewardRule(amount: 95);
      expect(TourBonusStatus.of(week: midWeek, rule: null), TourBonusStatus.none);
      expect(TourBonusStatus.of(week: midWeek, rule: rule), TourBonusStatus.reachable);
      final missed = weekOf(const [
        TourDayState.perfect,
        TourDayState.empty,
        TourDayState.open,
        TourDayState.future,
        TourDayState.future,
        TourDayState.future,
        TourDayState.future,
      ]);
      expect(TourBonusStatus.of(week: missed, rule: rule), TourBonusStatus.missed);
      final full = weekOf(List.filled(7, TourDayState.perfect), todayIndex: 6);
      expect(TourBonusStatus.of(week: full, rule: rule), TourBonusStatus.processing);
      expect(TourBonusStatus.of(week: full, rule: rule, result: const GameScoreResult(awarded: 95)), TourBonusStatus.won);
      expect(TourBonusStatus.of(week: midWeek, rule: const TourRewardRule(amount: 95, available: false)), TourBonusStatus.claimed);
      expect(TourBonusStatus.of(week: full, rule: rule, result: const GameScoreResult(signInRequired: true)), TourBonusStatus.signIn);
    });
  });

  group('günlük puan satırı', () {
    testWidgets('kural yok: puan satırı ve tutar yok; şerit yine görünür, bonus satırı yok', (t) async {
      await pumpCard(t, tour: tourOf([null, null, null]));
      expect(find.byType(TourRewardLine), findsNothing);
      expect(find.textContaining('BUAN'), findsNothing);
      expect(find.byType(BuanCoin), findsNothing);
      expect(find.byType(TourWeekStrip), findsOneWidget);
      expect(find.text('Bu hafta 2/7 hatasız gün'), findsOneWidget);
      expect(find.text('Her gün 3 oyun, sırayla açılır. Hepsi doğru biterse gün hatasız sayılır.'), findsOneWidget);
    });

    testWidgets('tur sürüyor, kayıp yok: "Üçünü de doğru bitir" + mor tutar hapı; ekran okuyucu tek cümle', (t) async {
      final semantics = t.ensureSemantics();
      await pumpCard(t, tour: tourOf([true, null, null]), rules: rules);
      expect(find.text('Üçünü de doğru bitir'), findsOneWidget);
      expect(find.text('+15 BUAN'), findsOneWidget);
      expect(inCard(find.byType(BuanCoin)), findsWidgets);
      expect(find.bySemanticsLabel('Üçünü de doğru bitir: +15 BUAN'), findsOneWidget);
      // Satır ipucunun altında, adımların üstünde.
      expect(t.getRect(find.byType(TourRewardLine)).bottom, lessThan(t.getRect(find.text('Bursa Yapbozu')).top));
      semantics.dispose();
    });

    testWidgets('bir oyun kaybedildi: puan yok, cesaret veren alt cümle; tur bitince "yarın" der', (t) async {
      await pumpCard(t, tour: tourOf([true, false, null]), rules: rules);
      expect(find.text('Bir oyun kaçtı: bugün tur puanı yok'), findsOneWidget);
      expect(find.text('Turu yine bitirebilirsin, yarın yeni şans var.'), findsOneWidget);
      expect(find.textContaining('BUAN'), findsOneWidget, reason: 'yalnız şeridin bonus satırı');

      await pumpCard(t, tour: tourOf([true, false, true]), rules: rules);
      expect(find.text('Tur tamam!'), findsOneWidget);
      expect(find.text('Bir oyun kaçtı: bugün tur puanı yok'), findsOneWidget);
      expect(find.text('Yarın yeni tur, yeni şans!'), findsOneWidget);
    });

    testWidgets('üçü de doğru bitti, sonuç gelmedi: işleniyor', (t) async {
      await pumpCard(t, tour: tourOf([true, true, true]), rules: rules);
      expect(find.text('Tur puanın işleniyor…'), findsOneWidget);
      expect(find.text('Yarın yeni bir tur seni bekliyor. Her hatasız gün haftana işlenir.'), findsOneWidget);
    });

    testWidgets('kazanıldı: mor zeminde "+15 BUAN kazandın" (tutar sonuçtan)', (t) async {
      await pumpCard(
        t,
        tour: tourOf([true, true, true]),
        rules: rules,
        claim: const TourClaim(daily: GameScoreResult(awarded: 15)),
      );
      expect(find.text('+15 BUAN kazandın'), findsOneWidget);
      expect(find.text('Tur puanın işleniyor…'), findsNothing);
    });

    testWidgets('giriş gerekli / alındı / onay bekliyor / başka cihazda alındı', (t) async {
      final perfect = tourOf([true, true, true]);
      await pumpCard(
        t,
        tour: perfect,
        rules: rules,
        claim: const TourClaim(daily: GameScoreResult(signInRequired: true)),
      );
      expect(find.text('Tur puanı için giriş yap'), findsOneWidget);
      await pumpCard(
        t,
        tour: perfect,
        rules: rules,
        claim: const TourClaim(daily: GameScoreResult(alreadyClaimed: true)),
      );
      expect(find.text('Bugünün tur puanı alındı'), findsOneWidget);
      await pumpCard(
        t,
        tour: perfect,
        rules: rules,
        claim: const TourClaim(daily: GameScoreResult(pending: true)),
      );
      expect(find.text('Tur puanın onaydan sonra yüklenecek'), findsOneWidget);
      await pumpCard(
        t,
        tour: tourOf([null, null, null]),
        rules: const TourRewardRules(daily: TourRewardRule(amount: 15, available: false)),
      );
      expect(find.text('Bugünün tur puanı alındı'), findsOneWidget);
      expect(find.text('Üçünü de doğru bitir'), findsNothing);
    });
  });

  group('hafta şeridi', () {
    testWidgets('7 gün kısa adla (Pzt…Paz / Mon…Sun); sayaç ve bonus satırı', (t) async {
      await pumpCard(t, tour: tourOf([null, null, null]), rules: rules);
      for (final d in ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz']) {
        expect(inCard(find.text(d)), findsOneWidget, reason: d);
      }
      expect(find.text('Bu hafta 2/7 hatasız gün'), findsOneWidget);
      expect(find.text('7/7 olursa +95 BUAN bonus'), findsOneWidget);

      await pumpCard(t, tour: tourOf([null, null, null]), rules: rules, locale: 'en');
      for (final d in ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']) {
        expect(inCard(find.text(d)), findsOneWidget, reason: d);
      }
      expect(find.text('2/7 perfect days this week'), findsOneWidget);
      expect(find.text('Make it 7/7 for a +95 BUAN bonus'), findsOneWidget);
    });

    testWidgets('bir gün kaçtı: bonus kaçtı, pazartesi yeniden', (t) async {
      final week = weekOf(const [
        TourDayState.perfect,
        TourDayState.missed,
        TourDayState.open,
        TourDayState.future,
        TourDayState.future,
        TourDayState.future,
        TourDayState.future,
      ]);
      await pumpCard(t, tour: tourOf([null, null, null]), week: week, rules: rules);
      expect(find.text('Bu hafta 1/7 hatasız gün'), findsOneWidget);
      expect(find.text('Bu haftanın bonusu kaçtı, pazartesi yeniden'), findsOneWidget);
      expect(find.textContaining('+95'), findsNothing);
    });

    testWidgets('pazar 7/7: önce işleniyor, sonuç gelince "+95 BUAN hafta bonusu kazandın"', (t) async {
      final full = weekOf(List.filled(7, TourDayState.perfect), todayIndex: 6);
      final perfect = tourOf([true, true, true]);
      await pumpCard(
        t,
        tour: perfect,
        week: full,
        rules: rules,
        claim: const TourClaim(daily: GameScoreResult(awarded: 15)),
      );
      expect(find.text('Bu hafta 7/7 hatasız gün'), findsOneWidget);
      expect(find.text('Hafta bonusun işleniyor…'), findsOneWidget);

      await pumpCard(
        t,
        tour: perfect,
        week: full,
        rules: rules,
        claim: const TourClaim(daily: GameScoreResult(awarded: 15), weekly: GameScoreResult(awarded: 95)),
      );
      expect(find.text('+15 BUAN kazandın'), findsOneWidget);
      expect(find.text('+95 BUAN hafta bonusu kazandın'), findsOneWidget);
    });

    testWidgets('ekran okuyucu: şerit tek özet (sayı, oynanan günler ve durumları, bonus); gelmeyen günler söylenmez', (t) async {
      final semantics = t.ensureSemantics();
      final week = weekOf(const [
        TourDayState.perfect,
        TourDayState.missed,
        TourDayState.empty,
        TourDayState.open,
        TourDayState.future,
        TourDayState.future,
        TourDayState.future,
      ], todayIndex: 3);
      await pumpCard(t, tour: tourOf([null, null, null]), week: week, rules: rules);
      expect(
        find.bySemanticsLabel(
          'Bu hafta 1/7 hatasız gün. Pazartesi: hatasız, Salı: kaçtı, Çarşamba: oynanmadı, Perşembe, bugün: sürüyor. '
          'Bu haftanın bonusu kaçtı, pazartesi yeniden',
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Pzt'), findsNothing, reason: 'günler tek tek okunmaz');
      semantics.dispose();
    });
  });

  group('tekrar', () {
    testWidgets('tur sürüyor: puan satırı açıklar, adımda "Tekrar" etiketi; ekran okuyucu adımla okur', (t) async {
      final semantics = t.ensureSemantics();
      await pumpCard(t, tour: repeatTourOf([true, null, null]), rules: rules);
      expect(find.text('Bir bulmacayı daha önce çözmüştün: bugün tur puanı yok'), findsOneWidget);
      expect(find.text('Tekrar gelen bulmaca puan saymaz. Turu yine bitirebilirsin.'), findsOneWidget);
      expect(find.text('Üçünü de doğru bitir'), findsNothing);
      expect(inCard(find.byType(TourRepeatTag)), findsOneWidget);
      expect(find.text('Tekrar'), findsOneWidget);
      expect(find.bySemanticsLabel('1. adım: Bursa Yapbozu, Kazandın, Tekrar: daha önce çözmüştün, puan saymaz, 1:00'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Tekrar:')), findsOneWidget, reason: 'yalnız tekrarlı adımda');
      semantics.dispose();
    });

    testWidgets('tur bitti: "yarın yeni tur", işleniyor yok; kural yokken satır yok ama etiket durur', (t) async {
      await pumpCard(t, tour: repeatTourOf([true, true, true], repeatAt: 1), rules: rules);
      expect(find.text('Tur tamam!'), findsOneWidget);
      expect(find.text('Bir bulmacayı daha önce çözmüştün: bugün tur puanı yok'), findsOneWidget);
      expect(find.text('Tekrar gelen bulmaca puan saymaz. Yarın yeni tur!'), findsOneWidget);
      expect(find.text('Tur puanın işleniyor…'), findsNothing);
      expect(find.byType(TourRepeatTag), findsOneWidget);

      await pumpCard(t, tour: repeatTourOf([true, true, true], repeatAt: 1));
      expect(find.byType(TourRewardLine), findsNothing);
      expect(find.byType(TourRepeatTag), findsOneWidget);

      await pumpCard(t, tour: repeatTourOf([true, false, null]), rules: rules);
      expect(find.text('Bir oyun kaçtı: bugün tur puanı yok'), findsOneWidget, reason: 'kayıp önce gelir');
      expect(find.byType(TourRepeatTag), findsOneWidget);

      await pumpCard(t, tour: repeatTourOf([false, null, null]), rules: rules);
      expect(find.byType(TourRepeatTag), findsNothing, reason: 'kaybedilen adımda etiket yok');
    });

    testWidgets('şerit: tekrarlı gün ayrı işaret ve ekran okuyucu metni; bonus kaçtı', (t) async {
      final semantics = t.ensureSemantics();
      final week = weekOf(const [
        TourDayState.perfect,
        TourDayState.repeat,
        TourDayState.repeat,
        TourDayState.future,
        TourDayState.future,
        TourDayState.future,
        TourDayState.future,
      ]);
      await pumpCard(t, tour: repeatTourOf([true, null, null]), week: week, rules: rules);
      expect(find.text('Bu hafta 1/7 hatasız gün'), findsOneWidget);
      expect(find.text('Bu haftanın bonusu kaçtı, pazartesi yeniden'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          'Bu hafta 1/7 hatasız gün. Pazartesi: hatasız, Salı: tekrar bulmaca, hatasız sayılmaz, '
          'Çarşamba, bugün: tekrar bulmaca, hatasız sayılmaz. Bu haftanın bonusu kaçtı, pazartesi yeniden',
        ),
        findsOneWidget,
      );
      // Şeritte iki tekrarlı gün: döngü ikonu iki kez, kaçan günün ✗'i yok.
      final strip = find.byType(TourWeekStrip);
      expect(find.descendant(of: strip, matching: find.byWidgetPredicate((w) => w is AppIcon && w.path == TourRepeatTag.icon)), findsNWidgets(2));
      expect(find.descendant(of: strip, matching: find.byWidgetPredicate((w) => w is AppIcon && w.path == AppIcons.close)), findsNothing);

      await pumpCard(t, tour: repeatTourOf([true, null, null]), week: week, rules: rules, locale: 'en');
      expect(find.text('Repeat'), findsOneWidget);
      expect(find.text('You solved one of these puzzles before: no tour points today'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Tuesday: repeat puzzle, not a perfect day')), findsOneWidget);
      semantics.dispose();
    });
  });

  testWidgets('Kolay Mod: coin ve hap yok, düz cümle; şerit durur', (t) async {
    SharedPreferences.setMockInitialValues({'pref.easyMode': true});
    final prefs = UiPrefsController(await t.runAsync(CacheStore.create) as CacheStore);
    expect(prefs.easyMode, isTrue);
    await pumpCard(t, tour: tourOf([true, null, null]), rules: rules, prefs: prefs);
    expect(find.byType(BuanCoin), findsNothing);
    expect(find.text('Üçünü de doğru bitir: +15 BUAN'), findsOneWidget);
    expect(find.byType(TourWeekStrip), findsOneWidget);
    expect(find.text('7/7 olursa +95 BUAN bonus'), findsOneWidget);

    // Tekrar etiketi Kolay Modda ikonsuz, yalnız yazı.
    await pumpCard(t, tour: repeatTourOf([true, null, null]), rules: rules, prefs: prefs);
    expect(find.text('Tekrar'), findsOneWidget);
    expect(find.descendant(of: find.byType(TourRepeatTag), matching: find.byType(AppIcon)), findsNothing);
    expect(find.text('Bir bulmacayı daha önce çözmüştün: bugün tur puanı yok'), findsOneWidget);
  });

  // Sayfa kenar boşluğu 20: kart 280 px. En uzun durumlar en büyük yazıda iki dilde, açık/koyu temada sığar.
  for (final locale in ['tr', 'en']) {
    for (final dark in [false, true]) {
      testWidgets('320 px, $locale, yazı 2.0, ${dark ? 'koyu' : 'açık'}: taşma yok', (t) async {
        final theme = dark ? AppTheme.dark : AppTheme.light;
        Future<void> pump(DailyTour tour, {TourWeek? week, TourClaim claim = TourClaim.empty}) async {
          await pumpCard(t, tour: tour, week: week, rules: rules, claim: claim, locale: locale, width: 320, scale: 2, theme: theme);
          expect(t.takeException(), isNull);
          expect(t.getRect(find.byType(DailyTourCard)).width, 280);
          expect(t.getRect(find.byType(TourWeekStrip)).right, lessThanOrEqualTo(300));
        }

        await pump(tourOf([true, null, null]));
        await pump(tourOf([true, false, null]));
        await pump(
          tourOf([true, true, true]),
          week: weekOf(List.filled(7, TourDayState.perfect), todayIndex: 6),
          claim: const TourClaim(daily: GameScoreResult(awarded: 1500), weekly: GameScoreResult(awarded: 9500)),
        );
        await pump(tourOf([true, true, true]), claim: const TourClaim(daily: GameScoreResult(pending: true)));
        // Tekrar: satır, alt cümle, etiket ve şeritte tekrarlı günler.
        await pump(
          repeatTourOf([true, true, true], repeatAt: 2),
          week: weekOf(const [
            TourDayState.repeat,
            TourDayState.repeat,
            TourDayState.repeat,
            TourDayState.future,
            TourDayState.future,
            TourDayState.future,
            TourDayState.future,
          ]),
        );
        expect(find.byType(TourRepeatTag), findsOneWidget);
        await pump(repeatTourOf([true, null, null]));
      });
    }
  }
}
