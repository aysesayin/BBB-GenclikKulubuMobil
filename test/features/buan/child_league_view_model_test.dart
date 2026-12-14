import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_league.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/league/view_model/child_league_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'buan_fixtures.dart';

void main() {
  late MockBuanRepository repo;

  const deniz = BuanChildLeague(childId: 'c1', name: 'Deniz', hasAccount: true);
  const ece = BuanChildLeague(childId: 'c2', name: 'Ece', hasAccount: true, joined: true, districtId: 'NILUFER');

  setUp(() {
    repo = MockBuanRepository();
    when(repo.childLeagues).thenAnswer((_) async => const Success([deniz, ece]));
  });

  test('çocuklar yüklenir; liste boşsa bölüm gizli', () async {
    final vm = ChildLeagueViewModel(repo);
    expect(vm.visible, isFalse);
    await vm.load();
    expect(vm.visible, isTrue);
    expect(vm.children.map((c) => c.childId), ['c1', 'c2']);

    when(repo.childLeagues).thenAnswer((_) async => const Success(<BuanChildLeague>[]));
    await vm.load();
    expect(vm.visible, isFalse);
  });

  test('okunamazsa (misafir 401, uç yok) bölüm gizli kalır; sonraki hata son listeyi silmez', () async {
    when(repo.childLeagues).thenAnswer((_) async => const Failure(UnauthorizedException()));
    final vm = ChildLeagueViewModel(repo);
    await vm.load();
    expect(vm.visible, isFalse);

    when(repo.childLeagues).thenAnswer((_) async => const Success([deniz]));
    await vm.load();
    when(repo.childLeagues).thenAnswer((_) async => const Failure(NetworkException()));
    await vm.load();
    expect(vm.children, [deniz]);
  });

  test('lige al: yanıt çocuğun satırını günceller; işlem sürerken kilitli', () async {
    when(() => repo.joinChildLeague('c1', districtId: 'OSMANGAZI')).thenAnswer(
      (_) async => const Success(BuanChildLeague(childId: 'c1', name: 'Deniz', hasAccount: true, joined: true, districtId: 'OSMANGAZI')),
    );
    final vm = ChildLeagueViewModel(repo);
    await vm.load();
    final f = vm.join('c1', 'OSMANGAZI');
    expect(vm.busyId, 'c1');
    expect(await vm.leave('c2'), isNull, reason: 'aynı anda ikinci işlem yapılmaz');
    expect(await f, isNull);
    expect(vm.busyId, isNull);
    expect(vm.children.first.joined, isTrue);
    expect(vm.children.first.districtId, 'OSMANGAZI');
    verifyNever(() => repo.leaveChildLeague(any()));
  });

  test('ligden çıkar; hata kodu döner ve liste değişmez', () async {
    when(() => repo.leaveChildLeague('c2')).thenAnswer(
      (_) async => const Failure(ValidationException(code: 'buan.ilce_degisim_siniri')),
    );
    final vm = ChildLeagueViewModel(repo);
    await vm.load();
    final e = await vm.leave('c2');
    expect(e?.code, 'buan.ilce_degisim_siniri');
    expect(vm.children.last.joined, isTrue);
  });
}
