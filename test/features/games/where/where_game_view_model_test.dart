import 'dart:math' as math;

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/where/view_model/where_game_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements GamesRepository {}

const _rounds = [
  WhereRound(id: 'r1', title: 'Ulu Cami', lat: 40.1840, lng: 29.0620),
  WhereRound(id: 'r2', title: 'Teleferik', lat: 40.1950, lng: 29.0900, hint: 'Uludağ eteği'),
  WhereRound(id: 'r3', title: 'Koza Han', lat: 40.1835, lng: 29.0630),
];

void main() {
  late _Repo repo;
  var now = DateTime(2026, 12, 7, 10);

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));
  setUp(() {
    repo = _Repo();
    now = DateTime(2026, 12, 7, 10);
  });

  WhereGameViewModel make() => WhereGameViewModel(repo, random: math.Random(1), clock: () => now);

  /// Turu oynar: [offset] derece kuzeye kayık iğne.
  Future<void> play(WhereGameViewModel vm, {double offset = 0}) async {
    final r = vm.current!;
    vm.placeGuess(LatLng(r.lat + offset, r.lng));
    vm.confirm();
    await vm.next();
  }

  test('yükle → iğne → onay → sonraki → bitiş; finish bir kez', () async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success(_rounds));
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 50)));
    final vm = make();
    await vm.load();
    expect(vm.state, isA<ViewSuccess<List<WhereRound>>>());
    expect(vm.roundCount, 3);
    expect(vm.index, 0);
    expect(vm.canConfirm, isFalse, reason: 'iğne yokken onay yok');

    vm.confirm();
    expect(vm.revealed, isFalse);

    // İğne düşer, taşınır; onaydan sonra taşınmaz.
    vm.placeGuess(const LatLng(40.0, 29.0));
    vm.placeGuess(const LatLng(40.1840, 29.0620));
    expect(vm.guess, const LatLng(40.1840, 29.0620));
    now = now.add(const Duration(seconds: 20));
    vm.confirm();
    expect(vm.revealed, isTrue);
    expect(vm.currentResult!.meters, 0);
    expect(vm.currentResult!.score, 1000);
    vm.placeGuess(const LatLng(40.0, 29.0));
    expect(vm.guess, const LatLng(40.1840, 29.0620));

    await vm.next();
    expect(vm.index, 1);
    expect(vm.guess, isNull);
    expect(vm.revealed, isFalse);

    await play(vm, offset: .1); // ~11 km → 0
    expect(vm.results[1].score, 0);
    expect(vm.isLastRound, isTrue);
    await play(vm, offset: .0135); // ~1,5 km
    expect(vm.finished, isTrue);
    expect(vm.results, hasLength(3));
    final third = vm.results[2].score;
    expect(third, inExclusiveRange(700, 760));

    final captured = verify(() => repo.finish(captureAny(), captureAny())).captured;
    expect(captured, hasLength(2), reason: 'tek gönderim');
    expect(captured[0], GameIds.whereIsIt);
    final f = captured[1] as GameFinish;
    expect(f.moves, 3);
    expect(f.score, 1000 + third);
    expect(f.success, isTrue);
    expect(f.durationMs, 20000);
    expect(f.sessionId, startsWith('where-'));
    expect(f.summary, startsWith('Nerede Bu? · 1.'));
    expect(vm.result!.awarded, 50);

    // Bitişten sonra next/retry yeniden göndermez.
    await vm.next();
    await vm.retrySubmit();
    verifyNever(() => repo.finish(any(), any()));
  });

  test('başarısız oyun success:false ile bildirilir; tekrar oyna yeni oturum açar', () async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success(_rounds));
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult()));
    final vm = make();
    await vm.load();
    final firstSession = vm.sessionId;
    for (var i = 0; i < 3; i++) {
      await play(vm, offset: .2);
    }
    expect(vm.total, 0);
    expect(vm.success, isFalse);
    final f = verify(() => repo.finish(any(), captureAny())).captured.single as GameFinish;
    expect(f.success, isFalse);
    expect(f.summary, 'Nerede Bu? · 0 puan');

    vm.restart();
    expect(vm.finished, isFalse);
    expect(vm.index, 0);
    expect(vm.results, isEmpty);
    expect(vm.sessionId, isNot(firstSession));
  });

  test('boş tur → boş durum', () async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success(<WhereRound>[]));
    final vm = make();
    await vm.load();
    expect(vm.state, isA<ViewEmpty<List<WhereRound>>>());
    expect(vm.current, isNull);
    vm.placeGuess(const LatLng(40, 29));
    expect(vm.guess, isNull);
  });

  test('tur yükleme hatası → hata; yeniden dene yükler', () async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = make();
    await vm.load();
    expect(vm.state, isA<ViewError<List<WhereRound>>>());
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success(_rounds));
    await vm.load();
    expect(vm.current!.id, 'r1');
  });

  test('gönderim hatası → yeniden dene aynı oturumla', () async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success(_rounds));
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = make();
    await vm.load();
    for (var i = 0; i < 3; i++) {
      await play(vm);
    }
    expect(vm.submitFailed, isTrue);
    expect(vm.result, isNull);

    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 50)));
    await vm.retrySubmit();
    expect(vm.submitFailed, isFalse);
    expect(vm.result!.awarded, 50);
    final calls = verify(() => repo.finish(any(), captureAny())).captured.cast<GameFinish>();
    expect(calls, hasLength(2));
    expect(calls[0].sessionId, calls[1].sessionId);
    expect(calls[1].score, 3000);
  });

  test('ipucu tur başına kapanır', () async {
    when(() => repo.whereRounds()).thenAnswer((_) async => const Success(_rounds));
    final vm = make();
    await vm.load();
    vm.showHint();
    expect(vm.hintOpen, isTrue);
    await play(vm);
    expect(vm.hintOpen, isFalse);
  });
}
