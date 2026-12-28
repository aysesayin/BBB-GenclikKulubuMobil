import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_league.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_transaction.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_wallet.dart';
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
    when(() => repo.points(page: any(named: 'page'))).thenAnswer((_) async => const Failure(UnavailableException()));
  });

  test('toplam puan ortak bakiyeden; sıralama haftalık puanda kalır', () async {
    when(repo.loadGiftBalance).thenAnswer((_) async {
      repo.balanceNotifier.value = 12450;
      return const Success(12450);
    });
    final vm = LeagueViewModel(repo);
    await vm.load();
    expect((vm.total, vm.me?.points), (12450, 5600));
    verifyNever(() => repo.points(page: any(named: 'page')));
    // Kapsam değişince yeniden istenmez, aşağı çekince istenir; bakiye başka ekranda değişirse ekran da güncellenir.
    await vm.setScope(BuanLeagueScope.district);
    verify(repo.loadGiftBalance).called(1);
    await vm.refresh();
    verify(repo.loadGiftBalance).called(1);
    var notified = 0;
    vm.addListener(() => notified++);
    repo.balanceNotifier.value = 11000;
    expect((vm.total, notified), (11000, 1));
    vm.dispose();
    repo.balanceNotifier.value = 10000;
    expect(notified, 1);
  });

  test('bakiye okunamazsa toplam BU\'AN ekranındaki gibi kazanılan toplamdan; o da yoksa yazılmaz', () async {
    final none = LeagueViewModel(repo);
    await none.load();
    expect(none.total, isNull);
    when(() => repo.points(page: any(named: 'page'))).thenAnswer((_) async => const Success(PointsPage(earned: 1250)));
    final vm = LeagueViewModel(repo);
    await vm.load();
    expect(vm.total, 1250);
  });

  test('özet (buan/ozetim) tek kaynak: cüzdan açıksa harcanabilir, kapalıysa toplam kazanılan; eski yol istenmez', () async {
    when(repo.summary).thenAnswer((_) async {
      repo.balanceNotifier.value = 900;
      return const Success(BuanSummary(spendable: 900, totalEarned: 2000));
    });
    final open = LeagueViewModel(repo);
    await open.load();
    expect(open.total, 900);
    open.dispose();

    repo.balanceNotifier.value = null;
    when(repo.summary).thenAnswer((_) async => const Success(BuanSummary(totalEarned: 2000, wallet: BuanWalletState.notLinked)));
    final closed = LeagueViewModel(repo);
    await closed.load();
    expect(closed.total, 2000);
    verifyNever(repo.loadGiftBalance);
    verifyNever(() => repo.points(page: any(named: 'page')));
  });

  test('sıralama ve KVKK kısaltılmış adlar', () async {
    final vm = LeagueViewModel(repo);
    await vm.load();
    expect(vm.entries.map((e) => e.rank), [for (var i = 1; i <= 15; i++) i]);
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
    // Sınır çizgileri: 10. sıranın altında yükselme, 13. sıranın üstünde düşme.
    final all = [for (var i = 0; i < vm.entries.length; i++) i];
    expect([for (final i in all.where(vm.promotionEndsAt)) vm.entries[i].rank], [10]);
    expect([for (final i in all.where(vm.relegationStartsAt)) vm.entries[i].rank], [13]);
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
    await vm.setScope(BuanLeagueScope.district);
    verify(() => repo.leaderboard(scope: BuanLeagueScope.district, districtId: 'dst-nilufer')).called(1);
    expect((vm.tiers.length, vm.selectedTier, vm.watching), (3, 2, false), reason: 'merdiven İlçe sekmesinde de durur');
    await vm.setTier(3);
    expect((vm.scope, vm.watching), (BuanLeagueScope.global, true), reason: 'başka lig Genel sıralamada açılır');
  });

  test('başka lig yüklenirken ve yüklenemezken merdiven yerinde kalır, kendi ligine dönülür', () async {
    final own = league().copyWith(
      tiers: const [
        BuanLeagueTier(order: 1, name: 'Bronz'),
        BuanLeagueTier(order: 2, name: 'Gümüş', mine: true),
      ],
      ownTier: 2,
      shownTier: 2,
    );
    when(
      () => repo.leaderboard(
        scope: any(named: 'scope'),
        districtId: any(named: 'districtId'),
        tier: any(named: 'tier'),
      ),
    ).thenAnswer((i) async => i.namedArguments[#tier] == null ? Success(own) : const Failure(NetworkException()));
    final vm = LeagueViewModel(repo);
    await vm.load();
    final pending = vm.setTier(1);
    expect((vm.state.isLoading, vm.tiers.length, vm.selectedTier, vm.showScopes), (true, 2, 1, false));
    await pending;
    expect((vm.state is ViewError, vm.tiers.length, vm.selectedTier), (true, 2, 1));
    await vm.setTier(2);
    expect((vm.state is ViewSuccess, vm.selectedTier, vm.showScopes), (true, 2, true));
  });

  test('en üst ligde yükselme yok, düşme bölgesi yine çizilir', () async {
    when(
      () => repo.leaderboard(
        scope: any(named: 'scope'),
        districtId: any(named: 'districtId'),
        tier: any(named: 'tier'),
      ),
    ).thenAnswer((_) async => Success(league().copyWith(promoteCount: 0, promoteTo: null)));
    final vm = LeagueViewModel(repo);
    await vm.load();
    expect((vm.zoneOf(1), vm.zoneOf(12), vm.zoneOf(13)), (LeagueZone.safe, LeagueZone.safe, LeagueZone.relegation));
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

  test('durum kartı: İlçe açıkken ve başka lig izlenirken kişinin Genel sırası durur', () async {
    final vm = LeagueViewModel(repo);
    await vm.load();
    expect((vm.standing?.me?.rank, vm.me?.rank), (14, 14));
    await vm.setScope(BuanLeagueScope.district);
    expect((vm.standing?.me?.rank, vm.me?.rank), (14, 3), reason: 'liste ilçe sırası, kart Genel sıra');
    expect(vm.entries.any((e) => vm.promotionEndsAt(e.rank - 1)), isFalse, reason: 'ilçe sıralamasında lig sınırı yok');
  });

  test('kapsam değişirken önceki sıralama ekranda kalır (soluk)', () async {
    final vm = LeagueViewModel(repo);
    await vm.load();
    final pending = vm.setScope(BuanLeagueScope.district);
    expect((vm.switching, vm.entries.length, vm.zoneOf(1)), (true, 15, LeagueZone.promotion));
    await pending;
    expect((vm.switching, vm.entries.length), (false, 3));
    final refresh = vm.refresh();
    expect(vm.switching, isFalse, reason: 'yenileme soluklaştırmaz');
    await refresh;
  });

  test('sunucu istenen kapsamı döndürürse süzme yapılmaz', () async {
    when(
      () => repo.leaderboard(
        scope: BuanLeagueScope.district,
        districtId: any(named: 'districtId'),
      ),
    ).thenAnswer((_) async => Success(league(scope: BuanLeagueScope.district)));
    final vm = LeagueViewModel(repo);
    await vm.load();
    await vm.setScope(BuanLeagueScope.district);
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
    expect(vm.entries, isEmpty);
    expect(vm.me, isNull);
    var notified = 0;
    vm.addListener(() => notified++);
    await vm.setScope(BuanLeagueScope.district);
    expect(vm.scope, BuanLeagueScope.district);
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
