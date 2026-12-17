import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/data/models/app/app_config.dart';
import 'package:bbb_genclik_kulubu_app/data/models/auth/first_day_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/auth/interest_option.dart';
import 'package:bbb_genclik_kulubu_app/data/models/opportunities/claim.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/interests_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/interests_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_app_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_interests_service.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/interest_catalog.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/permission_gateway.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/view_model/first_day_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/view_model/interests_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/view_model/live_first_day.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/view_model/permissions_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/view_model/pre_permission_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/view_model/story_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/view_model/summit_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/onboarding/view_model/welcome_view_model.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'fakes.dart';

/// Testte canlı modu açar; test bitince önceki arka uç geri gelir.
void useLive() {
  final backend = ApiConfig.backend;
  addTearDown(() => ApiConfig.backend = backend);
  ApiConfig.backend = ApiBackend.live;
}

/// Cihaz deposu bozuk: okuma da yazma da hata verir.
class _InterestsService extends Mock implements InterestsService {}

class _Dio extends Mock implements DioClient {}

void main() {
  setUpAll(registerAuthFallbacks);

  group('StoryViewModel', () {
    late MockAuthRepository auth;
    setUp(() {
      auth = MockAuthRepository();
      when(() => auth.onboardingBonusHeld).thenReturn(false);
      when(auth.holdOnboardingBonus).thenAnswer((_) async {});
    });

    test('2 hikâye: ileri / geri sınırlar içinde kalır, son hikâyede bekler', () {
      expect(StoryViewModel.count, 2);
      final vm = StoryViewModel(auth, stubApp());
      vm.prev();
      expect(vm.index, 0);
      expect(vm.isLast, isFalse);
      vm.onSegmentDone();
      expect(vm.index, 1);
      expect(vm.isLast, isTrue);
      vm.next();
      vm.onSegmentDone();
      expect(vm.index, 1);
    });

    test('coin dokunuşu bonusu bekletir ve devamı açar', () async {
      final vm = StoryViewModel(auth, stubApp(const AppConfig(onboardingBonus: 150)));
      expect(vm.canFinish, isFalse);
      expect(vm.bonus, 150);
      await vm.popCoin();
      await vm.popCoin();
      expect(vm.coinPopped, isTrue);
      expect(vm.canFinish, isTrue);
      verify(auth.holdOnboardingBonus).called(1);
    });

    test('duraklatma; hikâye değişince duraklatma kalkar', () {
      final vm = StoryViewModel(auth, stubApp())..setPaused(value: true);
      expect(vm.paused, isTrue);
      vm.goTo(1);
      expect(vm.paused, isFalse);
    });

    test('canlı (bonus 0): coin dokunuşu yalnız devamı açar, bekletilecek bonus yok', () async {
      useLive();
      when(() => auth.onboardingBonusHeld).thenReturn(true);
      final vm = StoryViewModel(auth, stubApp(LiveAppService.liveConfig));
      expect(vm.live, isTrue);
      expect(vm.hasBonus, isFalse);
      expect(vm.coinPopped, isFalse, reason: 'eski bekletme, bonus yokken coin\'i açık saydırmaz');
      expect(vm.canFinish, isFalse);
      await vm.popCoin();
      expect(vm.canFinish, isTrue);
      verifyNever(auth.holdOnboardingBonus);
    });
  });

  group('WelcomeViewModel', () {
    test('misafir olarak gez → onboarding kapanır, Keşfet', () async {
      final session = stubSession();
      final vm = WelcomeViewModel(session, stubApp());
      expect(await vm.continueAsGuest(), Routes.home);
      verify(session.continueAsGuest).called(1);
      verify(session.markOnboardingSeen).called(1);
      expect(vm.bonus, 100);
    });

    test('from girişe taşınır', () {
      expect(WelcomeViewModel(stubSession(), stubApp()).loginRoute, Routes.login);
      final vm = WelcomeViewModel(stubSession(), stubApp(), from: '/kartim');
      expect(Uri.parse(vm.loginRoute).queryParameters['from'], '/kartim');
    });

    test('rozet: bonus varsa tutarıyla; mock\'ta bonus 0 → yok; canlıda tutarsız (YAKINDA=false da)', () {
      expect(WelcomeViewModel(stubSession(), stubApp()).showsPill, isTrue);
      expect(WelcomeViewModel(stubSession(), stubApp(LiveAppService.liveConfig)).showsPill, isFalse);
      useLive();
      final vm = WelcomeViewModel(stubSession(), stubApp(LiveAppService.liveConfig));
      expect(vm.bonus, 0);
      expect(vm.showsPill, isTrue);
    });
  });

  group('InterestsViewModel', () {
    late MockInterestsRepository repo;
    const options = [InterestOption(id: 'a', label: 'A'), InterestOption(id: 'b', label: 'B'), InterestOption(id: 'c', label: 'C')];
    setUp(() {
      repo = MockInterestsRepository();
      when(() => repo.held).thenReturn(const {});
      when(repo.options).thenAnswer((_) async => const Success(options));
      when(() => repo.hold(any())).thenReturn(null);
    });

    test('yükler; 3 seçim olmadan devam edilemez', () async {
      final vm = InterestsViewModel(repo);
      await vm.load();
      expect(vm.state, isA<ViewSuccess<List<InterestOption>>>());
      vm
        ..toggle('a')
        ..toggle('b');
      expect(vm.canContinue, isFalse);
      expect(vm.submit(), isFalse);
      vm.toggle('c');
      expect(vm.lastSelected, 'c');
      expect(vm.canContinue, isTrue);
      expect(vm.submit(), isTrue);
      verify(() => repo.hold({'a', 'b', 'c'})).called(1);
    });

    test('tekrar dokunmak seçimi kaldırır', () {
      final vm = InterestsViewModel(repo)
        ..toggle('a')
        ..toggle('a');
      expect(vm.count, 0);
      expect(vm.lastSelected, isNull);
    });

    test('girişten sonra: seçim hesaba yazılır; ?next= yalnız uygulama içi yol', () async {
      when(repo.saveHeld).thenAnswer((_) async => const Success(null));
      final vm = InterestsViewModel(repo)..toggle('a');
      expect(vm.saveAfterSignIn(), isFalse);
      verifyNever(repo.saveHeld);
      vm
        ..toggle('b')
        ..toggle('c');
      expect(vm.saveAfterSignIn(), isTrue);
      verify(() => repo.hold({'a', 'b', 'c'})).called(1);
      verify(repo.saveHeld).called(1);

      expect(InterestsViewModel.nextOf('/izinler?next=%2Fkesfet'), '/izinler?next=%2Fkesfet');
      expect(InterestsViewModel.nextOf(null), isNull);
      expect(InterestsViewModel.nextOf('https://ornek.com'), isNull);
      expect(InterestsViewModel.nextOf('//ornek.com'), isNull);
    });

    test('bekletilen seçim geri yüklenir; hata durumu', () async {
      when(() => repo.held).thenReturn(const {'a', 'b'});
      when(repo.options).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = InterestsViewModel(repo);
      expect(vm.count, 2);
      await vm.load();
      expect(vm.state, isA<ViewError<List<InterestOption>>>());
    });

  });

  group('canlı ilgi alanları: hesapta saklanır, cihazda değil', () {
    const picked = {'int-spor', 'int-muzik', 'int-gezi'};
    late _InterestsService service;

    setUp(() {
      service = _InterestsService();
      when(() => service.save(any())).thenAnswer((_) async => const Success(null));
    });

    test('katalog uygulamada: 10 seçenek, her birinin sunucu kodu var; ad dilden, sunucunun adı korunur', () async {
      final options = (await LiveInterestsService(_Dio()).options()).dataOrNull!;
      expect(options, hasLength(10));
      expect(options.map((o) => o.id).toSet(), LiveInterestsService.codes.keys.toSet());
      final tr = lookupAppLocalizations(const Locale('tr'));
      final named = InterestCatalog.localized(tr, [...options, const InterestOption(id: 'x', label: 'Sunucu')]);
      expect(named.first.label, tr.onbInterestSport);
      expect(named.every((o) => o.label.isNotEmpty && o.label != o.id), isTrue);
      expect(named.last.label, 'Sunucu');
      expect(InterestCatalog.localized(lookupAppLocalizations(const Locale('en')), options).first.label, 'Sports');
    });

    test('katalog kimliği → sunucu kodu; bilinmeyen atlanır', () {
      expect(LiveInterestsService.codesOf(['int-gonullu', 'int-spor', 'x']), ['GONULLULUK', 'SPOR']);
    });

    test('kayıttan önceki seçim bellekte bekler; girişte bir kez hesaba yazılır ve bırakılır', () async {
      final repo = InterestsRepositoryImpl(service)..hold(picked);
      expect(repo.held, picked);
      expect(await repo.saveHeld(), isA<Success<void>>());
      final sent = verify(() => service.save(captureAny())).captured.single as List<String>;
      expect(sent.toSet(), picked);
      expect(repo.held, isEmpty);
      expect(await repo.saveHeld(), isA<Success<void>>());
      verifyNever(() => service.save(any()));
    });

    test('hesaba yazılamazsa seçim bellekte kalır, sonraki girişte yeniden denenir', () async {
      when(() => service.save(any())).thenAnswer((_) async => const Failure(NetworkException()));
      final repo = InterestsRepositoryImpl(service)..hold(picked);
      expect(await repo.saveHeld(), isA<Failure<void>>());
      expect(repo.held, picked);
    });
  });

  group('SummitViewModel', () {
    test('kayıt yanıtından kart ve 100 + 500 = 600', () {
      final auth = MockAuthRepository();
      when(() => auth.lastRegistration).thenReturn(demoSession);
      when(() => auth.onboardingBonusHeld).thenReturn(false);
      final vm = SummitViewModel(auth, stubApp(), stubSession());
      expect(vm.fullName, 'Ayşe Su');
      expect(vm.memberNo, '0016 4821');
      expect(vm.total, 600);
      expect(vm.inviteReward, 2000);
      expect(vm.qrData, 'qr');
    });

    test('kayıt yanıtı yoksa panel varsayılanları; coin dokunulmadıysa onboarding 0', () {
      final auth = MockAuthRepository();
      when(() => auth.lastRegistration).thenReturn(null);
      when(() => auth.onboardingBonusHeld).thenReturn(false);
      final vm = SummitViewModel(auth, stubApp(), stubSession());
      expect(vm.onboardingBonus, 0);
      expect(vm.total, 500);
      expect(vm.qrData, 'usr-demo');
    });
  });

  group('PrePermissionViewModel', () {
    test('Devam → izin destesi, Şimdi değil → İlk günün', () {
      final vm = PrePermissionViewModel();
      expect(vm.continueRoute, Routes.permissions);
      expect(vm.skipRoute, Routes.firstDay);
    });
  });

  group('PermissionsViewModel', () {
    test('kartlar sırayla geçilir, izin sayılır, bitince İlk günün', () async {
      final gw = MockPermissionGateway();
      when(() => gw.request(any())).thenAnswer((i) async => i.positionalArguments.first == OnbPermission.location);
      final session = stubSession();
      final vm = PermissionsViewModel(gw, session);
      expect(vm.current, 0);
      await vm.allow();
      expect(vm.flungRight(OnbPermission.location), isTrue);
      expect(vm.current, 1);
      vm.skip();
      expect(vm.flungRight(OnbPermission.notifications), isFalse);
      await vm.allow(); // motion: gateway false döner
      expect(vm.done, isTrue);
      expect(vm.granted, 1);
      verifyNever(() => gw.request(OnbPermission.notifications));
      expect(await vm.finish(), Routes.firstDay);
      verify(session.markOnboardingSeen).called(1);
      verify(session.markPermissionsShown).called(1);
    });

    test('canlı: yalnız konum kartı; bitince hedef rota, izin ekranı bir daha gösterilmez', () async {
      final gw = MockPermissionGateway();
      when(() => gw.request(any())).thenAnswer((_) async => true);
      final session = stubSession();
      final vm = PermissionsViewModel(gw, session, cards: PermissionsViewModel.liveCards, next: '/kartim');
      await vm.allow();
      expect(vm.done, isTrue);
      expect(vm.granted, 1);
      verify(() => gw.request(OnbPermission.location)).called(1);
      expect(await vm.finish(), '/kartim');
      verify(session.markPermissionsShown).called(1);
    });

    test('giriş sonrası rota: izinler gösterildiyse doğrudan hedef, değilse önce izin ekranı', () {
      expect(PermissionsViewModel.routeAfterSignIn(shown: true, next: '/kartim'), '/kartim');
      final r = Uri.parse(PermissionsViewModel.routeAfterSignIn(shown: false, next: '/kartim'));
      expect(r.path, Routes.permissions);
      expect(r.queryParameters['next'], '/kartim');
    });

    test('?next= hedefi: yalnız uygulama içi yol; yoksa İlk günün (canlıda da)', () {
      useLive();
      expect(PermissionsViewModel.targetOf(null), Routes.firstDay);
      expect(PermissionsViewModel.targetOf(''), Routes.firstDay);
      expect(PermissionsViewModel.targetOf('/kartim'), '/kartim');
      expect(PermissionsViewModel.targetOf('//kotu.example'), Routes.firstDay);
      expect(PermissionsViewModel.targetOf('https://kotu.example'), Routes.firstDay);
    });
  });

  group('FirstDayViewModel', () {
    late MockAuthRepository auth;
    late MockSession session;
    final done = <String>{};

    setUp(() {
      done.clear();
      auth = MockAuthRepository();
      session = stubSession();
      when(auth.firstDayTasks).thenAnswer((_) async => const Success(firstDayTasks));
      when(() => auth.isFirstDayDone(any())).thenAnswer((i) => done.contains(i.positionalArguments.first));
      when(() => auth.markFirstDayDone(any())).thenAnswer((i) async => done.add(i.positionalArguments.first as String));
    });

    test('3 görev yüklenir, toplam ödül 2.200', () async {
      final vm = FirstDayViewModel(auth, session);
      await vm.load();
      expect(vm.state, isA<ViewSuccess<List<FirstDayTask>>>());
      expect(vm.tasks, hasLength(3));
      expect(vm.totalReward, 2200);
      expect(vm.doneCount, 0);
      expect(vm.allDone, isFalse);
    });

    test('satıra dokunmak görevi cihazda tamamlar ve hedef yolu döner', () async {
      final vm = FirstDayViewModel(auth, session);
      await vm.load();
      var notified = 0;
      vm.addListener(() => notified++);
      expect(await vm.open(firstDayTasks[1]), Routes.qrScan);
      verify(() => auth.markFirstDayDone('fd-qr-scan')).called(1);
      expect(vm.isDone('fd-qr-scan'), isTrue);
      expect(vm.doneCount, 1);
      expect(notified, 1);
      expect(await vm.open(firstDayTasks[0]), Routes.opportunities);
      expect(await vm.open(firstDayTasks[2]), Routes.invite);
      expect(vm.allDone, isTrue);
      expect(await vm.open(const FirstDayTask(id: 'x', title: 'x')), Routes.home);
    });

    test('sekme kökleri go, diğerleri push', () {
      expect(FirstDayViewModel.isTabRoute(Routes.opportunities), isTrue);
      expect(FirstDayViewModel.isTabRoute(Routes.home), isTrue);
      expect(FirstDayViewModel.isTabRoute(Routes.qrScan), isFalse);
      expect(FirstDayViewModel.isTabRoute(Routes.invite), isFalse);
    });

    test('Keşfet\'e geç → onboarding kapanır', () async {
      final vm = FirstDayViewModel(auth, session);
      expect(await vm.finish(), Routes.home);
      verify(session.markOnboardingSeen).called(1);
    });

    test('boş liste → boş durum; ağ hatası → hata durumu', () async {
      when(auth.firstDayTasks).thenAnswer((_) async => const Success(<FirstDayTask>[]));
      var vm = FirstDayViewModel(auth, session);
      await vm.load();
      expect(vm.state, isA<ViewEmpty<List<FirstDayTask>>>());
      expect(vm.totalReward, 0);

      when(auth.firstDayTasks).thenAnswer((_) async => const Failure(NetworkException()));
      vm = FirstDayViewModel(auth, session);
      await vm.load();
      expect(vm.state, isA<ViewError<List<FirstDayTask>>>());
    });
  });

  group('İlk günün (canlı: LiveFirstDay)', () {
    late MockAuthRepository auth;
    late MockSession session;
    late MockBuanRepository buan;
    late MockOpportunityRepository opportunities;
    var qrDone = false;
    var claims = <WalletItem>[];

    setUp(() {
      qrDone = false;
      claims = [];
      auth = MockAuthRepository();
      session = stubSession();
      buan = MockBuanRepository();
      opportunities = MockOpportunityRepository();
      when(buan.tasks).thenAnswer((_) async => Success(liveBuanGroups(qrDone: qrDone)));
      when(opportunities.mine).thenAnswer((_) async => Success(claims));
    });

    FirstDayViewModel vmOf() => FirstDayViewModel(auth, session, live: LiveFirstDay(buan, opportunities));

    test('aynı 3 görev canlı ekranlara gider; tutar yalnız BU\'AN görevinden, fırsat tutarsız', () async {
      final vm = vmOf();
      await vm.load();
      expect(vm.live, isTrue);
      expect(vm.tasks.map((t) => t.id), [LiveFirstDay.dealId, LiveFirstDay.qrId, LiveFirstDay.inviteId]);
      expect(vm.tasks.map((t) => t.route), [Routes.opportunities, Routes.qrScan, Routes.invite]);
      // Yaşa takılan +500'lük tesis görevi bu kişiye puan vermez.
      expect(vm.tasks.map((t) => t.reward), [0, 50, 200]);
      expect(vm.totalReward, 250);
      expect(vm.isDone(LiveFirstDay.inviteId), isTrue);
      expect(vm.isDone(LiveFirstDay.qrId), isFalse);
      expect(vm.isDone(LiveFirstDay.dealId), isFalse);
      expect(vm.doneCount, 1);
      verifyNever(auth.firstDayTasks);
    });

    test('dokunmak tamamlamaz; ekrandan dönünce durum sunucudan yeniden okunur', () async {
      final vm = vmOf();
      await vm.load();
      expect(await vm.open(vm.tasks[1]), Routes.qrScan);
      verifyNever(() => auth.markFirstDayDone(any()));
      expect(vm.isDone(LiveFirstDay.qrId), isFalse);
      qrDone = true;
      claims = [const WalletItem(id: 'w1', opportunityId: 'o1')];
      await vm.returned();
      expect(vm.isDone(LiveFirstDay.qrId), isTrue);
      expect(vm.isDone(LiveFirstDay.dealId), isTrue);
      expect(vm.allDone, isTrue);
      expect(vm.totalReward, 250);
      verify(buan.tasks).called(2);
    });

    test('görevler okunamazsa liste yine açılır, tutar gizlenir; ağ yoksa çevrimdışı şeridi', () async {
      when(buan.tasks).thenAnswer((_) async => const Failure(NetworkException()));
      when(opportunities.mine).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = vmOf();
      await vm.load();
      expect(vm.state, isA<ViewSuccess<List<FirstDayTask>>>());
      expect((vm.state as ViewSuccess<List<FirstDayTask>>).fromCache, isTrue);
      expect(vm.tasks, hasLength(3));
      expect(vm.totalReward, 0);
      expect(vm.doneCount, 0);

      when(buan.tasks).thenAnswer((_) async => const Failure(ServerException(statusCode: 500)));
      final server = vmOf();
      await server.load();
      expect((server.state as ViewSuccess<List<FirstDayTask>>).fromCache, isFalse);
      expect(server.totalReward, 0);
    });

    test('önbellekteki görevlerle tutar ve tamamlanma korunur', () async {
      when(buan.tasks).thenAnswer((_) async => Failure(const NetworkException(), cached: liveBuanGroups(qrDone: true)));
      final vm = vmOf();
      await vm.load();
      expect(vm.totalReward, 250);
      expect(vm.isDone(LiveFirstDay.qrId), isTrue);
    });

    test('mock: dokunmak cihazda tamamlar (eski davranış), canlı kaynak yok', () async {
      when(auth.firstDayTasks).thenAnswer((_) async => const Success(firstDayTasks));
      when(() => auth.isFirstDayDone(any())).thenReturn(false);
      when(() => auth.markFirstDayDone(any())).thenAnswer((_) async {});
      final vm = FirstDayViewModel(auth, session);
      await vm.load();
      expect(vm.live, isFalse);
      await vm.open(firstDayTasks.first);
      verify(() => auth.markFirstDayDone('fd-first-deal')).called(1);
      await vm.returned();
      verify(auth.firstDayTasks).called(1);
      verifyNever(buan.tasks);
    });
  });
}
