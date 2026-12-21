import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_league.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/league/view_model/league_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/widgets/buan_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'buan_fixtures.dart';

void main() {
  late MockBuanRepository repo;

  setUpAll(() => registerFallbackValue(BuanLeagueScope.global));

  setUp(() {
    repo = MockBuanRepository();
    when(
      () => repo.leaderboard(
        scope: any(named: 'scope'),
        districtId: any(named: 'districtId'),
      ),
    ).thenAnswer((_) async => Success(league()));
  });

  test('podyum, liste ve KVKK kısaltılmış adlar', () async {
    final vm = LeagueViewModel(repo);
    await vm.load();
    expect(vm.podium.map((e) => e.rank), [1, 2, 3]);
    expect(vm.rest, hasLength(12));
    expect(vm.me?.rank, 14);
    expect(vm.me?.name, 'Ayşe Y.');
    expect(vm.entries.every((e) => RegExp(r'^\S+ \S\.$').hasMatch(e.name)), isTrue);
  });

  test('bölgeler: ilk 10 yükselme, son 3 düşme, arası güvenli', () async {
    final vm = LeagueViewModel(repo);
    await vm.load();
    expect(vm.zoneOf(4), LeagueZone.promotion);
    expect(vm.zoneOf(10), LeagueZone.promotion);
    expect(vm.zoneOf(11), LeagueZone.safe);
    expect(vm.zoneOf(13), LeagueZone.relegation);
    // Başlıklar: 4. (ilk liste satırı), 11. ve 13. sıranın üstünde.
    final headers = [
      for (var i = 0; i < vm.rest.length; i++)
        if (vm.zoneHeaderBefore(i) != null) vm.rest[i].rank,
    ];
    expect(headers, [4, 11, 13]);
    expect(vm.inPromotion, isFalse);
  });

  test('başka kademe izlenir; kendi kademesi ya da kapsam değişimi kendi ligine döndürür', () async {
    const tiers = [
      BuanLeagueTier(order: 1, name: 'Bronz'),
      BuanLeagueTier(order: 2, name: 'Gümüş', mine: true),
      BuanLeagueTier(order: 3, name: 'Altın'),
    ];
    BuanLeague at(int? tier) => league().copyWith(tiers: tiers, ownTier: 2, shownTier: tier ?? 2, me: tier == null ? league().me : null);
    when(
      () => repo.leaderboard(
        scope: any(named: 'scope'),
        districtId: any(named: 'districtId'),
        tier: any(named: 'tier'),
      ),
    ).thenAnswer((i) async => Success(at(i.namedArguments[#tier] as int?)));
    final vm = LeagueViewModel(repo);
    await vm.load();
    expect((vm.selectedTier, vm.watching, vm.showScopes, vm.tiers.length), (2, false, true, 3));
    await vm.setTier(3);
    verify(() => repo.leaderboard(scope: BuanLeagueScope.global, tier: 3)).called(1);
    expect((vm.selectedTier, vm.watching, vm.showScopes), (3, true, false));
    await vm.setTier(2);
    expect((vm.selectedTier, vm.watching, vm.showScopes), (2, false, true));
    await vm.setTier(1);
    await vm.setScope(BuanLeagueScope.friends);
    verify(() => repo.leaderboard(scope: BuanLeagueScope.friends)).called(1);
    expect(vm.tiers, isEmpty, reason: 'merdiven yalnız Genel sekmesinde');
  });

  test('Arkadaşlar: mock genel veri döndürünce istemci süzer ve yeniden sıralar', () async {
    final vm = LeagueViewModel(repo);
    await vm.load();
    await vm.setScope(BuanLeagueScope.friends);
    verify(() => repo.leaderboard(scope: BuanLeagueScope.friends)).called(1);
    expect(vm.entries.map((e) => e.rank), [1, 2, 3]);
    expect(vm.entries.where((e) => e.isMe), hasLength(1));
    expect(vm.me?.rank, 3);
    expect(vm.showZones, isFalse);
    expect(vm.zoneOf(1), isNull);
  });

  test('İlçe: kullanıcının ilçesiyle istenir; ilçe değişince yeniden yüklenir', () async {
    final vm = LeagueViewModel(repo);
    await vm.load();
    await vm.setScope(BuanLeagueScope.district);
    verify(() => repo.leaderboard(scope: BuanLeagueScope.district, districtId: 'dst-nilufer')).called(1);
    expect(vm.entries, hasLength(3));
    expect(vm.districtName, 'Nilüfer');
    await vm.setDistrict('dst-osmangazi');
    verify(() => repo.leaderboard(scope: BuanLeagueScope.district, districtId: 'dst-osmangazi')).called(1);
    expect(vm.entries, hasLength(12));
    expect(vm.me, isNull, reason: 'kullanıcı bu ilçede değil');
  });

  test('sunucu istenen kapsamı döndürürse süzme yapılmaz', () async {
    when(
      () => repo.leaderboard(
        scope: BuanLeagueScope.friends,
        districtId: any(named: 'districtId'),
      ),
    ).thenAnswer((_) async => Success(league(scope: BuanLeagueScope.friends)));
    final vm = LeagueViewModel(repo);
    await vm.load();
    await vm.setScope(BuanLeagueScope.friends);
    expect(vm.entries, hasLength(15));
  });

  test('canlıda lig ucu kapalı: sayfa kapanır (soon); kapsam yalnız sekmede değişir, yeniden istenmez', () async {
    when(
      () => repo.leaderboard(
        scope: any(named: 'scope'),
        districtId: any(named: 'districtId'),
      ),
    ).thenAnswer((_) async => const Failure(UnavailableException()));
    final vm = LeagueViewModel(repo);
    await vm.load();
    expect(vm.soon, isTrue);
    expect(vm.podium, isEmpty);
    expect(vm.me, isNull);
    var notified = 0;
    vm.addListener(() => notified++);
    await vm.setScope(BuanLeagueScope.friends);
    expect(vm.scope, BuanLeagueScope.friends);
    expect(notified, 1);
    verify(() => repo.leaderboard(scope: any(named: 'scope'), districtId: any(named: 'districtId'))).called(1);
    vm.dispose();
  });

  test('başka hata kapalı uç sayılmaz (hata ekranı, Tekrar dene)', () async {
    when(
      () => repo.leaderboard(
        scope: any(named: 'scope'),
        districtId: any(named: 'districtId'),
      ),
    ).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = LeagueViewModel(repo);
    await vm.load();
    expect(vm.soon, isFalse);
    vm.dispose();
  });

  group('canlı (buan/lig)', () {
    BuanLeagueEntry row(int rank, {BuanLeagueZone? zone, bool me = false}) =>
        BuanLeagueEntry(rank: rank, userId: 'sira-$rank', name: 'Kişi $rank.', points: 100 - rank, zone: zone, isMe: me);
    BuanLeague live({BuanLeagueJoin join = BuanLeagueJoin.joined}) => BuanLeague(
      tierName: 'Gümüş',
      promoteCount: 1,
      relegateCount: 1,
      seasonEndsAt: DateTime(2026, 12, 14),
      entries: [row(1, zone: BuanLeagueZone.promotion), row(2), row(3, me: join == BuanLeagueJoin.joined), row(4), row(5, zone: BuanLeagueZone.relegation)],
      me: join == BuanLeagueJoin.joined ? row(3, me: true) : null,
      districtId: 'NILUFER',
      join: join,
      districtBrowsable: false,
      serverZones: true,
    );

    test('bölgeler satırlardan (ilk 50 satır; listenin sonu düşme bölgesi değildir)', () async {
      when(() => repo.leaderboard(scope: any(named: 'scope'), districtId: any(named: 'districtId')))
          .thenAnswer((_) async => Success(live()));
      final vm = LeagueViewModel(repo);
      await vm.load();
      expect([for (var r = 1; r <= 5; r++) vm.zoneOf(r)],
          [LeagueZone.promotion, LeagueZone.safe, LeagueZone.safe, LeagueZone.safe, LeagueZone.relegation]);
      expect(vm.joined, isTrue);
      expect(vm.showScopes, isTrue);
    });

    test('katılmayan: kapsam sekmesi yok; katılınca Genel görünüm ve kişinin ilçesi', () async {
      when(() => repo.leaderboard(scope: any(named: 'scope'), districtId: any(named: 'districtId')))
          .thenAnswer((_) async => Success(live(join: BuanLeagueJoin.notJoined)));
      when(() => repo.joinLeague(districtId: 'NILUFER')).thenAnswer((_) async => Success(live()));
      final vm = LeagueViewModel(repo);
      await vm.load();
      expect((vm.joined, vm.showScopes, vm.me), (false, false, null));
      expect(await vm.join('NILUFER'), isNull);
      expect((vm.joined, vm.scope, vm.districtId, vm.me?.rank), (true, BuanLeagueScope.global, 'NILUFER', 3));
    });

    test('ilçe sınırı: hata döner, görünüm değişmez', () async {
      when(() => repo.leaderboard(scope: any(named: 'scope'), districtId: any(named: 'districtId')))
          .thenAnswer((_) async => Success(live()));
      when(() => repo.joinLeague(districtId: any(named: 'districtId')))
          .thenAnswer((_) async => const Failure(ValidationException(code: 'buan.ilce_degisim_siniri')));
      when(repo.leaveLeague).thenAnswer((_) async => Success(live(join: BuanLeagueJoin.notJoined)));
      final vm = LeagueViewModel(repo);
      await vm.load();
      expect((await vm.join('OSMANGAZI'))?.code, 'buan.ilce_degisim_siniri');
      expect((vm.joined, vm.districtId, vm.busy), (true, 'NILUFER', false));
      expect(await vm.leave(), isNull);
      expect(vm.joined, isFalse);
    });
  });

  test('kvkkShortName', () {
    expect(kvkkShortName('Ayşe Su Yılmaz'), 'Ayşe Y.');
    expect(kvkkShortName('Mert K.'), 'Mert K.');
    expect(kvkkShortName('Deniz'), 'Deniz');
    expect(initialsOf('ilker şahin'), 'İŞ');
  });
}
