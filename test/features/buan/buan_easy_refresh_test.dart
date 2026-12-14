// Kolay Mod BUAN: aşağı çekip yenilerken (ViewLoading) görev kartları ve üstteki puan önceki veriden çizilir;
// yanıt gelene kadar yalnız "Yakında" kartları kalmaz, sayı iskelete dönmez.
import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/base/base_view.dart';
import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_transaction.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/view/buan_easy_body.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/view_model/buan_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/widgets/task_card.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'buan_fixtures.dart';

// Sunucu görevlerinin kartları ("Yakında" kartı artık yok).
final _serverCard = find.byType(TaskCard);

void main() {
  late UiPrefsController prefs;

  setUpAll(() async {
    await initializeDateFormatting('tr');
    SharedPreferences.setMockInitialValues({});
    prefs = UiPrefsController(await CacheStore.create());
    await prefs.setEasyMode(true);
  });

  testWidgets('canlı, pazar kapalı: yenileme sürerken görevler ve puan yerinde kalır', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = MockBuanRepository();
    when(() => repo.giftMarketEnabled()).thenAnswer((_) async => false);
    when(() => repo.wallet()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => repo.level()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => repo.streak()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => repo.points(page: any(named: 'page'))).thenAnswer((_) async => const Success(PointsPage(earned: 1250)));
    when(() => repo.tasks()).thenAnswer(
      (_) async => Success([BuanTaskGroup(id: 'weekly', title: 'Haftalık', tasks: [task(BuanTaskType.declare)])]),
    );
    final vm = BuanViewModel(repo);
    addTearDown(vm.dispose);
    await vm.load();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<UiPrefsController>.value(value: prefs),
          ChangeNotifierProvider<BuanViewModel>.value(value: vm),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Consumer<BuanViewModel>(
            builder: (context, vm, _) => Scaffold(
              body: ViewStateBuilder<BuanHomeData>(
                state: vm.state,
                onRetry: vm.load,
                skeleton: (_) => const SizedBox.shrink(),
                builder: (context, data, {required offline}) => BuanEasyBody(data: data, balance: vm.balance, offline: offline),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(_serverCard, findsOneWidget);
    expect(find.byType(CountUpText), findsOneWidget);

    final pending = Completer<ApiResult<List<BuanTaskGroup>>>();
    when(() => repo.tasks()).thenAnswer((_) => pending.future);
    final refreshing = vm.refresh();
    await tester.pump(const Duration(milliseconds: 300));
    // İlk kare yeni durumu kurar ve AnimatedSwitcher geçişini (150 ms) başlatır; eski çocuk geçiş bitince kalkar.
    await tester.pump(const Duration(milliseconds: 300));
    expect(vm.state, isA<ViewLoading<BuanHomeData>>());
    expect(_serverCard, findsOneWidget);
    expect(tester.widget<CountUpText>(find.byType(CountUpText)).value, 1250);

    pending.complete(Success([BuanTaskGroup(id: 'weekly', title: 'Haftalık', tasks: [task(BuanTaskType.declare)])]));
    await refreshing;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(_serverCard, findsOneWidget);
  });
}
