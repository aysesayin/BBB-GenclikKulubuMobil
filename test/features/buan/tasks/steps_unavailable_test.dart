// Canlıda mobil BU'AN kapalıyken (`buan/mobil-durumu` `etkin:false`) Bir Adım At sayfası açık durmaz: "Yakında"
// çizmez, Kazan'a döner (11 Ara 2026).
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_tasks_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/steps/view/steps_view.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Steps extends Mock implements StepsRepository {}

void main() {
  late ApiBackend backend;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    final steps = _Steps();
    when(steps.summary).thenAnswer((_) async => const Failure(UnavailableException()));
    sl
      ..registerSingleton<CacheStore>(await CacheStore.create())
      ..registerSingleton<StepsRepository>(steps);
  });

  tearDownAll(sl.reset);

  setUp(() {
    backend = ApiConfig.backend;
    ApiConfig.backend = ApiBackend.live;
  });

  tearDown(() => ApiConfig.backend = backend);

  testWidgets('uç kapalı: sayfa "Yakında" çizmeden Kazan\'a döner', (tester) async {
    final router = GoRouter(
      initialLocation: Routes.steps,
      routes: [
        GoRoute(path: Routes.buan, builder: (_, _) => const Scaffold(body: Text('Kazan'))),
        GoRoute(path: Routes.steps, builder: (_, _) => const StepsView()),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    // Özet yüklenir → sayfa çıkar; geçiş animasyonu biter.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Kazan'), findsOneWidget);
    expect(find.byType(StepsView), findsNothing);
    expect(find.textContaining('akında'), findsNothing);
  });
}
