import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/data/models/app/app_config.dart';
import 'package:bbb_genclik_kulubu_app/features/splash/view_model/splash_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'fakes.dart';

void main() {
  setUpAll(registerAuthFallbacks);

  group('SplashViewModel', () {
    Future<SplashViewModel> run({
      bool seen = false,
      bool auth = false,
      AppConfig config = const AppConfig(),
      bool failMaintenance = false,
      String installed = '1.0.0',
      void Function()? prefetchHome,
    }) async {
      final session = stubSession(authenticated: auth, onboardingSeen: seen);
      final app = stubApp(config);
      when(
        app.fetchConfig,
      ).thenAnswer((_) async => failMaintenance ? const Failure(MaintenanceException(serverMessage: 'bakım')) : Success(config));
      final vm = SplashViewModel(session, app, installedVersion: () async => installed, prefetchHome: prefetchHome);
      await vm.start();
      verify(session.restore).called(1);
      return vm;
    }

    test('onboarding görülmediyse önce görünüm tercihi', () async {
      final vm = await run();
      expect(vm.phase, SplashPhase.ready);
      expect(vm.destination, Routes.appearance);
    });

    test('üye ise Keşfet', () async {
      final vm = await run(seen: true, auth: true);
      expect(vm.destination, Routes.home);
    });

    test("Keşfet'e gidecek üyenin akışı açılış animasyonu sürerken bir kez istenir", () async {
      var member = 0, guest = 0, firstRun = 0;
      final vm = await run(seen: true, auth: true, prefetchHome: () => member++);
      await vm.start(); // "Tekrar dene" yeniden istemez
      await run(seen: true, prefetchHome: () => guest++);
      await run(auth: true, prefetchHome: () => firstRun++);
      expect((member, guest, firstRun), (1, 0, 0));
    });

    test('misafir ve onboarding görüldü → karşılama', () async {
      final vm = await run(seen: true);
      expect(vm.destination, Routes.welcome);
    });

    test('yapılandırmada bakım modu → bakım ekranı', () async {
      final vm = await run(config: const AppConfig(maintenance: true, maintenanceMessage: 'Az sonra'));
      expect(vm.phase, SplashPhase.maintenance);
      expect(vm.maintenanceMessage, 'Az sonra');
      expect(vm.destination, isNull);
    });

    test('503 MaintenanceException → bakım ekranı', () async {
      final vm = await run(failMaintenance: true);
      expect(vm.phase, SplashPhase.maintenance);
      expect(vm.maintenanceMessage, 'bakım');
    });

    test('ağ hatasında varsayılanlarla devam eder', () async {
      final session = stubSession();
      final app = stubApp();
      when(app.fetchConfig).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = SplashViewModel(session, app, installedVersion: () async => '1.0.0');
      await vm.start();
      expect(vm.phase, SplashPhase.ready);
      expect(vm.destination, Routes.appearance);
    });

    group('zorunlu güncelleme', () {
      const store = 'https://play.google.com/store/apps/details?id=com.bbb.genclikkulubu';

      test('kurulu sürüm en düşük sürümün altında → güncelleme ekranı, ileri gidilmez', () async {
        final vm = await run(seen: true, auth: true, config: const AppConfig(minVersion: '1.0.10', storeUrl: store), installed: '1.0.9');
        expect(vm.phase, SplashPhase.updateRequired);
        expect(vm.storeUrl, store);
        expect(vm.destination, isNull);
      });

      test('mağaza adresi yoksa da güncelleme ekranı (görünüm butonsuz çizer)', () async {
        final vm = await run(config: const AppConfig(minVersion: '2.0.0'), installed: '1.9.9');
        expect(vm.phase, SplashPhase.updateRequired);
        expect(vm.storeUrl, isEmpty);
      });

      test('eşit ya da üstü → normal akış', () async {
        for (final (min, installed) in [('1.2.0', '1.2.0'), ('1.2', '1.2.0'), ('1.2.0', '1.2'), ('1.0.9', '1.0.10'), ('1.2.0', '2.0.0')]) {
          final vm = await run(seen: true, config: AppConfig(minVersion: min, storeUrl: store), installed: installed);
          expect(vm.phase, SplashPhase.ready, reason: '$installed ≥ $min');
          expect(vm.destination, Routes.welcome);
        }
      });

      test('bakım zorunlu güncellemeden önceliklidir', () async {
        const config = AppConfig(maintenance: true, maintenanceMessage: 'Az sonra', minVersion: '9.0.0', storeUrl: store);
        final vm = await run(config: config, installed: '1.0.0');
        expect(vm.phase, SplashPhase.maintenance);
        expect(vm.maintenanceMessage, 'Az sonra');

        final failed = await run(config: const AppConfig(minVersion: '9.0.0'), failMaintenance: true, installed: '1.0.0');
        expect(failed.phase, SplashPhase.maintenance);
      });

      test('kurulu sürüm okunamazsa engellemez', () async {
        final session = stubSession();
        final app = stubApp(const AppConfig(minVersion: '9.0.0'));
        when(app.fetchConfig).thenAnswer((_) async => const Success(AppConfig(minVersion: '9.0.0')));
        final vm = SplashViewModel(session, app, installedVersion: () async => throw StateError('platform yok'));
        await vm.start();
        expect(vm.phase, SplashPhase.ready);
        expect(vm.destination, Routes.appearance);
      });
    });

    group('zorunlu olmayan güncelleme (sonSurum)', () {
      const store = 'https://play.google.com/store/apps/details?id=com.bbb.genclikkulubu';

      Future<(SplashViewModel, List<String>)> optional(AppConfig config, {String installed = '1.1.0', String? prompted}) async {
        final session = stubSession(authenticated: true, onboardingSeen: true);
        final app = stubApp(config);
        when(app.fetchConfig).thenAnswer((_) async => Success(config));
        final saved = <String>[];
        final vm = SplashViewModel(
          session,
          app,
          installedVersion: () async => installed,
          promptedVersion: () async => saved.lastOrNull ?? prompted,
          savePromptedVersion: (v) async => saved.add(v),
        );
        await vm.start();
        return (vm, saved);
      }

      test('daha yeni sürüm varsa ilk açılışta uyarı; "Daha sonra" gideceği yere devam eder', () async {
        final (vm, saved) = await optional(const AppConfig(latestVersion: '1.2.0', storeUrl: store));
        expect(vm.phase, SplashPhase.updateAvailable);
        expect(vm.storeUrl, store);
        expect(saved, ['1.2.0'], reason: 'gösterildiği an kaydedilir');
        vm.continueWithoutUpdate();
        expect(vm.phase, SplashPhase.ready);
        expect(vm.destination, Routes.home);
      });

      test('aynı sürüm için ikinci açılışta sormaz; daha yeni sürüm gelince yine sorar', () async {
        final (again, _) = await optional(const AppConfig(latestVersion: '1.2.0'), prompted: '1.2.0');
        expect(again.phase, SplashPhase.ready);
        final (newer, saved) = await optional(const AppConfig(latestVersion: '1.3.0'), prompted: '1.2.0');
        expect(newer.phase, SplashPhase.updateAvailable);
        expect(saved, ['1.3.0']);
      });

      test('son sürüm boş, eşit ya da eskiyse uyarı yok', () async {
        for (final latest in ['', '1.1.0', '1.0.9']) {
          final (vm, saved) = await optional(AppConfig(latestVersion: latest));
          expect(vm.phase, SplashPhase.ready, reason: latest);
          expect(saved, isEmpty);
        }
      });

      test('zorunlu güncelleme önceliklidir; tercih okunamazsa sormaz', () async {
        final (forced, _) = await optional(const AppConfig(minVersion: '1.2.0', latestVersion: '1.3.0'));
        expect(forced.phase, SplashPhase.updateRequired);

        final session = stubSession();
        final app = stubApp(const AppConfig(latestVersion: '9.0.0'));
        when(app.fetchConfig).thenAnswer((_) async => const Success(AppConfig(latestVersion: '9.0.0')));
        final vm = SplashViewModel(session, app, installedVersion: () async => '1.0.0', promptedVersion: () async => throw StateError('tercih yok'));
        await vm.start();
        expect(vm.phase, SplashPhase.ready);
      });
    });
  });
}
