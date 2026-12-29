import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/features/games/data/game_records.dart';
import 'package:bbb_genclik_kulubu_app/features/games/merge_2048/data/merge_board.dart';
import 'package:bbb_genclik_kulubu_app/features/games/merge_2048/view_model/merge_view_model.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late CacheStore store;
  late GameRecords records;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await CacheStore.create();
    records = GameRecords(store);
  });

  MergeViewModel open({Duration delay = Duration.zero}) =>
      MergeViewModel(store: store, records: records, random: math.Random(3), resultDelay: delay);

  /// Verilen tahtayla süren oyun kaydı.
  Future<void> saved(List<int> cells, {int score = 0, int? best}) =>
      store.writeJson(MergeViewModel.storeKey, {'cells': cells, 'score': score, 'best': best});

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 5));

  /// 1024 + 1024 → sola kaydırınca 2048.
  final nearGoal = [1024, 1024, ...List.filled(14, 0)];

  /// Sola kaydırınca 2 + 2 birleşir, yeni karo tek boş göze düşer ve hamle kalmaz.
  final nearEnd = [2, 2, 8, 16, 32, 64, 128, 256, 8, 16, 32, 64, 128, 256, 512, 1024];

  test('yeni oyun iki karoyla başlar; hamle saklanır, yeniden açılınca kaldığı yerden sürer', () async {
    final vm = open();
    expect(vm.board.cells.where((v) => v != 0), hasLength(2));
    for (final d in MergeDirection.values) {
      vm.move(d);
    }
    await settle();
    final again = open();
    expect(again.board.cells, vm.board.cells);
    expect(again.score, vm.score);
    vm.dispose();
    again.dispose();
  });

  test('kayan karo yoksa hamle sayılmaz, tahta sallanır', () async {
    await saved([2, 0, 0, 0, ...List.filled(12, 0)]);
    final vm = open();
    expect(vm.move(MergeDirection.left), isNull);
    expect(vm.stuck, 1);
    expect(vm.board.cells.where((v) => v != 0), hasLength(1), reason: 'yeni karo gelmez');
    vm.dispose();
  });

  test('2048: kazandın ekranı bir kez; rekor ve oynama yazılır; devam edince bitiş oyunu yeniden saymaz', () async {
    await saved(nearGoal, score: 9000, best: 5000);
    final vm = open(delay: const Duration(milliseconds: 1));
    final move = vm.move(MergeDirection.left)!;
    expect(move.gained, 2048);
    expect(vm.settling, isTrue);
    expect(vm.move(MergeDirection.right), isNull, reason: 'sonuç beklenirken hamle yok');
    await settle();
    expect(vm.phase, MergePhase.won);
    expect(vm.newRecord, isTrue);
    expect((records.of(GameIds.merge2048)!.best, records.of(GameIds.merge2048)!.plays), (11048, 1));

    // Kazandın ekranında çıkılıp dönülse de aynı ekran.
    final again = open();
    expect((again.phase, again.canKeepGoing), (MergePhase.won, true));
    again.keepGoing();
    expect(again.phase, MergePhase.playing);
    again.move(MergeDirection.right);
    again.move(MergeDirection.down);
    expect(again.phase, MergePhase.playing, reason: 'ikinci kez kazandın demez');
    vm.dispose();
    again.dispose();
    await settle();
    expect(records.of(GameIds.merge2048)!.plays, 1);
  });

  test('hamle kalmayınca biter: kayıt silinir, sonraki açılış yeni oyun', () async {
    await saved(nearEnd, score: 700, best: 9000);
    final vm = open(delay: const Duration(milliseconds: 1));
    vm.move(MergeDirection.left);
    // Son göze gelen 2 ya da 4 komşularıyla (16, 256, 8, 64…) birleşmez; tahta dolu.
    await settle();
    expect(vm.board.canMove, isFalse);
    expect(vm.phase, MergePhase.over);
    expect(vm.newRecord, isFalse);
    vm.dispose();
    await settle();
    expect(store.readJson(MergeViewModel.storeKey), isNull);
    final next = open();
    expect(next.board.cells.where((v) => v != 0), hasLength(2));
    next.dispose();
  });

  test('baştan başlayınca ve ekran kapanınca süren oyunun puanı rekorsa kaybolmaz, oynama artmaz', () async {
    await saved([4, 4, ...List.filled(14, 0)], score: 100);
    final vm = open();
    vm.move(MergeDirection.left);
    vm.restart();
    await settle();
    expect(vm.score, 0);
    expect((records.of(GameIds.merge2048)!.best, records.of(GameIds.merge2048)!.plays), (108, 0));
    vm.dispose();
  });

  test('bozuk kayıt yeni oyun demektir', () async {
    for (final cells in <Object>[
      [3, ...List.filled(15, 0)],
      List.filled(16, 0),
      [2, 2],
      'x',
    ]) {
      await store.writeJson(MergeViewModel.storeKey, {'cells': cells, 'score': 5});
      final vm = open();
      expect(vm.score, 0, reason: '$cells');
      expect(vm.board.cells.where((v) => v != 0), hasLength(2));
      vm.dispose();
    }
  });

  test('sonuç beklenirken kapatılırsa hata çıkmaz', () async {
    await saved(nearGoal);
    fakeAsync((clock) {
      final vm = open(delay: const Duration(seconds: 1));
      vm.move(MergeDirection.left);
      vm.dispose();
      clock.elapse(const Duration(seconds: 2));
    });
  });
}
