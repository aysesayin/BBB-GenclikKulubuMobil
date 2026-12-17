import 'dart:async';
import 'dart:math' show Random;

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game.dart';
import 'package:bbb_genclik_kulubu_app/data/models/games/game_settings.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/games_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/games/older/data/landmarks.dart';
import 'package:bbb_genclik_kulubu_app/features/games/older/view_model/older_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/games/word/data/word_rules.dart' show dayKeyOf, dayNumberOf;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements GamesRepository {}

Landmark _lm(String id, int year) =>
    Landmark(id: id, nameTr: id, nameEn: id, year: year, event: LandmarkEvent.built, kind: LandmarkKind.mosque);

/// 8 kart → kusursuz oyunda 7 seri (puan eşiği 5'in üstünde).
final _eight = [for (var i = 0; i < 8; i++) _lm('k$i', 1500 + i * 10)];

List<String> _ids(List<Landmark> xs) => [for (final x in xs) x.id];

void main() {
  late _Repo repo;
  late CacheStore store;
  var now = DateTime(2026, 12, 16, 10);

  setUpAll(() => registerFallbackValue(const GameFinish(sessionId: 's', durationMs: 0)));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await CacheStore.create();
    repo = _Repo();
    now = DateTime(2026, 12, 16, 10);
    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 50)));
  });

  OlderViewModel make({List<Landmark>? landmarks, Duration revealDelay = Duration.zero, int? threshold}) =>
      OlderViewModel(repo, store, clock: () => now, revealDelay: revealDelay, landmarks: landmarks ?? _eight, threshold: threshold);

  // Doğru cevap testte yıllardan ayrıca hesaplanır (view model'in cevabına güvenmeden).
  Landmark olderOf(OlderViewModel vm) => vm.known.year < vm.challenger.year ? vm.known : vm.challenger;
  Landmark newerOf(OlderViewModel vm) => vm.known.year < vm.challenger.year ? vm.challenger : vm.known;
  Future<void> right(OlderViewModel vm) => vm.pick(olderOf(vm));
  Future<void> wrong(OlderViewModel vm) => vm.pick(newerOf(vm));

  String keyOf(DateTime d) => '${OlderViewModel.storagePrefixValue}${dayKeyOf(d)}';
  List<GameFinish> finishes() =>
      verify(() => repo.finish(GameIds.older, captureAny())).captured.cast<GameFinish>();

  group('dailyOrder', () {
    test('aynı gün aynı sıra, başka gün başka sıra; kartlar eksiksiz, liste değişmez', () {
      final before = _ids(Landmarks.all);
      final a = OlderViewModel.dailyOrder(400, Landmarks.all);
      expect(_ids(a), _ids(OlderViewModel.dailyOrder(400, Landmarks.all)));
      expect(_ids(a), isNot(_ids(OlderViewModel.dailyOrder(401, Landmarks.all))));
      expect(_ids(a).toSet(), before.toSet());
      expect(a, hasLength(Landmarks.all.length));
      expect(_ids(Landmarks.all), before);
    });

    test('view model günün sırasını kullanır; aynı gün iki açılış aynı çifti gösterir', () {
      final vm = make(landmarks: Landmarks.all);
      expect(_ids(vm.sequence), _ids(OlderViewModel.dailyOrder(dayNumberOf(now), Landmarks.all)));
      expect(vm.known.id, vm.sequence[0].id);
      expect(vm.challenger.id, vm.sequence[1].id);
      now = now.add(const Duration(hours: 5));
      final again = make(landmarks: Landmarks.all);
      expect(_ids(again.sequence), _ids(vm.sequence));
    });

    test('günün sırasında yılları ±5 yakın iki kart yan yana gelmez (2000 gün)', () {
      for (var day = 20000; day < 22000; day++) {
        final order = OlderViewModel.dailyOrder(day, Landmarks.all);
        expect(order, hasLength(Landmarks.all.length));
        for (var i = 1; i < order.length; i++) {
          final gap = (order[i].year - order[i - 1].year).abs();
          expect(gap, greaterThanOrEqualTo(Landmarks.fairGap), reason: 'gün $day: ${order[i - 1].id} / ${order[i].id}');
        }
      }
    });

    test('zaten aralıklı kartlarda sıra yalnız karıştırmadır', () {
      expect(_ids(OlderViewModel.dailyOrder(400, _eight)), _ids([..._eight]..shuffle(Random(400 * 4099 + 11))));
    });
  });

  test('doğru seçim: gösterimde rozet ve gizli yıl, sonra alttaki kart üste geçer; seri ve en iyi artar', () async {
    final vm = make(revealDelay: const Duration(milliseconds: 30));
    final seq = vm.sequence;
    final first = vm.challenger;
    final choice = olderOf(vm);
    final picking = vm.pick(choice);

    // Gösterim: seçilen kart ve sonuç; ikinci dokunuş yok sayılır.
    expect(vm.revealing, isTrue);
    expect(vm.phase, OlderPhase.correct);
    expect(vm.picked?.id, choice.id);
    expect(vm.streak, 1);
    expect(vm.known.id, seq[0].id);
    await vm.pick(vm.known);
    await vm.pick(vm.challenger);
    expect(vm.streak, 1);

    await picking;
    expect(vm.revealing, isFalse);
    expect(vm.phase, OlderPhase.asking);
    expect(vm.picked, isNull);
    expect(vm.known.id, first.id);
    expect(vm.challenger.id, seq[2].id);
    expect(vm.streak, 1);
    expect(vm.best, 1);
    expect(vm.finished, isFalse);
    expect(store.readString(OlderViewModel.bestKey), '1');
    expect(store.readJson(keyOf(now)), containsPair('streak', 1));
    verifyNever(() => repo.finish(any(), any()));
  });

  test('günün kartlarında olmayan kart yok sayılır', () async {
    final vm = make();
    await vm.pick(vm.sequence[5]);
    await vm.pick(_lm('baska', 1000));
    expect(vm.streak, 0);
    expect(vm.revealing, isFalse);
    expect(vm.finished, isFalse);
  });

  test('yanlış seçim günü bitirir: finish bir kez (older-<gün>), son çift yıllarıyla kalır, sonra dokunuş yok', () async {
    final vm = make();
    await right(vm);
    await right(vm);
    final a = vm.known;
    final b = vm.challenger;
    now = now.add(const Duration(minutes: 2));
    await wrong(vm);

    expect(vm.finished, isTrue);
    expect(vm.revealing, isFalse);
    expect(vm.perfect, isFalse);
    expect(vm.finishedNow, isTrue);
    expect(vm.streak, 2);
    expect(vm.known.id, a.id);
    expect(vm.challenger.id, b.id);
    expect(vm.olderCard.id, (a.year < b.year ? a : b).id);
    expect(vm.result?.awarded, 50);

    final f = finishes().single;
    expect(f.sessionId, 'older-2026-12-16');
    expect(f.success, isFalse);
    expect(f.score, 2);
    expect(f.moves, 3);
    expect(f.durationMs, const Duration(minutes: 2).inMilliseconds);
    expect(f.summary, 'Hangisi Daha Eski? · 2 seri');

    await vm.pick(vm.known);
    await vm.pick(vm.challenger);
    expect(vm.streak, 2);
    verifyNever(() => repo.finish(any(), any()));
    expect(store.readJson(keyOf(now)), allOf(containsPair('over', true), containsPair('streak', 2)));
  });

  for (final (streak, success) in [(4, false), (5, true)]) {
    test('seri $streak → success: $success (varsayılan şart 5 seri)', () async {
      final vm = make();
      expect(vm.threshold, 5);
      expect(vm.goal, 5);
      for (var i = 0; i < streak; i++) {
        await right(vm);
      }
      await wrong(vm);
      expect(vm.success, success);
      final f = finishes().single;
      expect(f.success, success);
      expect(f.score, streak);
      expect(f.sessionId, 'older-2026-12-16');
      expect(f.contentKey, isNull, reason: 'her gün yeni sıra: tekrar anahtarı yok');
    });
  }

  group('panelin şartı (en az seri)', () {
    for (final (threshold, streak, success) in [(3, 2, false), (3, 3, true), (1, 0, false), (1, 1, true)]) {
      test('şart $threshold, seri $streak → success: $success', () async {
        final vm = make(threshold: threshold);
        expect(vm.goal, threshold);
        for (var i = 0; i < streak; i++) {
          await right(vm);
        }
        await wrong(vm);
        expect(vm.success, success);
        expect(finishes().single.success, success);
      });
    }

    test('sınır dışı şart kırpılır: 0 → 1, 99 → 30', () {
      expect(make(threshold: 0).threshold, 1);
      expect(make(threshold: 99).threshold, 30);
      expect(make().threshold, GameThreshold.defaults[GameIds.older]!.defaultValue);
    });

    test('kartlar şarta yetmiyorsa hepsini bilmek yeter (8 kart → en çok 7 seri)', () async {
      final vm = make(threshold: 20);
      expect(vm.threshold, 20);
      expect(vm.goal, 7);
      for (var i = 0; i < 6; i++) {
        await right(vm);
      }
      expect(vm.success, isFalse);
      await right(vm);
      expect(vm.perfect, isTrue);
      expect(vm.success, isTrue);
      expect(finishes().single.success, isTrue);
    });
  });

  test('kusursuz oyun: kartlar bitince biter, finish bir kez ve başarılı; yeniden açınca son çift', () async {
    final vm = make();
    final seq = vm.sequence;
    for (var i = 0; i < seq.length - 1; i++) {
      expect(vm.finished, isFalse, reason: 'soru $i');
      await right(vm);
    }
    expect(vm.finished, isTrue);
    expect(vm.perfect, isTrue);
    expect(vm.streak, 7);
    expect(vm.best, 7);
    expect(vm.known.id, seq[6].id);
    expect(vm.challenger.id, seq[7].id);
    final f = finishes().single;
    expect(f.success, isTrue);
    expect(f.score, 7);
    expect(f.moves, 7);

    await vm.pick(vm.known);
    verifyNever(() => repo.finish(any(), any()));

    final again = make();
    await pumpEventQueue();
    expect(again.finished, isTrue);
    expect(again.perfect, isTrue);
    expect(again.finishedNow, isFalse);
    expect(again.streak, 7);
    expect(again.known.id, seq[6].id);
    expect(again.challenger.id, seq[7].id);
    expect(again.result?.awarded, 50);
    verifyNever(() => repo.finish(any(), any()));
  });

  test('en iyi seri günlerden bağımsız saklanır, geri okunur ve düşmez', () async {
    final vm = make();
    for (var i = 0; i < 3; i++) {
      await right(vm);
    }
    await wrong(vm);
    expect(store.readString(OlderViewModel.bestKey), '3');

    now = now.add(const Duration(days: 1));
    final next = make();
    expect(next.streak, 0);
    expect(next.best, 3);
    await right(next);
    expect(next.best, 3);
    await wrong(next);
    expect(store.readString(OlderViewModel.bestKey), '3');
    expect(make().best, 3);
  });

  test('yarıda kalan gün geri yüklenir: aynı çift ve seri, gönderim yok', () async {
    final vm = make();
    await right(vm);
    await right(vm);
    final again = make();
    expect(again.finished, isFalse);
    expect(again.streak, 2);
    expect(again.best, 2);
    expect(again.known.id, vm.known.id);
    expect(again.challenger.id, vm.challenger.id);
    await right(again);
    expect(again.streak, 3);
    verifyNever(() => repo.finish(any(), any()));
  });

  test('doğru seçimin gösteriminde kapanırsa gün bir sonraki çiftten açılır', () async {
    final vm = make(revealDelay: const Duration(milliseconds: 30));
    final next = vm.challenger;
    final picking = vm.pick(olderOf(vm));
    await pumpEventQueue();
    vm.dispose(); // uygulama kapandı

    final again = make();
    expect(again.streak, 1);
    expect(again.known.id, next.id);
    expect(again.revealing, isFalse);
    await picking;
  });

  test('yanlış seçimin gösteriminde kapanırsa: gün bitmiş açılır, sonuç aynı oturumla yeniden gönderilir', () async {
    final hang = Completer<ApiResult<GameScoreResult>>();
    when(() => repo.finish(any(), any())).thenAnswer((_) => hang.future);
    final vm = make(revealDelay: const Duration(milliseconds: 300));
    await right(vm);
    final a = vm.known;
    final b = vm.challenger;
    final picking = vm.pick(newerOf(vm));
    await pumpEventQueue();
    // "Bitti" hemen kaydedildi; sonuç gösterim beklenmeden gönderildi (yanıt gelmeden uygulama kapandı).
    expect(store.readJson(keyOf(now)), containsPair('over', true));
    expect(vm.revealing, isTrue);
    verify(() => repo.finish(GameIds.older, any())).called(1);
    vm.dispose();

    when(() => repo.finish(any(), any())).thenAnswer((_) async => const Success(GameScoreResult(awarded: 50)));
    final again = make();
    expect(again.finished, isTrue);
    expect(again.revealing, isFalse);
    expect(again.finishedNow, isFalse);
    expect(again.streak, 1);
    expect(again.known.id, a.id);
    expect(again.challenger.id, b.id);
    await pumpEventQueue();
    final f = finishes().single;
    expect(f.sessionId, 'older-2026-12-16');
    expect(f.score, 1);
    expect(again.result?.awarded, 50);

    // Yanıt kaydedildi: bir daha gönderilmez.
    make();
    await pumpEventQueue();
    verifyNever(() => repo.finish(any(), any()));

    hang.complete(const Success(GameScoreResult()));
    await picking;
  });

  test('ekran sonuç gösterilirken kapansa da sonuç bir kez gönderilir', () async {
    final vm = make(revealDelay: const Duration(milliseconds: 30));
    final picking = vm.pick(newerOf(vm));
    vm.dispose();
    await picking;
    final f = finishes().single;
    expect(f.sessionId, 'older-2026-12-16');
    expect(f.success, isFalse);
    expect(f.moves, 1);
  });

  test('ertesi gün (checkDay): yeni sıra, seri sıfır, dünün kaydı silinir, en iyi kalır', () async {
    final vm = make(landmarks: Landmarks.all);
    await right(vm);
    await right(vm);
    await wrong(vm);
    final yesterday = now;
    expect(vm.finished, isTrue);
    expect(finishes().single.sessionId, 'older-2026-12-16');

    vm.checkDay();
    expect(vm.finished, isTrue, reason: 'gün değişmedi');

    now = DateTime(2026, 12, 17, 0, 0, 5);
    var notified = 0;
    vm
      ..addListener(() => notified++)
      ..checkDay();
    await pumpEventQueue();
    expect(notified, greaterThan(0));
    expect(vm.day, '2026-12-17');
    expect(vm.finished, isFalse);
    expect(vm.finishedNow, isFalse);
    expect(vm.result, isNull);
    expect(vm.streak, 0);
    expect(vm.best, 2);
    expect(_ids(vm.sequence), _ids(OlderViewModel.dailyOrder(dayNumberOf(now), Landmarks.all)));
    expect(_ids(vm.sequence), isNot(_ids(OlderViewModel.dailyOrder(dayNumberOf(yesterday), Landmarks.all))));
    expect(store.readJson(keyOf(yesterday)), isNull);

    await wrong(vm);
    expect(finishes().single.sessionId, 'older-2026-12-17');
  });

  test('bozuk kayıt: kart sayısını aşan seri kusursuz bitmiş gün sayılır', () async {
    await store.writeJson(keyOf(now), {'v': 1, 'streak': 99});
    final vm = make();
    expect(vm.finished, isTrue);
    expect(vm.perfect, isTrue);
    expect(vm.streak, 7);
    expect(vm.challenger.id, vm.sequence.last.id);
    await pumpEventQueue();
  });
}
