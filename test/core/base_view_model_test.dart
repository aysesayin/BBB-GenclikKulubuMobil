import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/base/base_view_model.dart';
import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:flutter_test/flutter_test.dart';

/// Her [fetch] çağrısı elle tamamlanan bir istek açar.
class _Vm extends LoadableViewModel<int> {
  final calls = <Completer<ApiResult<int>>>[];

  @override
  Future<ApiResult<int>> fetch() {
    final c = Completer<ApiResult<int>>();
    calls.add(c);
    return c.future;
  }
}

void main() {
  anindaAcilis();

  test('ilk yükleme: önceki veri yok → ViewLoading(previous: null)', () async {
    final vm = _Vm();
    final f = vm.load();
    expect((vm.state as ViewLoading<int>).previous, isNull);
    vm.calls.single.complete(const Success(1));
    await f;
    expect((vm.state as ViewSuccess<int>).data, 1);
  });

  test('yenileme eski içeriği korur; yükleme sürerken yeniden çağrılınca da korunur (iskelet yanıp sönmez)', () async {
    final vm = _Vm();
    final first = vm.load();
    vm.calls[0].complete(const Success(1));
    await first;

    final second = vm.load();
    expect((vm.state as ViewLoading<int>).previous, 1);
    final third = vm.load();
    expect((vm.state as ViewLoading<int>).previous, 1);

    vm.calls[1].complete(const Success(2));
    vm.calls[2].complete(const Success(3));
    await Future.wait([second, third]);
    expect((vm.state as ViewSuccess<int>).data, 3);
  });

  test('ilk yükleme sürerken yeniden çağrılırsa önceki veri yine yok', () async {
    final vm = _Vm();
    final a = vm.load();
    final b = vm.load();
    expect((vm.state as ViewLoading<int>).previous, isNull);
    vm.calls[0].complete(const Success(1));
    vm.calls[1].complete(const Success(2));
    await Future.wait([a, b]);
  });

  test('hata önbelleği önceki veri sayılır; hata sonrası yükleme önbelleği gösterir', () async {
    final vm = _Vm();
    final a = vm.load();
    vm.calls[0].complete(const Failure(NetworkException(), cached: 7));
    await a;
    final b = vm.load();
    expect((vm.state as ViewLoading<int>).previous, 7);
    vm.calls[1].complete(const Failure(NetworkException()));
    await b;
    expect((vm.state as ViewError<int>).cached, isNull);
  });
}

/// Bellek kaydı tutan ekran: [key] ekran parametresi (ör. kayıt kimliği).
class _MemoVm extends _Vm {
  _MemoVm([this.key = '']);

  final Object key;

  @override
  Object? get memoKey => key;
}

class _EmptyAwareVm extends _MemoVm {
  @override
  bool isEmpty(int data) => data == 0;
}

void anindaAcilis() {
  group('anında açılış (bellek kaydı)', () {
    Future<_MemoVm> loaded(int value, [Object key = '']) async {
      final vm = _MemoVm(key);
      final f = vm.load();
      vm.calls.single.complete(Success(value));
      await f;
      return vm;
    }

    test('aynı ekran yeniden açılınca son veri istek sürerken hemen çizilir, taze yanıt yerini alır', () async {
      await loaded(1);
      final vm = _MemoVm();
      final f = vm.load();
      expect((vm.state as ViewSuccess<int>).data, 1);
      vm.calls.single.complete(const Success(2));
      await f;
      expect((vm.state as ViewSuccess<int>).data, 2);

      final again = _MemoVm()..load();
      expect((again.state as ViewSuccess<int>).data, 2);
    });

    test('kayıt tutmayan ekran ve başka parametre iskeletle açılır', () async {
      await loaded(1, 'etkinlik-1');
      final other = _MemoVm('etkinlik-2')..load();
      expect((other.state as ViewLoading<int>).previous, isNull);
      final plain = _Vm()..load();
      expect((plain.state as ViewLoading<int>).previous, isNull);
    });

    test('bağlantı yoksa eski veri çevrimdışı gösterilir; başka hata kaydı siler', () async {
      await loaded(1);
      final offline = _MemoVm();
      final a = offline.load();
      offline.calls.single.complete(const Failure(NetworkException()));
      await a;
      expect((offline.state as ViewError<int>).cached, 1);

      final gone = _MemoVm();
      final b = gone.load();
      gone.calls.single.complete(const Failure(ServerException(statusCode: 404)));
      await b;
      expect((gone.state as ViewError<int>).cached, isNull);
      final next = _MemoVm()..load();
      expect((next.state as ViewLoading<int>).previous, isNull);
    });

    test('boş yanıt kaydı siler', () async {
      final vm = _EmptyAwareVm();
      final a = vm.load();
      vm.calls.single.complete(const Success(5));
      await a;
      final b = vm.load();
      vm.calls[1].complete(const Success(0));
      await b;
      expect(vm.state, isA<ViewEmpty<int>>());
      final next = _EmptyAwareVm()..load();
      expect((next.state as ViewLoading<int>).previous, isNull);
    });

    test('clearMemo (oturum / dil değişti): kayıt silinir, önceden kurulan ekran artık yazmaz', () async {
      await loaded(1);
      final before = _MemoVm();
      LoadableViewModel.clearMemo();
      final f = before.load();
      expect((before.state as ViewLoading<int>).previous, isNull);
      before.calls.single.complete(const Success(9));
      await f;
      final after = _MemoVm()..load();
      expect((after.state as ViewLoading<int>).previous, isNull);
    });

    test('en çok memoLimit ekran tutulur; en eski kullanılan önce silinir', () async {
      for (var i = 0; i <= LoadableViewModel.memoLimit; i++) {
        await loaded(i, 'k$i');
      }
      expect((_MemoVm('k0')..load()).state, isA<ViewLoading<int>>());
      expect(((_MemoVm('k1')..load()).state as ViewSuccess<int>).data, 1);
    });
  });
}
