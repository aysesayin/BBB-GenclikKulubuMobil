import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/base/base_view_model.dart';
import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_feed.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/home_items.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/home_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/home/home_links.dart';
import 'package:bbb_genclik_kulubu_app/features/home/view_model/home_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockHomeRepository extends Mock implements HomeRepository {}

const _feed = HomeFeed(
  user: HomeUser(firstName: 'Ayşe', lastName: 'Su'),
  wallet: HomeWallet(balance: 12450, streak: 7),
  unreadCount: 3,
  stories: [HomeStory(id: 'sto-konser', label: 'Konser')],
  shortcuts: [
    HomeShortcut(
      id: 'sc',
      label: 'Harita',
      icon: 'map',
      link: AppLink(type: 'map'),
    ),
  ],
  league: HomeLeague(tier: 'Gümüş', rank: 14),
);

void main() {
  late _MockHomeRepository repo;

  setUpAll(() => registerFallbackValue(_feed));

  setUp(() {
    repo = _MockHomeRepository();
    when(() => repo.lateSections(any())).thenReturn(const {});
  });

  group('geç gelen bölümler', () {
    // Bellek kaydı testler arasında taşınmasın.
    setUp(LoadableViewModel.clearMemo);

    final bare = _feed.copyWith(stories: const [], league: null);
    const stories = [HomeStory(id: 'firsatlar', label: 'Fırsatlar')];
    late Completer<HomeFeed> late1;

    void answer(HomeFeed feed, Map<HomeSection, Future<HomeFeed>> late) {
      when(() => repo.fetchHome()).thenAnswer((_) async => Success(feed));
      when(() => repo.lateSections(any())).thenReturn(late);
    }

    setUp(() => late1 = Completer<HomeFeed>());

    test('sayfa hemen açılır, hikâyeler gelince yerine konur', () async {
      answer(bare, {HomeSection.stories: late1.future});
      final vm = HomeViewModel(repo);
      await vm.load();
      expect(vm.state, isA<ViewSuccess<HomeFeed>>());
      expect(vm.state.dataOrNull?.stories, isEmpty);
      expect(vm.pending, {HomeSection.stories});

      late1.complete(const HomeFeed(stories: stories));
      await pumpEventQueue();
      expect(vm.state.dataOrNull, bare.copyWith(stories: stories));
      expect(vm.pending, isEmpty);
    });

    test('yenilemede geç kalan bölüm gelene dek eski hâliyle kalır; öncekinin geç yanıtı yazılmaz', () async {
      answer(bare, {HomeSection.league: late1.future});
      final vm = HomeViewModel(repo);
      when(() => repo.fetchHome()).thenAnswer((_) async => Success(bare.copyWith(stories: stories)));
      await vm.load();

      final late2 = Completer<HomeFeed>();
      answer(bare.copyWith(unreadCount: 9), {HomeSection.stories: late2.future});
      await vm.refresh();
      expect(vm.state.dataOrNull?.unreadCount, 9);
      expect(vm.state.dataOrNull?.stories, stories);

      late1.complete(const HomeFeed(league: HomeLeague(tier: 'Gümüş', rank: 1)));
      await pumpEventQueue();
      expect(vm.state.dataOrNull?.league, isNull);

      late2.complete(const HomeFeed(stories: [HomeStory(id: 'haberler', label: 'Haberler')]));
      await pumpEventQueue();
      expect(vm.state.dataOrNull?.stories.single.id, 'haberler');
    });

    test('okunamazsa beklenmez, sayfa olduğu gibi kalır', () async {
      answer(bare, {HomeSection.stories: late1.future});
      final vm = HomeViewModel(repo);
      await vm.load();
      late1.completeError(Exception('ağ'));
      await pumpEventQueue();
      expect(vm.state.dataOrNull, bare);
      expect(vm.pending, isEmpty);
    });

    test("BU'AN tazelemesi sürerken gelen hikâye kalır; tazelemeden sonra gelen eski lig yazılmaz", () async {
      final lateLeague = Completer<HomeFeed>();
      answer(bare, {HomeSection.stories: late1.future, HomeSection.league: lateLeague.future});
      final vm = HomeViewModel(repo);
      await vm.load();
      final buan = Completer<ApiResult<HomeFeed>>();
      when(() => repo.refreshBuan(any())).thenAnswer((_) => buan.future);
      final sync = vm.sync();
      late1.complete(const HomeFeed(stories: stories));
      await pumpEventQueue();
      buan.complete(Success(bare.copyWith(league: const HomeLeague(tier: 'Gümüş', rank: 3))));
      await sync;
      expect(vm.state.dataOrNull?.stories, stories);
      lateLeague.complete(const HomeFeed(league: HomeLeague(tier: 'Gümüş', rank: 20)));
      await pumpEventQueue();
      expect(vm.state.dataOrNull?.league?.rank, 3);
    });

    test('ekran kapandıktan sonra gelen bölüm hata vermez', () async {
      answer(bare, {HomeSection.stories: late1.future});
      final vm = HomeViewModel(repo);
      await vm.load();
      vm.dispose();
      late1.complete(const HomeFeed(stories: stories));
      await pumpEventQueue();
    });
  });

  group('BU\'AN görevi ilerleyince (sync)', () {
    test('akışın tamamı değil yalnız BU\'AN bölümleri istenir', () async {
      when(() => repo.fetchHome()).thenAnswer((_) async => const Success(_feed));
      when(() => repo.refreshBuan(any())).thenAnswer((_) async => Success(_feed.copyWith(streak: 8)));
      final vm = HomeViewModel(repo);
      await vm.load();
      await vm.sync();
      expect(vm.state.dataOrNull?.streak, 8);
      verify(() => repo.refreshBuan(_feed)).called(1);
      verify(() => repo.fetchHome()).called(1);
    });

    test('ekrandaki akış önbellektense tamamı istenir (çevrimdışı şeridi kalkar)', () async {
      when(() => repo.fetchHome()).thenAnswer((_) async => const Success(_feed, fromCache: true));
      final vm = HomeViewModel(repo);
      await vm.load();
      when(() => repo.fetchHome()).thenAnswer((_) async => const Success(_feed));
      await vm.sync();
      expect((vm.state as ViewSuccess<HomeFeed>).fromCache, isFalse);
      verifyNever(() => repo.refreshBuan(any()));
    });

    test('hata → ekrandaki veri kalır; bu arada akışın tamamı yenilendiyse üstüne yazılmaz', () async {
      when(() => repo.fetchHome()).thenAnswer((_) async => const Success(_feed));
      when(() => repo.refreshBuan(any())).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = HomeViewModel(repo);
      await vm.load();
      await vm.sync();
      expect(vm.state.dataOrNull, _feed);

      final slow = Completer<ApiResult<HomeFeed>>();
      when(() => repo.refreshBuan(any())).thenAnswer((_) => slow.future);
      final sync = vm.sync();
      when(() => repo.fetchHome()).thenAnswer((_) async => Success(_feed.copyWith(unreadCount: 9)));
      await vm.refresh();
      slow.complete(Success(_feed.copyWith(streak: 8)));
      await sync;
      expect(vm.state.dataOrNull?.unreadCount, 9);
    });
  });

  group('HomeViewModel.load', () {
    test('başarı → ViewSuccess', () async {
      when(() => repo.fetchHome()).thenAnswer((_) async => const Success(_feed));
      final vm = HomeViewModel(repo);
      await vm.load();
      expect(vm.state, isA<ViewSuccess<HomeFeed>>());
      expect(vm.state.dataOrNull?.wallet?.balance, 12450);
    });

    test('önbellekten gelen veri → fromCache (çevrimdışı şeridi)', () async {
      when(() => repo.fetchHome()).thenAnswer((_) async => const Success(_feed, fromCache: true));
      final vm = HomeViewModel(repo);
      await vm.load();
      expect((vm.state as ViewSuccess<HomeFeed>).fromCache, isTrue);
    });

    test('ağ hatası, önbellek yok → ViewError (isOffline)', () async {
      when(() => repo.fetchHome()).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = HomeViewModel(repo);
      await vm.load();
      final s = vm.state as ViewError<HomeFeed>;
      expect(s.isOffline, isTrue);
      expect(s.cached, isNull);
    });

    test('hata ekranından yeniden denerken hata görünümü korunur', () async {
      when(() => repo.fetchHome()).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = HomeViewModel(repo);
      await vm.load();

      final completer = Completer<ApiResult<HomeFeed>>();
      when(() => repo.fetchHome()).thenAnswer((_) => completer.future);
      final retry = vm.refresh();
      expect(vm.state, isA<ViewLoading<HomeFeed>>());
      expect(vm.retryingFrom, isNotNull);

      completer.complete(const Success(_feed));
      await retry;
      expect(vm.retryingFrom, isNull);
      expect(vm.state, isA<ViewSuccess<HomeFeed>>());
    });

    test('ilk yüklemede retryingFrom yok (skeleton gösterilir)', () async {
      final completer = Completer<ApiResult<HomeFeed>>();
      when(() => repo.fetchHome()).thenAnswer((_) => completer.future);
      final vm = HomeViewModel(repo);
      final f = vm.load();
      expect(vm.retryingFrom, isNull);
      completer.complete(const Success(_feed));
      await f;
    });
  });

  group('selam', () {
    test('saat dilimleri', () {
      expect(HomeViewModel.greetingFor(5), HomeGreeting.morning);
      expect(HomeViewModel.greetingFor(11), HomeGreeting.morning);
      expect(HomeViewModel.greetingFor(12), HomeGreeting.day);
      expect(HomeViewModel.greetingFor(18), HomeGreeting.evening);
      expect(HomeViewModel.greetingFor(22), HomeGreeting.night);
      expect(HomeViewModel.greetingFor(3), HomeGreeting.night);
    });

    test('saat kaynağı enjekte edilir', () {
      final vm = HomeViewModel(repo, clock: () => DateTime(2026, 10, 16, 9));
      expect(vm.greeting, HomeGreeting.morning);
    });
  });

  group('blocksOf', () {
    test('panel sırası yoksa varsayılan sıra, boş bloklar gizli', () {
      expect(HomeViewModel.blocksOf(_feed), [HomeBlock.stories, HomeBlock.shortcuts, HomeBlock.league]);
    });

    test('panel sırası uygulanır; bilinmeyen ve yinelenen anahtarlar atılır', () {
      final f = _feed.copyWith(blocks: ['league', 'xyz', 'stories', 'league', 'deals', 'shortcuts']);
      expect(HomeViewModel.blocksOf(f), [HomeBlock.league, HomeBlock.stories, HomeBlock.shortcuts]);
    });

    test('verisiz blok çizilmez ("Yakında" kartı yok); veri gelince blok', () {
      final f = _feed.copyWith(stories: const [], league: null);
      expect(HomeViewModel.blocksOf(f), [HomeBlock.shortcuts]);
      final withLeague = f.copyWith(league: const HomeLeague(tier: 'Gümüş', rank: 3));
      expect(HomeViewModel.blocksOf(withLeague), [HomeBlock.shortcuts, HomeBlock.league]);
    });

    test('yalnız kısayollar varsa içerik yok sayılır ("burası sakin" kartı)', () {
      final onlyShortcuts = HomeFeed(shortcuts: _feed.shortcuts);
      expect(HomeViewModel.hasNoContent(onlyShortcuts), isTrue);
      expect(HomeViewModel.hasNoContent(onlyShortcuts.copyWith(nearby: const HomeNearby(places: [HomeNearbyPlace(id: 'p', name: 'Fethiye')]))), isFalse);
    });

    test('nearPromotion → lig kartı görevlerin hemen ardına; görev yoksa en başa', () {
      const task = HomeTask(id: 't', title: 'Adım', link: AppLink(type: 'steps'));
      final near = _feed.copyWith(league: const HomeLeague(tier: 'Gümüş', rank: 14, nearPromotion: true));
      expect(HomeViewModel.blocksOf(near), [HomeBlock.league, HomeBlock.stories, HomeBlock.shortcuts]);
      final withTasks = near.copyWith(tasks: const [task]);
      expect(HomeViewModel.blocksOf(withTasks), [HomeBlock.stories, HomeBlock.tasks, HomeBlock.league, HomeBlock.shortcuts]);
      final ordered = withTasks.copyWith(blocks: ['shortcuts', 'league', 'stories', 'tasks']);
      expect(HomeViewModel.blocksOf(ordered), [HomeBlock.shortcuts, HomeBlock.stories, HomeBlock.tasks, HomeBlock.league]);
    });
  });

  test('baş harfler Türkçe büyük harfle', () {
    expect(HomeViewModel.initialsOf(const HomeUser(firstName: 'Ayşe', lastName: 'Su')), 'AS');
    expect(HomeViewModel.initialsOf(const HomeUser(firstName: 'ismail', lastName: 'ılgaz')), 'İI');
    expect(HomeViewModel.initialsOf(const HomeUser(firstName: 'Ece')), 'E');
  });

  test('lig kalan süre', () {
    expect(HomeViewModel.remaining(223200), (2, 14));
    expect(HomeViewModel.remaining(-5), (0, 0));
  });

  test('bağlantı → rota eşlemesi', () {
    expect(routeForLink(const AppLink(type: 'opportunity', id: 'opp-burulas')), '/firsat/opp-burulas');
    expect(routeForLink(const AppLink(type: 'place', id: 'plc-asik-veysel-gm')), '/yer/plc-asik-veysel-gm');
    expect(routeForLink(const AppLink(type: 'steps')), '/buan/adim');
    expect(routeForLink(const AppLink(type: 'bilinmeyen')), isNull);
    expect(isTabRoot('/buan'), isTrue);
    expect(isTabRoot('/buan/lig'), isFalse);
  });

  test('mock home.json modele çözülür', () {
    final json = jsonDecode(File('assets/mock/home.json').readAsStringSync()) as Map<String, dynamic>;
    final feed = HomeFeed.fromJson(json['data'] as Map<String, dynamic>);
    expect(feed.user?.firstName, 'Ayşe');
    expect(feed.wallet?.streak, 7);
    expect(feed.league?.rank, 14);
    expect(feed.league?.nearPromotion, isTrue);
    expect(feed.banners.map((b) => b.tone).toSet(), {'buan', 'event', 'opportunity', 'spin'});
    expect(HomeViewModel.blocksOf(feed), [
      HomeBlock.stories,
      HomeBlock.tasks,
      HomeBlock.league,
      HomeBlock.banners,
      HomeBlock.shortcuts,
      HomeBlock.deals,
      HomeBlock.events,
      HomeBlock.nearby,
    ]);
    for (final s in feed.shortcuts) {
      expect(routeForLink(s.link), isNotNull, reason: s.id);
    }
    for (final t in feed.tasks) {
      expect(routeForLink(t.link), isNotNull, reason: t.id);
    }
  });
}
