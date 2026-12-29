import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/features/games/merge_2048/data/merge_board.dart';
import 'package:flutter_test/flutter_test.dart';

/// İlk satırı [row], gerisi boş tahta.
List<int> firstRow(List<int> row) => [...row, ...List.filled(12, 0)];

void main() {
  List<Object?> slide(List<int> cells, MergeDirection d) {
    final b = MergeBoard.of(cells);
    final gained = b.slide(d);
    return [b.cells, gained];
  }

  group('kaydırma ve birleşme', () {
    test('karolar kenara yığılır, eşitler birleşir, puan yeni karonun değeri', () {
      expect(slide(firstRow([0, 2, 0, 2]), MergeDirection.left), [
        firstRow([4, 0, 0, 0]),
        4,
      ]);
      expect(slide(firstRow([2, 0, 4, 0]), MergeDirection.right), [
        firstRow([0, 0, 2, 4]),
        0,
      ]);
      expect(slide(firstRow([2, 4, 2, 4]), MergeDirection.left), [
        firstRow([2, 4, 2, 4]),
        null,
      ]);
    });

    test('bir karo hamlede bir kez birleşir; gidilen kenara yakın çift önce', () {
      expect(slide(firstRow([2, 2, 2, 2]), MergeDirection.left), [
        firstRow([4, 4, 0, 0]),
        8,
      ]);
      expect(slide(firstRow([2, 2, 2, 0]), MergeDirection.left), [
        firstRow([4, 2, 0, 0]),
        4,
      ]);
      expect(slide(firstRow([2, 2, 2, 0]), MergeDirection.right), [
        firstRow([0, 0, 2, 4]),
        4,
      ]);
      expect(slide(firstRow([4, 2, 2, 0]), MergeDirection.left), [
        firstRow([4, 4, 0, 0]),
        4,
      ]);
      expect(slide(firstRow([2, 2, 4, 0]), MergeDirection.left), [
        firstRow([4, 4, 0, 0]),
        4,
      ]);
    });

    test('yukarı ve aşağı sütunlarda çalışır', () {
      const cells = [2, 0, 0, 0, 2, 4, 0, 0, 0, 0, 0, 0, 4, 4, 0, 8];
      expect(slide(cells, MergeDirection.up), [
        [4, 8, 0, 8, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        12,
      ]);
      expect(slide(cells, MergeDirection.down), [
        [0, 0, 0, 0, 0, 0, 0, 0, 4, 0, 0, 0, 4, 8, 0, 8],
        12,
      ]);
    });

    test('hiçbir karo oynamazsa hamle sayılmaz', () {
      final b = MergeBoard.of(firstRow([4, 2, 0, 0]), score: 20);
      expect(b.slide(MergeDirection.left), isNull);
      expect(b.slide(MergeDirection.up), isNull);
      expect(b.score, 20);
    });
  });

  test('karo kimliği kayarken aynı kalır; birleşenler yeni karonun altında bir hamle durur', () {
    final b = MergeBoard.of(firstRow([2, 0, 2, 8]));
    final eight = b.tiles.firstWhere((t) => t.value == 8).id;
    b.slide(MergeDirection.left);
    expect(b.tiles.map((t) => (t.value, t.cell, t.from)), [
      (2, 0, MergeTileOrigin.absorbed),
      (2, 0, MergeTileOrigin.absorbed),
      (4, 0, MergeTileOrigin.merged),
      (8, 1, MergeTileOrigin.slid),
    ]);
    expect(b.tiles.last.id, eight);
    b.slide(MergeDirection.right);
    expect(b.tiles.where((t) => t.from == MergeTileOrigin.absorbed), isEmpty);
  });

  test('yeni oyun iki karoyla başlar; yeni karo boş kareye gelir, onda biri 4', () {
    final b = MergeBoard(random: math.Random(3))..start();
    expect(b.cells.where((v) => v > 0), hasLength(2));
    expect(b.score, 0);

    var fours = 0;
    final random = math.Random(5);
    for (var i = 0; i < 2000; i++) {
      final one = MergeBoard.of(const [2, 4, 2, 4, 4, 2, 4, 2, 2, 4, 0, 4, 4, 2, 4, 2], random: random);
      final t = one.spawn()!;
      expect(t.cell, 10);
      expect(t.value, anyOf(2, 4));
      if (t.value == 4) fours++;
      expect(one.spawn(), isNull);
    }
    expect(fours, inInclusiveRange(150, 250));
  });

  test('hamle kalmaması: tahta dolu ve komşu eşit yok', () {
    const full = [2, 4, 2, 4, 4, 2, 4, 2, 2, 4, 2, 4, 4, 2, 4, 2];
    expect(MergeBoard.of(full).canMove, isFalse);
    expect(MergeBoard.of([...full]..[15] = 0).canMove, isTrue);
    expect(MergeBoard.of([...full]..[15] = 4).canMove, isTrue); // yan ve üst komşuyla eşit
    // Satır sonu ile sonraki satır başı komşu değildir.
    expect(
      MergeBoard.of(
        [...full]
          ..[3] = 8
          ..[4] = 8,
      ).canMove,
      isFalse,
    );
  });
}
