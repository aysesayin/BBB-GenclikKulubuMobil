import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/watch_video.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_tasks_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/buan_task_events.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/watch/view_model/watch_earn_view_model.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements WatchEarnRepository {}

void main() {
  late _Repo repo;
  late WatchEarnViewModel vm;
  const video = WatchVideo(id: 'v1', youtubeId: 'yt', title: 'T', durationSec: 100, reward: 1000, watchedSec: 10);

  setUp(() {
    repo = _Repo();
    vm = WatchEarnViewModel(repo, heartbeatInterval: const Duration(milliseconds: 20));
    when(() => repo.current()).thenAnswer((_) async => const Success(video));
    when(
      () => repo.heartbeat(
        any(),
        positionSec: any(named: 'positionSec'),
        watchedSec: any(named: 'watchedSec'),
      ),
    ).thenAnswer((_) async => const Success(null));
    when(
      () => repo.complete(any(), watchedSec: any(named: 'watchedSec')),
    ).thenAnswer((_) async => const Success(VideoCompleteResult(awarded: 1000)));
  });

  tearDown(() => vm.dispose());

  /// Sahte saatle: heartbeat zamanlayıcısı, tamamlama beklemesi ve VM'nin "şimdi"si aynı sahte zamandan ilerler
  /// ([FakeAsync.elapse]); tam takım yükünde gerçek gecikme sırayı bozmaz. [now] sunucunun en erken anını kurmak için.
  void fake(void Function(FakeAsync async, WatchEarnViewModel vm, DateTime Function() now) body) => fakeAsync((async) {
    final start = DateTime(2026, 12, 22, 12);
    DateTime now() => start.add(async.elapsed);
    final v = WatchEarnViewModel(repo, heartbeatInterval: const Duration(milliseconds: 20), now: now);
    unawaited(v.load());
    async.flushMicrotasks();
    body(async, v, now);
    v.dispose();
    async.flushMicrotasks();
  });

  /// [watchTo]'nun sahte saatli biçimi.
  void watchFake(FakeAsync async, WatchEarnViewModel v, double end, {double from = 11}) {
    for (var s = from; s <= end; s += 1.5) {
      v.onPosition(s);
    }
    async.flushMicrotasks();
  }

  test('kaldığı yerden başlar', () async {
    await vm.load();
    expect(vm.watchedSec, 10);
    expect(vm.progress, closeTo(.1, 1e-9));
  });

  test('yalnız oynatılırken sayılır; ileri sarma geri döndürülür', () async {
    await vm.load();
    expect(vm.onPosition(11), isNull);
    expect(vm.watchedSec, 10, reason: 'duraklatılmışken artmaz');

    vm.setPlaying(true);
    expect(vm.onPosition(11.5), isNull);
    expect(vm.watchedSec, 11.5);
    expect(vm.onPosition(60), 11.5, reason: 'ileri sarma → son izlenen konuma dön');
    expect(vm.watchedSec, 11.5);
  });

  test('arka planda süre sayılmaz', () async {
    await vm.load();
    vm.setPlaying(true);
    vm.setForeground(false);
    expect(vm.playing, isFalse);
    vm.onPosition(11);
    expect(vm.watchedSec, 10);
  });

  test('görev kodu depoya gider; oynatma başlar başlamaz heartbeat (canlıda izleme oturumu o an açılır)', () async {
    final byTask = WatchEarnViewModel(repo, taskId: 'izle-1', heartbeatInterval: const Duration(hours: 1));
    addTearDown(byTask.dispose);
    when(() => repo.current(taskId: 'izle-1')).thenAnswer((_) async => const Success(video));
    await byTask.load();
    verify(() => repo.current(taskId: 'izle-1')).called(1);
    byTask.setPlaying(true);
    await Future<void>.delayed(Duration.zero);
    verify(() => repo.heartbeat('v1', positionSec: any(named: 'positionSec'), watchedSec: any(named: 'watchedSec'))).called(1);
    byTask.setPlaying(false);
  });

  test('oturum açılamazsa (günlük sınır) bir kez bildirilir; ağ hatası bildirilmez', () async {
    when(
      () => repo.heartbeat(any(), positionSec: any(named: 'positionSec'), watchedSec: any(named: 'watchedSec')),
    ).thenAnswer((_) async => const Failure(NetworkException()));
    await vm.load();
    await vm.heartbeat();
    expect(vm.error, isNull);

    when(
      () => repo.heartbeat(any(), positionSec: any(named: 'positionSec'), watchedSec: any(named: 'watchedSec')),
    ).thenAnswer((_) async => const Failure(RateLimitException(code: 'buan.izleme_siniri')));
    await vm.heartbeat();
    expect(vm.error, isA<RateLimitException>());
    vm.clearError();
    await vm.heartbeat();
    expect(vm.error, isNull, reason: 'aynı ekranda bir kez');
  });

  test('izleme_erken iki kez üst üste: tek bekleyip yeniden denemeden sonra hata; sonraki heartbeat\'te yeniden denenir', () {
    when(
      () => repo.complete(any(), watchedSec: any(named: 'watchedSec')),
    ).thenAnswer((_) async => const Failure(ValidationException(code: 'buan.izleme_erken')));
    fake((async, vm, _) {
      vm.setPlaying(true);
      watchFake(async, vm, 92);
      verify(() => repo.complete('v1', watchedSec: any(named: 'watchedSec'))).called(1);
      // Kalan süre bilinmiyor: hemen (0 ms) bir kez yeniden denenir; ilk periyodik heartbeat (20 ms) daha gelmedi.
      async.elapse(const Duration(milliseconds: 10));
      verify(() => repo.complete('v1', watchedSec: any(named: 'watchedSec'))).called(1);
      expect(vm.error, isA<ValidationException>());
      expect(vm.done, isFalse);
      when(
        () => repo.complete(any(), watchedSec: any(named: 'watchedSec')),
      ).thenAnswer((_) async => const Success(VideoCompleteResult(awarded: 1000)));
      // Periyodik heartbeat (20 ms) tamamlamayı yeniden dener.
      async.elapse(const Duration(milliseconds: 10));
      verify(() => repo.complete('v1', watchedSec: any(named: 'watchedSec'))).called(1);
      expect(vm.done, isTrue);
    });
  });

  test('heartbeat periyodik gönderilir', () {
    fake((async, vm, _) {
      vm.setPlaying(true);
      vm.onPosition(11);
      async.elapse(const Duration(milliseconds: 70));
      verify(() => repo.heartbeat('v1', positionSec: 11, watchedSec: 11)).called(3); // 20, 40, 60 ms
      vm.setPlaying(false);
    });
  });

  test('%90 → complete, ödül sunucudan', () async {
    final events = BuanTaskEvents.changes.value;
    await vm.load();
    vm.setPlaying(true);
    for (var s = 11.0; s <= 92; s += 1.5) {
      vm.onPosition(s);
    }
    await Future<void>.delayed(Duration.zero);
    expect(vm.thresholdReached, isTrue);
    expect(vm.done, isTrue);
    expect(vm.completion!.awarded, 1000);
    expect(vm.playing, isFalse);
    verify(() => repo.complete('v1', watchedSec: any(named: 'watchedSec'))).called(1);
    expect(BuanTaskEvents.changes.value, events + 1, reason: 'liste ve bakiye yenilenir');
  });

  test('complete hatası heartbeat ile yeniden denenir', () async {
    when(() => repo.complete(any(), watchedSec: any(named: 'watchedSec'))).thenAnswer((_) async => const Failure(NetworkException()));
    await vm.load();
    vm.setPlaying(true);
    for (var s = 11.0; s <= 92; s += 1.5) {
      vm.onPosition(s);
    }
    await Future<void>.delayed(Duration.zero);
    expect(vm.error, isA<NetworkException>());
    expect(vm.done, isFalse);

    when(
      () => repo.complete(any(), watchedSec: any(named: 'watchedSec')),
    ).thenAnswer((_) async => const Success(VideoCompleteResult(awarded: 1000)));
    await vm.heartbeat();
    expect(vm.done, isTrue);
  });

  test('kesin ret (422) heartbeat ile yeniden gönderilmez', () async {
    when(
      () => repo.complete(any(), watchedSec: any(named: 'watchedSec')),
    ).thenAnswer((_) async => const Failure(ValidationException(code: 'buan.donem_hakki_doldu')));
    await vm.load();
    vm.setPlaying(true);
    for (var s = 11.0; s <= 92; s += 1.5) {
      vm.onPosition(s);
    }
    await Future<void>.delayed(Duration.zero);
    expect(vm.error, isA<ValidationException>());
    clearInteractions(repo);

    await vm.heartbeat();
    await vm.heartbeat();
    verifyNever(() => repo.complete(any(), watchedSec: any(named: 'watchedSec')));
    verifyNever(() => repo.heartbeat(any(), positionSec: any(named: 'positionSec'), watchedSec: any(named: 'watchedSec')));
    vm.setPlaying(false);
  });

  test('daha önce tamamlanmış video sayılmaz', () async {
    when(() => repo.current()).thenAnswer(
      (_) async => const Success(WatchVideo(id: 'v1', youtubeId: 'yt', title: 'T', durationSec: 100, reward: 1000, completed: true)),
    );
    await vm.load();
    expect(vm.done, isTrue);
    expect(vm.progress, 1);
    vm.setPlaying(true);
    expect(vm.playing, isFalse);
    expect(vm.onPosition(5), isNull);
    verifyNever(() => repo.complete(any(), watchedSec: any(named: 'watchedSec')));
  });
  void heartbeatReturns(WatchSession? session) => when(
    () => repo.heartbeat(any(), positionSec: any(named: 'positionSec'), watchedSec: any(named: 'watchedSec')),
  ).thenAnswer((_) async => Success(session));

  Future<void> watchTo(double end, {double from = 11}) async {
    for (var s = from; s <= end; s += 1.5) {
      vm.onPosition(s);
    }
    await Future<void>.delayed(Duration.zero);
  }

  test('oturumun gerekenSaniye\'si eşiktir (görev yüzdesi yalnız yedek); gösterilen oran da ondan', () async {
    heartbeatReturns(const WatchSession(requiredSec: 60));
    await vm.load();
    expect(vm.completeRatio, .9);
    vm.setPlaying(true);
    await Future<void>.delayed(Duration.zero);
    expect(vm.session?.requiredSec, 60);
    expect(vm.completeRatio, closeTo(.6, 1e-9));
    await watchTo(59);
    expect(vm.thresholdReached, isFalse);
    await watchTo(62, from: 59.5);
    expect(vm.thresholdReached, isTrue);
    expect(vm.done, isTrue);
  });

  test('en erken an gelmeden tamamlanmaz: geri sayım (completesAt), an gelince tek istek', () {
    fake((async, vm, now) {
      final earliest = now().add(const Duration(milliseconds: 120));
      heartbeatReturns(WatchSession(requiredSec: 90, earliestCompleteAt: earliest));
      vm.setPlaying(true);
      async.flushMicrotasks();
      watchFake(async, vm, 92);
      expect(vm.thresholdReached, isTrue);
      expect(vm.completesAt, earliest);
      expect(vm.done, isFalse);
      verifyNever(() => repo.complete(any(), watchedSec: any(named: 'watchedSec')));
      vm.onPosition(92.5);
      async.elapse(const Duration(milliseconds: 119));
      verifyNever(() => repo.complete(any(), watchedSec: any(named: 'watchedSec')));
      async.elapse(const Duration(milliseconds: 131));
      verify(() => repo.complete('v1', watchedSec: any(named: 'watchedSec'))).called(1);
      expect(vm.done, isTrue);
      expect(vm.completesAt, isNull);
    });
  });

  test('izleme_erken: kalan süre beklenip bir kez yeniden denenir, hata gösterilmez', () {
    var calls = 0;
    when(() => repo.complete(any(), watchedSec: any(named: 'watchedSec'))).thenAnswer(
      (_) async => ++calls == 1
          ? const Failure(ValidationException(code: 'buan.izleme_erken', extras: {'kalanSaniye': 0}))
          : const Success(VideoCompleteResult(awarded: 1000)),
    );
    fake((async, vm, _) {
      vm.setPlaying(true);
      watchFake(async, vm, 92);
      expect(vm.error, isNull);
      expect(calls, 1);
      async.elapse(const Duration(milliseconds: 10));
      expect(calls, 2);
      expect(vm.done, isTrue);
      expect(vm.error, isNull);
    });
  });

  test('onaya düşen izleme: bitti ama kazanılmış sayılmaz (pending), liste yine yenilenir', () async {
    when(
      () => repo.complete(any(), watchedSec: any(named: 'watchedSec')),
    ).thenAnswer((_) async => const Success(VideoCompleteResult(awarded: 0, pending: true)));
    final events = BuanTaskEvents.changes.value;
    await vm.load();
    vm.setPlaying(true);
    await watchTo(92);
    expect(vm.done, isTrue);
    expect(vm.pendingApproval, isTrue);
    expect(vm.completion!.awarded, 0);
    expect(BuanTaskEvents.changes.value, events + 1);
  });

  test('daha önce onaya düşmüş video: bitti, onay bekliyor', () async {
    when(() => repo.current()).thenAnswer(
      (_) async => const Success(
        WatchVideo(id: 'v1', youtubeId: 'yt', title: 'T', durationSec: 100, reward: 1000, completed: true, pendingApproval: true),
      ),
    );
    await vm.load();
    expect((vm.done, vm.pendingApproval), (true, true));
  });

  test('yaş kilidi: süre sayılmaz, oturum açılmaz, tamamlanmaz', () async {
    when(() => repo.current()).thenAnswer(
      (_) async => const Success(
        WatchVideo(id: 'v1', youtubeId: 'yt', title: 'T', durationSec: 100, reward: 1000, lock: BuanTaskLock.age, minAge: 18),
      ),
    );
    await vm.load();
    expect(vm.ageLocked, isTrue);
    vm.setPlaying(true);
    await watchTo(95);
    expect(vm.watchedSec, 0);
    await vm.complete();
    verifyNever(() => repo.heartbeat(any(), positionSec: any(named: 'positionSec'), watchedSec: any(named: 'watchedSec')));
    verifyNever(() => repo.complete(any(), watchedSec: any(named: 'watchedSec')));
    vm.setPlaying(false);
  });

  test('yaş kilidi: video serbestçe izlenir, ileri sarma koruması yok (başa sarmaz)', () async {
    when(() => repo.current()).thenAnswer(
      (_) async => const Success(
        WatchVideo(id: 'v1', youtubeId: 'yt', title: 'T', durationSec: 100, reward: 1000, lock: BuanTaskLock.age, minAge: 18),
      ),
    );
    await vm.load();
    vm.setPlaying(true);
    expect(vm.onPosition(2.5), isNull);
    expect(vm.onPosition(5), isNull, reason: 'oynatıcı 0\'a sarılmaz');
    expect(vm.onPosition(60), isNull);
    expect(vm.positionSec, 60);
    expect(vm.watchedSec, 0, reason: 'süre sayılmaz');
    vm.setPlaying(false);
  });

  group('sunucu oturumu reddetti (izleme_gecersiz / izleme_suresi_doldu)', () {
    for (final code in ['buan.izleme_gecersiz', 'buan.izleme_suresi_doldu']) {
      test('$code: hata gösterilmez; heartbeat yeni oturum açar, tamamlama yeni en erken ana kurulur', () {
        var completes = 0;
        when(() => repo.complete(any(), watchedSec: any(named: 'watchedSec'))).thenAnswer(
          (_) async => ++completes == 1 ? Failure(ValidationException(code: code)) : const Success(VideoCompleteResult(awarded: 1000)),
        );
        fake((async, vm, now) {
          // Servis açık oturumu yeniden kullanır: ilk oturum, reddedildikten sonra açılan yeni oturum (en erken anı ileride).
          WatchSession? second;
          when(
            () => repo.heartbeat(any(), positionSec: any(named: 'positionSec'), watchedSec: any(named: 'watchedSec')),
          ).thenAnswer(
            (_) async => Success(
              completes == 0
                  ? const WatchSession(requiredSec: 60)
                  : (second ??= WatchSession(requiredSec: 60, earliestCompleteAt: now().add(const Duration(milliseconds: 80)))),
            ),
          );
          vm.setPlaying(true);
          async.flushMicrotasks();
          watchFake(async, vm, 62);
          expect(completes, 1);
          expect(vm.error, isNull);
          expect(second, isNotNull, reason: 'heartbeat yeni oturum açtı');
          expect(vm.session, same(second));
          expect(vm.completesAt, second!.earliestCompleteAt, reason: 'yeni oturumun en erken anı bekleniyor');
          expect(vm.done, isFalse);
          async.elapse(const Duration(milliseconds: 79));
          expect(completes, 1, reason: 'en erken andan önce gitmez');
          async.elapse(const Duration(milliseconds: 71));
          expect(completes, 2);
          expect(vm.done, isTrue);
          expect(vm.error, isNull);
          vm.setPlaying(false);
        });
      });
    }

    test('yeni oturum açılırken oynatıcının konumu tamamlamayı tetiklemez; tamamlama yeni en erken ana kurulur', () {
      var completes = 0;
      when(() => repo.complete(any(), watchedSec: any(named: 'watchedSec'))).thenAnswer(
        (_) async => ++completes == 1
            ? const Failure(ValidationException(code: 'buan.izleme_gecersiz'))
            : const Success(VideoCompleteResult(awarded: 1000)),
      );
      fake((async, vm, now) {
        // Yenileme heartbeat'i yavaş: yanıt gelene dek video oynamayı sürdürür. (Sahte bölgede kurulur: tamamlanınca
        // dinleyicisi sahte mikro görevle çalışır.)
        final renewal = Completer<ApiResult<WatchSession?>>();
        when(
          () => repo.heartbeat(any(), positionSec: any(named: 'positionSec'), watchedSec: any(named: 'watchedSec')),
        ).thenAnswer((_) => completes == 0 ? Future.value(const Success(WatchSession(requiredSec: 60))) : renewal.future);
        vm.setPlaying(true);
        async.flushMicrotasks();
        watchFake(async, vm, 62);
        expect(completes, 1);

        for (final s in [63.0, 64.5, 66.0]) {
          vm.onPosition(s);
          async.flushMicrotasks();
        }
        unawaited(vm.complete());
        async.flushMicrotasks();
        expect(completes, 1, reason: 'yenileme sürerken tamamlama gitmez (yeni token izleme_erken alırdı)');
        expect(vm.done, isFalse);

        final second = WatchSession(requiredSec: 60, earliestCompleteAt: now().add(const Duration(milliseconds: 80)));
        renewal.complete(Success(second));
        async.elapse(const Duration(milliseconds: 10));
        expect(vm.session, same(second));
        expect(vm.completesAt, second.earliestCompleteAt, reason: 'yeni oturumun en erken anı bekleniyor');
        expect(completes, 1);
        async.elapse(const Duration(milliseconds: 150));
        expect(completes, 2);
        expect(vm.done, isTrue);
        expect(vm.error, isNull);
        vm.setPlaying(false);
      });
    });

    test('yeni oturum da reddedilirse döngü yok: hata bir kez gösterilir', () {
      var completes = 0;
      when(() => repo.complete(any(), watchedSec: any(named: 'watchedSec'))).thenAnswer((_) async {
        completes++;
        return const Failure(ValidationException(code: 'buan.izleme_gecersiz'));
      });
      heartbeatReturns(const WatchSession(requiredSec: 60));
      fake((async, vm, _) {
        vm.setPlaying(true);
        async.flushMicrotasks();
        watchFake(async, vm, 62);
        async.elapse(const Duration(milliseconds: 10));
        expect(completes, 2);
        expect(vm.error, isA<ValidationException>());
        unawaited(vm.heartbeat());
        async.flushMicrotasks();
        expect(completes, 2, reason: 'kesin ret yeniden gönderilmez');
        vm.setPlaying(false);
      });
    });
  });

  test('canlıda izleme görevi yok → unavailable (sayfa açık durmaz); ağ hatası değil', () async {
    when(() => repo.current()).thenAnswer((_) async => const Failure(UnavailableException()));
    await vm.load();
    expect(vm.unavailable, isTrue);
    expect(vm.state, isA<ViewError<WatchVideo>>());

    when(() => repo.current()).thenAnswer((_) async => const Failure(NetworkException()));
    await vm.load();
    expect(vm.unavailable, isFalse);
  });
}
