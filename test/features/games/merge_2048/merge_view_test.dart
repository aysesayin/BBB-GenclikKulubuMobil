import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/features/games/data/game_records.dart';
import 'package:bbb_genclik_kulubu_app/features/games/merge_2048/data/merge_board.dart';
import 'package:bbb_genclik_kulubu_app/features/games/merge_2048/view/merge_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/merge_2048/view_model/merge_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/merge_2048/widgets/merge_board_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/widgets/frame/frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../frame/frame_test_app.dart';

void main() {
  late CacheStore store;
  late GameRecords records;

  setUp(() async {
    SharedPreferences.setMockInitialValues({GameIntro.storeKey(GameIds.merge2048): true});
    store = await CacheStore.create();
    records = GameRecords(store);
    await sl.reset();
    sl.registerSingleton<CacheStore>(store);
  });
  tearDown(() => sl.reset());

  Future<void> pumpView(
    WidgetTester t, {
    List<int>? cells,
    int score = 0,
    Size size = const Size(360, 640),
    Locale locale = const Locale('tr'),
    bool dark = false,
    double scale = 1,
    bool reduceMotion = false,
  }) async {
    setScreen(t, size);
    if (cells != null) {
      await t.runAsync(() => store.writeJson(MergeViewModel.storeKey, {'cells': cells, 'score': score}));
    }
    await t.pumpWidget(
      frameTestApp(
        MergeView(store: store, records: records, random: math.Random(5)),
        locale: locale,
        dark: dark,
        scale: scale,
        reduceMotion: reduceMotion,
      ),
    );
    await t.pumpAndSettle();
  }

  /// Sonuç ekranında maskot ve konfeti hep kıpırdar: `pumpAndSettle` bitmez, belli süre beklenir.
  Future<void> rest(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  MergeBoard boardOf(WidgetTester t) => t.widget<MergeBoardView>(find.byType(MergeBoardView)).board;

  /// Sol sütunda 2, 2: aşağı / yukarı birleşir.
  final column = [2, 0, 0, 0, 2, ...List.filled(11, 0)];
  final row = [2, 2, ...List.filled(14, 0)];

  testWidgets('kaydırınca bir hamle: karolar birleşir, puan yazılır; parmak kalkmadan ikinci hamle yok', (t) async {
    await pumpView(t, cells: row);
    final g = await t.startGesture(t.getCenter(find.byType(MergeBoardView)));
    await g.moveBy(const Offset(30, 4));
    await g.moveBy(const Offset(60, 0));
    await g.moveBy(const Offset(-90, 0));
    await g.up();
    await t.pumpAndSettle();
    expect(boardOf(t).score, 4);
    expect(boardOf(t).cells[3], 4, reason: 'sağa gitti');
    expect(boardOf(t).cells.where((v) => v != 0), hasLength(2));
    await t.dragFrom(t.getCenter(find.byType(MergeBoardView)), const Offset(8, 8));
    await t.pumpAndSettle();
    expect(boardOf(t).cells[3], 4, reason: 'küçük kıpırdama hamle değil');
  });

  testWidgets('aynı hamleler ok düğmeleriyle ve klavyeyle', (t) async {
    await pumpView(t, cells: column);
    await t.tap(find.bySemanticsLabel('Aşağı kaydır'));
    await t.pumpAndSettle();
    expect(boardOf(t).cells[12], 4);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await t.pumpAndSettle();
    expect(boardOf(t).cells[0], 4);
    for (final name in ['Sola kaydır', 'Yukarı kaydır', 'Aşağı kaydır', 'Sağa kaydır']) {
      expect(t.getSize(find.bySemanticsLabel(name)).shortestSide, greaterThanOrEqualTo(48));
    }
  });

  testWidgets('küçük ekranda tahtada kaydırmak sayfayı oynatmaz', (t) async {
    await pumpView(t, cells: column, size: const Size(320, 420));
    final before = t.getTopLeft(find.byType(MergeBoardView));
    await t.dragFrom(t.getCenter(find.byType(MergeBoardView)), const Offset(0, -120));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.byType(MergeBoardView)), before);
    expect(boardOf(t).score, 4);
  });

  testWidgets('ekran okuyucu tahtayı satır satır okur', (t) async {
    final handle = t.ensureSemantics();
    await pumpView(t, cells: [2, 0, 4, 0, ...List.filled(12, 0)]);
    expect(
      find.bySemanticsLabel(
        'Tahta. 1. satır: 2, boş, 4, boş. 2. satır: boş, boş, boş, boş. 3. satır: boş, boş, boş, boş. 4. satır: boş, boş, boş, boş',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('2048: kutlama, "Devam et" aynı tahtayla sürer', (t) async {
    await pumpView(t, cells: [1024, 1024, ...List.filled(14, 0)], score: 9000);
    await t.tap(find.bySemanticsLabel('Sola kaydır'));
    await rest(t);
    expect(find.text('2048 yaptın!'), findsOneWidget);
    expect(find.text('Yeni rekor!'), findsOneWidget);
    await t.ensureVisible(find.text('Devam et'));
    await t.tap(find.text('Devam et'));
    await rest(t);
    expect(find.text('2048 yaptın!'), findsNothing);
    expect(boardOf(t).cells[0], 2048);
  });

  testWidgets('hamle kalmayınca sonuç; "Tekrar oyna" yeni tahta açar', (t) async {
    await pumpView(t, cells: [2, 2, 8, 16, 32, 64, 128, 256, 8, 16, 32, 64, 128, 256, 512, 1024], score: 700);
    await t.tap(find.bySemanticsLabel('Sola kaydır'));
    await rest(t);
    expect(find.text('Hamle kalmadı'), findsOneWidget);
    await t.ensureVisible(find.text('Tekrar oyna'));
    await t.tap(find.text('Tekrar oyna'));
    await rest(t);
    expect(boardOf(t).score, 0);
    expect(boardOf(t).cells.where((v) => v != 0), hasLength(2));
  });

  testWidgets('"Baştan başla" puan varken sorar', (t) async {
    await pumpView(t, cells: row, score: 40);
    await t.tap(find.bySemanticsLabel('Baştan başla'));
    await t.pumpAndSettle();
    expect(find.text('Baştan başlansın mı?'), findsOneWidget);
    await t.tap(find.text('Vazgeç'));
    await t.pumpAndSettle();
    expect(boardOf(t).score, 40);
    await t.tap(find.bySemanticsLabel('Baştan başla'));
    await t.pumpAndSettle();
    await t.tap(find.text('Baştan başla'));
    await t.pumpAndSettle();
    expect(boardOf(t).score, 0);
    expect(records.of(GameIds.merge2048)!.best, 40);
  });

  testWidgets('ilk açılışta "Nasıl oynanır?"', (t) async {
    await t.runAsync(() => store.writeBool(GameIntro.storeKey(GameIds.merge2048), value: false));
    await pumpView(t);
    expect(find.text('Anladım'), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets('erişilebilirlik: yazı kontrastı ve düğme adları (${dark ? 'koyu' : 'açık'})', (t) async {
      final handle = t.ensureSemantics();
      await pumpView(
        t,
        cells: [2, 4, 8, 16, 32, 64, 128, 256, 512, 1024, 2048, 4096, 8192, 0, 0, 0],
        score: 9000,
        dark: dark,
      );
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      handle.dispose();
    });
  }

  // Oyun ve sonuç ekranı: taşma yok, tahta ekrana sığar.
  for (final (name, size, scale, locale, dark, reduce) in [
    ('dar ekran', const Size(320, 568), 1.0, const Locale('tr'), false, false),
    ('büyük yazı', const Size(360, 640), 2.0, const Locale('de'), true, false),
    ('yatay', const Size(780, 360), 1.3, const Locale('ru'), false, false),
    ('Arapça', const Size(360, 640), 1.3, const Locale('ar'), true, true),
    ('tablet', const Size(820, 1180), 1.0, const Locale('zh'), false, false),
  ]) {
    testWidgets('yerleşim: $name', (t) async {
      await pumpView(
        t,
        cells: [2, 4, 8, 16, 32, 64, 128, 256, 512, 1024, 4096, 8192, 131072, 1024, 1024, 0],
        score: 123456,
        size: size,
        scale: scale,
        locale: locale,
        dark: dark,
        reduceMotion: reduce,
      );
      expect(t.takeException(), isNull);
      final board = t.getRect(find.byType(MergeBoardView));
      expect(board.width, lessThanOrEqualTo(size.width - 40));
      expect(board.width, closeTo(board.height, .5));
      // Arapçada da sol soldur.
      expect(t.getCenter(find.text('131072')).dx, lessThan(board.center.dx));
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await rest(t);
      expect(t.takeException(), isNull);
      expect(find.byType(GameResultPanel), findsOneWidget);
    });
  }
}
