import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/features/games/chess/data/chess_board.dart';
import 'package:bbb_genclik_kulubu_app/features/games/chess/view/chess_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/chess/view_model/chess_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/chess/widgets/chess_board_view.dart';
import 'package:bbb_genclik_kulubu_app/features/games/data/game_records.dart';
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
    SharedPreferences.setMockInitialValues({GameIntro.storeKey(GameIds.chess): true});
    store = await CacheStore.create();
    records = GameRecords(store);
    await sl.reset();
    sl.registerSingleton<CacheStore>(store);
  });
  tearDown(() => sl.reset());

  Future<void> pumpView(
    WidgetTester t, {
    List<String> moves = const [],
    ChessMode mode = ChessMode.twoPlayers,
    List<String> replies = const [],
    Size size = const Size(360, 640),
    Locale locale = const Locale('tr'),
    bool dark = false,
    double scale = 1,
    bool reduceMotion = false,
  }) async {
    setScreen(t, size);
    if (moves.isNotEmpty) {
      await t.runAsync(
        () => store.writeJson(ChessViewModel.storeKey, {'mode': mode.name, 'white': true, 'moves': moves}),
      );
    }
    var i = 0;
    await t.pumpWidget(
      frameTestApp(
        ChessView(store: store, records: records, random: math.Random(1), engine: (_) async => replies[i++]),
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

  ChessViewModel vmOf(WidgetTester t) => t.widget<ChessBoardView>(find.byType(ChessBoardView)).vm;

  /// Kareye dokunur (tahtadaki yerinden).
  Future<void> tapSquare(WidgetTester t, String name) async {
    final board = t.getRect(find.byType(ChessBoardView));
    final cell = board.width / 8;
    final s = ChessBoard.squareOf(name)!;
    final flipped = vmOf(t).flipped;
    final col = flipped ? 7 - s % 8 : s % 8, row = flipped ? s ~/ 8 : 7 - s ~/ 8;
    await t.tapAt(board.topLeft + Offset((col + .5) * cell, (row + .5) * cell));
    await t.pump();
  }

  Future<void> play(WidgetTester t, String uci) async {
    await tapSquare(t, uci.substring(0, 2));
    await tapSquare(t, uci.substring(2, 4));
    await t.pumpAndSettle();
  }

  List<String> movesOf(WidgetTester t) => [for (final m in vmOf(t).game.moves) m.uci];

  testWidgets('seçim → telefona karşı oyun: kişi oynar, telefon yanıtlar; geri al', (t) async {
    await pumpView(t, replies: ['e7e5']);
    expect(find.text('Rakibini seç'), findsOneWidget);
    await t.tap(find.text('Orta'));
    await t.tap(find.text('Başla'));
    await t.pumpAndSettle();
    expect(find.text('Telefon · Orta'), findsOneWidget);
    expect(find.text('Sıra sende'), findsOneWidget);
    await tapSquare(t, 'e2');
    await tapSquare(t, 'e4');
    expect(find.text('Düşünüyor…'), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(movesOf(t), ['e2e4', 'e7e5']);
    expect(find.textContaining('Son hamle'), findsOneWidget);
    await t.ensureVisible(find.text('Geri al'));
    await t.tap(find.text('Geri al'));
    await t.pumpAndSettle();
    expect(movesOf(t), isEmpty);
  });

  testWidgets('iki kişi: zorluk ve renk sorulmaz; tahta çevrilince kareler de döner', (t) async {
    await pumpView(t);
    await t.tap(find.text('İki kişi'));
    await t.pumpAndSettle();
    expect(find.text('Zorluk'), findsNothing);
    await t.tap(find.text('Başla'));
    await t.pumpAndSettle();
    await play(t, 'e2e4');
    await t.ensureVisible(find.text('Tahtayı çevir'));
    await t.tap(find.text('Tahtayı çevir'));
    await t.pumpAndSettle();
    await play(t, 'e7e5');
    expect(movesOf(t), ['e2e4', 'e7e5']);
  });

  testWidgets('ekran okuyucu: her kare düğme; gidilecek ve alınacak kareler söylenir, dokunuş oynar', (t) async {
    final handle = t.ensureSemantics();
    await pumpView(t, moves: ['e2e4', 'd7d5']);
    expect(find.bySemanticsLabel('e4, beyaz piyon'), findsOneWidget);
    expect(find.bySemanticsLabel('e5, boş'), findsOneWidget);
    t.semantics.tap(find.semantics.byLabel('e4, beyaz piyon'));
    await t.pump();
    expect(find.bySemanticsLabel('e5, boş, gidebilirsin'), findsOneWidget);
    expect(find.bySemanticsLabel('d5, siyah piyon, alabilirsin'), findsOneWidget);
    t.semantics.tap(find.semantics.byLabel('d5, siyah piyon, alabilirsin'));
    await t.pumpAndSettle();
    expect(movesOf(t).last, 'e4d5');
    expect(find.bySemanticsLabel(RegExp('Beyaz.*Aldıkları: siyah piyon, 1 puan önde')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('klavye: oklar gezer, Enter seçer ve oynar', (t) async {
    await pumpView(t, moves: ['e2e4', 'e7e5']);
    Focus.of(
      t.element(find.descendant(of: find.byType(ChessBoardView), matching: find.byType(LayoutBuilder)).first),
    ).requestFocus();
    await t.pump();
    // İlk ok sırası gelenin şahında başlar (e1); f1 fili → c4'e gider: önce f1, sonra c4.
    for (final k in [LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowRight]) {
      await t.sendKeyEvent(k);
    }
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(vmOf(t).selected, ChessBoard.squareOf('f1'));
    for (final k in [
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowLeft,
    ]) {
      await t.sendKeyEvent(k);
    }
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(movesOf(t).last, 'f1c4');
  });

  testWidgets('terfi sayfası: kapatılınca piyon kalır, seçilen taş gelir', (t) async {
    await pumpView(t, moves: ['a2a4', 'b7b5', 'a4b5', 'a7a6', 'b5a6', 'h7h6', 'a6a7', 'h6h5']);
    await play(t, 'a7b8');
    expect(find.text('Piyonun ne olsun?'), findsOneWidget);
    await t.tapAt(const Offset(180, 20));
    await t.pumpAndSettle();
    expect(movesOf(t), hasLength(8));
    await tapSquare(t, 'b8');
    await t.pumpAndSettle();
    await t.tap(find.text('At'));
    await t.pumpAndSettle();
    expect(movesOf(t).last, 'a7b8n');
  });

  testWidgets('şah mat: sonuç ekranı, galibiyet; "Tekrar oyna" ve "Rakibi değiştir"', (t) async {
    await pumpView(
      t,
      mode: ChessMode.phone,
      moves: ['e2e4', 'e7e5', 'd1h5', 'b8c6', 'f1c4', 'g8f6'],
      replies: ['e7e5'],
    );
    await play(t, 'h5f7');
    await rest(t);
    expect(find.text('Kazandın!'), findsOneWidget);
    expect(find.text('Şah mat: şahın kaçacak yeri kalmadı.'), findsOneWidget);
    expect(records.of(GameIds.chess)!.best, 1);
    await t.ensureVisible(find.text('Rakibi değiştir'));
    await t.tap(find.text('Rakibi değiştir'));
    await rest(t);
    expect(find.text('Rakibini seç'), findsOneWidget);
    expect(find.text('Telefona karşı 1 oyunda 1 galibiyetin var.'), findsOneWidget);
  });

  testWidgets('"Yeni oyun" süren oyunda sorar', (t) async {
    await pumpView(t, moves: ['e2e4']);
    await t.tap(find.bySemanticsLabel('Yeni oyun'));
    await t.pumpAndSettle();
    expect(find.text('Yeni oyuna geçilsin mi?'), findsOneWidget);
    await t.tap(find.text('Yeni oyun'));
    await t.pumpAndSettle();
    expect(find.text('Rakibini seç'), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets('erişilebilirlik: yazı kontrastı ve düğme adları (${dark ? 'koyu' : 'açık'})', (t) async {
      final handle = t.ensureSemantics();
      await pumpView(t, dark: dark);
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await t.pumpWidget(const SizedBox());
      await pumpView(t, moves: ['e2e4', 'd7d5', 'e4d5'], dark: dark);
      await expectLater(t, meetsGuideline(textContrastGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  }

  // Seçim, oyun ve sonuç ekranı: taşma yok, tahta ekrana sığar.
  for (final (name, size, scale, locale, dark, reduce) in [
    ('dar ekran', const Size(320, 568), 1.0, const Locale('tr'), false, false),
    ('büyük yazı', const Size(360, 640), 2.0, const Locale('de'), true, false),
    ('yatay', const Size(780, 360), 1.3, const Locale('ru'), false, false),
    ('Arapça', const Size(360, 640), 1.3, const Locale('ar'), true, true),
    ('tablet', const Size(820, 1180), 1.0, const Locale('zh'), false, false),
  ]) {
    testWidgets('yerleşim: $name', (t) async {
      await pumpView(t, size: size, scale: scale, locale: locale, dark: dark, reduceMotion: reduce);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await pumpView(
        t,
        moves: [
          'e2e4',
          'd7d5',
          'e4d5',
          'd8d5',
          'b1c3',
          'd5e5',
          'f1e2',
          'e5g5',
          'g1f3',
          'g5g2',
          'h1g1',
          'g2h3',
          'c3b5',
          'h3f3',
          'b5c7',
        ],
        size: size,
        scale: scale,
        locale: locale,
        dark: dark,
        reduceMotion: reduce,
      );
      expect(t.takeException(), isNull);
      expect(vmOf(t).checkedKing, isNotNull);
      final board = t.getRect(find.byType(ChessBoardView));
      expect(board.width, lessThanOrEqualTo(size.width - 40));
      expect(board.width, closeTo(board.height, .5));
      // Arapçada da a sütunu soldadır: e8 şahı d8'e kaçar.
      await play(t, 'e8d8');
      expect(movesOf(t).last, 'e8d8');
      expect(t.takeException(), isNull);
    });
  }
}
