import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/features/games/data/game_records.dart';
import 'package:bbb_genclik_kulubu_app/features/games/speed_tap/view/speed_tap_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late CacheStore store;
  late GameRecords records;
  var now = Duration.zero;

  setUp(() async {
    // Tanıtım görülmüş sayılır (yoksa alt sayfa oyunu örter).
    SharedPreferences.setMockInitialValues({GameIntro.storeKey(GameIds.speedTap): true});
    store = await CacheStore.create();
    records = GameRecords(store);
    now = Duration.zero;
    await sl.reset();
    sl.registerSingleton<CacheStore>(store);
  });

  tearDown(() => sl.reset());

  Future<void> pumpView(
    WidgetTester t, {
    Size size = const Size(360, 640),
    double scale = 1,
    bool dark = false,
    bool reduceMotion = false,
  }) async {
    t.view
      ..physicalSize = size * 3
      ..devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        locale: const Locale('tr'),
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
        home: SpeedTapView(
          game: const Game(id: GameIds.speedTap, title: 'Hızlı Parmak', kind: GameKind.speedTap),
          records: records,
          clock: () => now,
          random: () => math.Random(7),
          store: store,
        ),
      ),
    );
    await t.pump();
  }

  /// "Başla" → 3-2-1 → oyun.
  Future<void> startAndCountDown(WidgetTester t) async {
    await t.ensureVisible(find.text('Başla'));
    await t.tap(find.text('Başla'));
    await t.pump();
    // Başlangıç kartı (örnek ızgarasında da "3" var) kaybolsun.
    // Geçişin saati ilk karede başlar: iki kez bekle.
    await t.pump(GameScaffold.switchDuration);
    await t.pump(GameScaffold.switchDuration);
    expect(find.text('Hazır ol'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await t.pump(const Duration(milliseconds: 800));
    }
    expect(find.text('Hazır ol'), findsNothing);
  }

  Finder tile(int n) => find.bySemanticsLabel('Sayı $n');

  testWidgets('başlangıç kartı → geri sayım → doğru ve yanlış dokunuşlar', (t) async {
    final sem = t.ensureSemantics();
    await pumpView(t);
    expect(find.text('Ne kadar hızlısın?'), findsOneWidget);
    expect(find.bySemanticsLabel('Henüz rekor yok'), findsOneWidget);
    expect(find.bySemanticsLabel('Henüz oynamadın'), findsOneWidget);

    await startAndCountDown(t);
    expect(find.bySemanticsLabel('Sıradaki: 1'), findsOneWidget);
    expect(find.text('0,00'), findsOneWidget);
    // 360 px genişlikte karo en az 56 px.
    expect(t.getSize(tile(1)).width, greaterThanOrEqualTo(56));

    now += const Duration(milliseconds: 1230);
    await t.tap(tile(1));
    await t.pump();
    expect(find.bySemanticsLabel('1, tamamlandı'), findsOneWidget);
    expect(find.bySemanticsLabel('Sıradaki: 2'), findsOneWidget);
    expect(find.text('1,23'), findsOneWidget);

    await t.tap(tile(2));
    await t.pump();
    await t.tap(tile(9)); // yanlış: +1 sn
    await t.pump();
    expect(find.text('+1 sn'), findsOneWidget);
    expect(find.text('2,23'), findsOneWidget);
    expect(find.bySemanticsLabel('Sıradaki: 3'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 800));
    sem.dispose();
  });

  testWidgets('25 bitince sonuç: süre, yeni rekor, Tekrar oyna yeni turu başlatır', (t) async {
    final sem = t.ensureSemantics();
    await pumpView(t);
    await startAndCountDown(t);
    for (var n = 1; n <= 25; n++) {
      if (n == 25) now += const Duration(milliseconds: 18420);
      await t.tap(tile(n));
      await t.pump();
    }
    await t.pump();
    await t.pump(GameScaffold.switchDuration);
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Yeni rekor!'), findsOneWidget);
    expect(find.text('İlk rekorun kaydedildi. Şimdi sıra onu kırmakta!'), findsOneWidget);
    expect(find.text('En iyi süren artık 18,42 sn'), findsOneWidget);
    expect(find.bySemanticsLabel('Süre: 18,42 sn'), findsOneWidget);
    expect(records.of(GameIds.speedTap)?.best, 18420);

    await t.ensureVisible(find.text('Tekrar oyna'));
    await t.tap(find.text('Tekrar oyna'));
    await t.pump();
    await t.pump(GameScaffold.switchDuration);
    await t.pump();
    expect(find.text('Hazır ol'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    sem.dispose();
  });

  testWidgets('uygulama arka plana geçince tur iptal, başlangıç kartı ve uyarı', (t) async {
    await pumpView(t);
    await startAndCountDown(t);
    await t.tap(tile(1));
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    addTearDown(() => t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    await t.pump();
    await t.pump(GameScaffold.switchDuration);
    expect(find.text('Ne kadar hızlısın?'), findsOneWidget);
    expect(find.text('Uygulamadan çıkınca tur iptal oldu. Hazır olunca yeniden başla.'), findsOneWidget);
    expect(records.of(GameIds.speedTap), isNull);
  });

  for (final (name, size) in const [('360×640', Size(360, 640)), ('yatay 640×360', Size(640, 360))]) {
    testWidgets('$name, yazı 2.0, koyu tema, hareketi azalt: taşma yok', (t) async {
      await records.submit(GameIds.speedTap, 21370, lowerIsBetter: true);
      final sem = t.ensureSemantics();
      await pumpView(t, size: size, scale: 2, dark: true, reduceMotion: true);
      expect(find.text('21,37 sn'), findsOneWidget);
      expect(find.bySemanticsLabel('En iyi: 21,37 sn'), findsOneWidget);
      await startAndCountDown(t);
      // Testin yazı tipi her harfi kare çizer (başlık iki satır olur): gerçek cihazdan küçük ölçer. Dikeyde dokunma
      // hedefi ≥ 44 px, yatayda en az WCAG 2.5.8'in 24 px'i.
      expect(t.getSize(tile(1)).width, greaterThanOrEqualTo(size.width < size.height ? 44 : 24));
      await t.tap(tile(1));
      await t.pump();
      expect(find.bySemanticsLabel('1, tamamlandı'), findsOneWidget);
      expect(t.takeException(), isNull);
      sem.dispose();
    });
  }
}
