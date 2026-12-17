import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/sudoku/data/sudoku_generator.dart';
import 'package:bbb_genclik_kulubu_app/features/games/sudoku/view/sudoku_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/sudoku/widgets/sudoku_board.dart';
import 'package:bbb_genclik_kulubu_app/features/games/sudoku/widgets/sudoku_play_area.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../frame/frame_test_app.dart';

class _Repo extends Mock implements GamesRepository {}

/// Temel ızgara (1. satır 1 2 3 4 5 6, 2. satır 4 5 6 1 2 3 …) ve boş kareleri.
SudokuPuzzle _puzzle(List<int> blanks) {
  final solution = SudokuGenerator.baseGrid();
  final givens = List.of(solution);
  for (final i in blanks) {
    givens[i] = 0;
  }
  return SudokuPuzzle(solution: solution, givens: givens);
}

void main() {
  late _Repo repo;
  late CacheStore store;
  final now = DateTime(2026, 12, 17, 10);

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));

  setUp(() async {
    // Tanıtım görülmüş sayılır (yoksa alt sayfa oyunu örter); tanıtım testi kendi deposunu kurar.
    SharedPreferences.setMockInitialValues({GameIntro.storeKey(GameIds.sudoku): true});
    store = await CacheStore.create();
    repo = _Repo();
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult()));
    await sl.reset();
  });

  Future<void> pumpView(
    WidgetTester t, {
    List<int> blanks = const [1, 8, 35],
    double scale = 1,
    bool dark = false,
    bool reduceMotion = false,
    Locale locale = const Locale('tr'),
    Size size = const Size(360, 640),
  }) async {
    setScreen(t, size);
    await t.pumpWidget(
      frameTestApp(
        SudokuView(
          game: const Game(id: GameIds.sudoku, title: 'Mini Sudoku', kind: GameKind.sudoku),
          repository: repo,
          store: store,
          puzzleFor: (_) => _puzzle(blanks),
          clock: () => now,
        ),
        locale: locale,
        dark: dark,
        scale: scale,
        reduceMotion: reduceMotion,
      ),
    );
    await t.pump();
  }

  Finder label(String s) => find.bySemanticsLabel(s);

  testWidgets('kareye rakam yazılır; çakışma kırmızı + metinle işaretlenir, düzeltilince kalkar', (t) async {
    await pumpView(t);
    expect(find.text('Mini Sudoku'), findsOneWidget);
    expect(label('Satır 1, sütun 1, ipucu 1'), findsOneWidget);
    expect(label('Satır 1, sütun 2, boş'), findsOneWidget);
    expect(find.text('33/36 dolu'), findsOneWidget);

    // 1'lerin hepsi ipucu: tuşu "tamam" görünür. İlk boş kare seçili: 1 yazınca satırdaki ve sütundaki 1'lerle çakışır.
    expect(label('1'), findsNothing);
    await t.tap(label('1, hepsi yerleşti'));
    await t.pump();
    expect(label('Satır 1, sütun 2, 1, çakışma'), findsOneWidget);
    expect(label('Satır 1, sütun 1, ipucu 1, çakışma'), findsOneWidget);
    expect(find.text('3 çakışma'), findsOneWidget);

    await t.tap(label('2'));
    await t.pump();
    expect(label('Satır 1, sütun 2, 2'), findsOneWidget);
    expect(find.textContaining('çakışma'), findsNothing);
    expect(find.text('34/36 dolu'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Not modu notu yazar, Sil notu siler; ipucu karesinde tuşlar pasif', (t) async {
    await pumpView(t);
    await t.tap(label('Not modu'));
    await t.pump();
    expect(find.text('Açık'), findsOneWidget);
    await t.tap(label('3, not olarak'));
    await t.tap(label('5, not olarak'));
    await t.pump();
    expect(label('Satır 1, sütun 2, notlar 3, 5'), findsOneWidget);

    await t.tap(label('Sil'));
    await t.pump();
    expect(label('Satır 1, sütun 2, boş'), findsOneWidget);

    // İpucu seçilince rakam yazılmaz.
    await t.tap(label('Not modu'));
    await t.tap(label('Satır 1, sütun 1, ipucu 1'));
    await t.pump();
    await t.tap(label('5'), warnIfMissed: false);
    await t.pump();
    expect(label('Satır 1, sütun 1, ipucu 1'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('donanım klavyesi: rakam yazar, oklar seçimi taşır, Backspace siler', (t) async {
    await pumpView(t);
    await t.sendKeyEvent(LogicalKeyboardKey.digit2);
    await t.pump();
    expect(label('Satır 1, sütun 2, 2'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.backspace);
    await t.pump();
    expect(label('Satır 1, sütun 2, boş'), findsOneWidget);
  });

  testWidgets('ızgara doğru dolunca sonuç paneli: süre, düzeltme, not, çözülmüş ızgara', (t) async {
    await pumpView(t, blanks: const [1, 8]);
    await t.tap(label('2'));
    await t.pump();
    await t.tap(label('Satır 2, sütun 3, boş'));
    await t.pump();
    await t.tap(label('6'));
    await t.pump();
    await t.pump(GameScaffold.switchDuration);
    await t.pump(GameScaffold.switchDuration);
    await t.pump(const Duration(seconds: 3)); // sayaçlar ve kutlama biter
    expect(find.text('Tebrikler!'), findsOneWidget);
    expect(find.text('Izgarayı 0:00 sürede çözdün.'), findsOneWidget);
    expect(label('Süre: 0:00'), findsOneWidget);
    expect(label('Düzeltme: 0'), findsOneWidget);
    expect(label('Not: 0'), findsOneWidget);
    expect(label('Çözülmüş ızgara'), findsOneWidget);
    expect(find.text('Sonucu paylaş'), findsOneWidget);
    expect(find.byType(SudokuPlayArea), findsNothing);
    verify(() => repo.finish(GameIds.sudoku, any())).called(1);
    expect(t.takeException(), isNull);
  });

  testWidgets('dikey ekranda ızgara tam genişlikte ve kaydırmasız', (t) async {
    await pumpView(t);
    expect(t.getSize(find.byType(SudokuBoard)).width, 320);
    final scroll = t.state<ScrollableState>(
      find.descendant(of: find.byType(SudokuPlayArea), matching: find.byType(Scrollable)).first,
    );
    expect(scroll.position.maxScrollExtent, 0);
  });

  for (final (name, locale) in frameLocales) {
    for (final size in const [Size(360, 640), Size(640, 360)]) {
      testWidgets(
        '$name ${size.width.toInt()}×${size.height.toInt()} yazı 2.0, koyu tema, hareket azaltılmış: taşma yok',
        (t) async {
          await pumpView(t, scale: 2, dark: true, reduceMotion: true, locale: locale, size: size, blanks: const [1, 8]);
          expect(t.takeException(), isNull);
          final cell = find.bySemanticsLabel(RegExp(r'^(Satır|Row) 1, (sütun|column) 2, '));
          expect(cell, findsOneWidget);
          if (size.width < size.height) {
            // Dikey 360×640 yazı 2.0'da da ızgara kaydırmadan sığar.
            final scroll = t.state<ScrollableState>(
              find.descendant(of: find.byType(SudokuPlayArea), matching: find.byType(Scrollable)).first,
            );
            expect(scroll.position.maxScrollExtent, 0);
          }
          // Yatayda yazı 2.0'da tuşlar ızgaranın yanında kayabilir.
          Future<void> tapKey(String key) async {
            await t.ensureVisible(find.bySemanticsLabel(key));
            await t.pump();
            await t.tap(find.bySemanticsLabel(key));
            await t.pump();
          }

          await tapKey('2');
          await t.tap(find.bySemanticsLabel(RegExp(r'^(Satır|Row) 2, (sütun|column) 3, ')));
          await t.pump();
          await tapKey('6');
          await t.pump();
          await t.pump();
          expect(find.byType(GameResultPanel), findsOneWidget);
          await t.pump(const Duration(seconds: 3));
          expect(t.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('ilk açılışta "Nasıl oynanır?" bir kez açılır', (t) async {
    SharedPreferences.setMockInitialValues({});
    store = await CacheStore.create();
    await pumpView(t);
    await t.pumpAndSettle();
    expect(find.text('Nasıl oynanır?'), findsOneWidget);
    expect(find.textContaining('kalın çizgili kutuya'), findsOneWidget);
    expect(store.readBool(GameIntro.storeKey(GameIds.sudoku)), isTrue);
  });
}
