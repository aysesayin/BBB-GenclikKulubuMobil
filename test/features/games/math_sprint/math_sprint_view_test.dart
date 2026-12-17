import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/features/games/data/game_records.dart';
import 'package:bbb_genclik_kulubu_app/features/games/math_sprint/view/math_sprint_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/math_sprint/view_model/math_sprint_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/math_sprint/widgets/sprint_result.dart';
import 'package:bbb_genclik_kulubu_app/features/games/math_sprint/widgets/sprint_run_body.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../frame/frame_test_app.dart';

const _sec = Duration(seconds: 1);

/// Gövde değişimi (başlangıç → oyun → sonuç) biter, eski gövde ağaçtan çıkar. Değişim karesi + geçiş süresinden biraz
/// fazlası: süre tam dolduğu karede animasyon henüz bitmiş sayılmaz.
Future<void> _switched(WidgetTester t) async {
  await t.pump();
  await t.pump(GameScaffold.switchDuration + const Duration(milliseconds: 20));
  await t.pump();
}

/// Hata yok; varsa (ör. taşma) hangi widget'ta olduğu raporda görünsün.
void _noError(WidgetTester t) {
  final e = t.takeException();
  if (e == null) return;
  fail(e is FlutterError ? e.diagnostics.map((d) => d.toString()).join('\n') : '$e');
}

void main() {
  late CacheStore store;
  late GameRecords records;

  setUp(() async {
    // Tanıtım görülmüş sayılır (yoksa alt sayfa oyunu örter).
    SharedPreferences.setMockInitialValues({GameIntro.storeKey(GameIds.mathSprint): true});
    store = await CacheStore.create();
    records = GameRecords(store);
  });

  Future<void> pumpView(
    WidgetTester t, {
    Size size = const Size(360, 740),
    double scale = 1,
    bool dark = false,
    bool reduceMotion = false,
    Locale locale = const Locale('tr'),
  }) async {
    setScreen(t, size);
    await t.pumpWidget(
      frameTestApp(
        MathSprintView(
          game: const Game(id: GameIds.mathSprint, title: 'Hızlı Hesap', kind: GameKind.mathSprint),
          records: records,
          random: math.Random(5),
          store: store,
        ),
        locale: locale,
        dark: dark,
        scale: scale,
        reduceMotion: reduceMotion,
      ),
    );
    await t.pump();
  }

  MathSprintViewModel vmOf(WidgetTester t) =>
      Provider.of<MathSprintViewModel>(t.element(find.byType(SprintRunBody)), listen: false);

  /// Başla'ya dokunur, gövde geçişini ve 3-2-1'i geçer.
  Future<MathSprintViewModel> startRun(WidgetTester t, {String start = 'Başla'}) async {
    await t.tap(find.text(start));
    await _switched(t);
    for (var i = 0; i < 3; i++) {
      await t.pump(_sec);
    }
    final vm = vmOf(t);
    expect(vm.phase, SprintPhase.running);
    return vm;
  }

  /// Süreyi bitirir ve sonuç ekranına geçer.
  Future<void> runOut(WidgetTester t) async {
    for (var i = 0; i < 61; i++) {
      await t.pump(_sec);
    }
    await _switched(t);
  }

  int wrongOf(MathSprintViewModel vm) => vm.question!.options.firstWhere((o) => o != vm.question!.answer);

  testWidgets('başlangıç → 3-2-1 → doğru +1, yanlış −3 sn ve doğru cevap ✓ → süre dolunca sonuç, yeni rekor', (
    t,
  ) async {
    await pumpView(t);
    expect(find.text('Hazır mısın?'), findsOneWidget);
    expect(find.text('Henüz rekor yok'), findsOneWidget);
    expect(find.text('60 sn'), findsOneWidget);
    expect(find.text('Yanlış −3 sn'), findsOneWidget);
    expect(find.text('SEVİYELER'), findsOneWidget);

    await t.tap(find.text('Başla'));
    await _switched(t);
    expect(find.text('Hazır ol'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.bySemanticsLabel('Duraklat'), findsOneWidget);
    await t.pump(_sec);
    expect(find.text('2'), findsOneWidget);
    await t.pump(_sec);
    await t.pump(_sec);
    final vm = vmOf(t);
    expect(vm.phase, SprintPhase.running);
    expect(find.bySemanticsLabel(RegExp(r'^\d+ (artı|eksi) \d+ kaç\?$')), findsOneWidget);
    expect(find.bySemanticsLabel('Kalan süre: 60 saniye'), findsOneWidget);
    expect(find.bySemanticsLabel('0 doğru'), findsOneWidget);
    expect(find.text('SEVİYE 1 · TOPLAMA, ÇIKARMA'), findsOneWidget);

    await t.tap(find.text('${vm.question!.answer}'));
    await t.pump();
    expect(find.bySemanticsLabel('1 doğru'), findsOneWidget);
    expect(find.bySemanticsLabel('1 seri'), findsOneWidget);
    expect(vm.correct, 1);

    final q = vm.question!;
    final bad = wrongOf(vm);
    await t.tap(find.text('$bad'));
    await t.pump();
    expect(vm.wrong, 1);
    expect(find.text('−3 sn'), findsOneWidget);
    expect(find.bySemanticsLabel('${q.answer}, doğru cevap'), findsOneWidget);
    expect(find.bySemanticsLabel('$bad, yanlış'), findsOneWidget);
    expect(find.bySemanticsLabel('Kalan süre: 57 saniye'), findsOneWidget);
    expect(find.bySemanticsLabel('0 seri'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 800));
    expect(vm.revealing, isFalse);
    expect(vm.question, isNot(same(q)));
    await t.pump(const Duration(milliseconds: 200));
    expect(find.text('−3 sn'), findsNothing);

    await runOut(t);
    expect(vm.phase, SprintPhase.finished);
    expect(find.text('Süre doldu!'), findsOneWidget);
    expect(find.text('Yeni rekor!'), findsOneWidget);
    expect(find.text('İlk rekorun: 1 doğru. Şimdi bunu geç!'), findsOneWidget);
    for (final label in ['Doğru', 'Yanlış', 'Doğruluk', 'En iyi']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Tekrar oyna'), findsOneWidget);
    expect(find.text('Sonucu paylaş'), findsOneWidget);
    expect(records.of(GameIds.mathSprint)?.best, 1);
    await t.pump(const Duration(seconds: 2)); // sayılar ve kutlama biter
    expect(find.text('%50'), findsOneWidget);

    // Tekrar oyna → yeniden 3-2-1.
    await t.tap(find.text('Tekrar oyna'));
    await _switched(t);
    expect(find.text('Hazır ol'), findsOneWidget);
    expect(find.byType(SprintResult), findsNothing);
    _noError(t);
  });

  testWidgets('başlangıç kartı kayıtlı rekoru gösterir; rekor geçilmezse "Rekoru geçmek için … doğru daha"', (t) async {
    await records.submit(GameIds.mathSprint, 32);
    await pumpView(t);
    expect(find.text('Rekor: 32 doğru'), findsOneWidget);

    await startRun(t);
    await runOut(t);
    expect(find.text('Süre doldu!'), findsOneWidget);
    expect(find.text('Yeni rekor!'), findsNothing);
    expect(find.text('Rekorun 32 doğru. Bir tur daha?'), findsOneWidget);
    expect(find.text('Rekoru geçmek için 33 doğru daha'), findsOneWidget);
    _noError(t);
  });

  testWidgets('uygulama arka plana geçince duraklar, süre durur; Devam et → 3-2-1, aynı sorudan sürer', (t) async {
    await pumpView(t);
    final vm = await startRun(t);
    await t.pump(const Duration(seconds: 2));
    final q = vm.question;
    final left = vm.remaining;

    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    addTearDown(() => t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    await t.pump();
    expect(vm.phase, SprintPhase.paused);
    expect(find.text('Duraklatıldı'), findsOneWidget);
    expect(find.text('Devam et'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    expect(vm.remaining, left);

    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.tap(find.text('Devam et'));
    await t.pump();
    expect(find.text('Hazır ol'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await t.pump(_sec);
    }
    expect(vm.phase, SprintPhase.running);
    expect(vm.question, same(q));
    _noError(t);
  });

  testWidgets('"?" koşuyu duraklatır ve tanıtımı açar; duraklat düğmesi de durdurur', (t) async {
    await pumpView(t);
    final vm = await startRun(t);
    await t.tap(find.bySemanticsLabel('Nasıl oynanır?'));
    await t.pumpAndSettle();
    expect(vm.phase, SprintPhase.paused);
    expect(find.text('60 saniyen var. İşlemi çöz, doğru cevaba dokun.'), findsOneWidget);
    await t.tap(find.text('Anladım'));
    await t.pumpAndSettle();
    await t.tap(find.text('Devam et'));
    await t.pump();
    for (var i = 0; i < 3; i++) {
      await t.pump(_sec);
    }
    expect(vm.phase, SprintPhase.running);

    await t.tap(find.bySemanticsLabel('Duraklat'));
    await t.pump();
    expect(vm.phase, SprintPhase.paused);
    _noError(t);
  });

  testWidgets('ilk açılışta tanıtım bir kez açılır', (t) async {
    SharedPreferences.setMockInitialValues({});
    store = await CacheStore.create();
    await pumpView(t);
    await t.pumpAndSettle();
    expect(find.text('Nasıl oynanır?'), findsOneWidget);
    expect(find.textContaining('Rekorunu kır!'), findsOneWidget);
    expect(store.readBool(GameIntro.storeKey(GameIds.mathSprint)), isTrue);
    await t.tap(find.text('Anladım'));
    await t.pumpAndSettle();
    expect(find.textContaining('Rekorunu kır!'), findsNothing);
    expect(find.text('Hazır mısın?'), findsOneWidget);
  });

  // Dar ekran, büyük yazı, koyu tema, hareketi azalt ve yatay ekranda taşma yok: başlangıç, koşu (yanlış gösterimi,
  // duraklatma, son saniyeler dahil) ve sonuç.
  for (final (locale, start, again) in [
    (const Locale('tr'), 'Başla', 'Tekrar oyna'),
    (const Locale('en'), 'Start', 'Play again'),
  ]) {
    for (final (name, size, scale, dark, still) in [
      ('360 yazı 1.0', const Size(360, 640), 1.0, false, false),
      ('360 yazı 1.35 koyu', const Size(360, 640), 1.35, true, false),
      ('360 yazı 2.0 koyu hareketsiz', const Size(360, 640), 2.0, true, true),
      ('320 yazı 2.0', const Size(320, 568), 2.0, false, false),
      ('yatay 640×360 yazı 2.0', const Size(640, 360), 2.0, false, false),
    ]) {
      testWidgets('taşma yok: $name (${locale.languageCode})', (t) async {
        await records.submit(GameIds.mathSprint, 1);
        await pumpView(t, size: size, scale: scale, dark: dark, reduceMotion: still, locale: locale);
        _noError(t);
        final vm = await startRun(t, start: start);
        for (var i = 0; i < 3; i++) {
          vm.answer(vm.question!.answer);
        }
        vm.answer(wrongOf(vm));
        await t.pump();
        _noError(t);
        vm.pause();
        await t.pump();
        await t.pump(GameScaffold.switchDuration);
        _noError(t);
        vm.resume();
        await runOut(t);
        expect(find.byType(SprintResult), findsOneWidget);
        expect(find.text(again), findsOneWidget);
        await t.pump(const Duration(seconds: 2));
        _noError(t);
      });
    }
  }
}
