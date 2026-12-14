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
