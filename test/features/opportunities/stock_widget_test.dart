// Stok tablosu (sözleşme `mobil-firsat.md` "Stok (2026-12-26)"): sayı, sınırsız/gizli, tükendi.
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/ui_prefs_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/widgets.dart';
import 'package:bbb_genclik_kulubu_app/data/models/opportunities/opportunity.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/opportunity_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/opportunities/opportunities_routes.dart';
import 'package:bbb_genclik_kulubu_app/features/opportunities/widgets/deal_card.dart';
import 'package:bbb_genclik_kulubu_app/features/opportunities/widgets/detail_sections.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'opp_fixtures.dart';
import 'test_app.dart';

/// Gerçek yazı tipi: test yazı tipi çok daha geniş, taşma ölçümü yanıltırdı.
Future<void> loadNunito() async {
  final loader = FontLoader('Nunito');
  for (final w in [600, 700, 800, 900]) {
    loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Nunito-$w.ttf').readAsBytesSync())));
  }
  await loader.load();
}

Opportunity _deal(int? total, int? left) => opp('x').copyWith(stockTotal: total, stockRemaining: left);

Future<void> _pump(WidgetTester tester, Widget child, {double width = 360, double scale = 1, bool easy = false}) async {
  tester.view.physicalSize = Size(width, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = UiPrefsController(await CacheStore.create());
  await prefs.setEasyMode(easy);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: prefs,
      child: MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true, textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(20), child: child)),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  setUpAll(() async {
    await loadNunito();
    await initializeDateFormatting('tr');
  });

  for (final (name, total, left, text, bar) in [
    ('sayı', 500, 120, 'Kalan: 120 / 500', true),
    ('sınırsız ya da gizli', null, null, null, false),
    ('gizli ve tükenmiş', null, 0, 'Tükendi', false),
    ('sayılı ve tükenmiş', 500, 0, 'Tükendi', true),
    // Sözleşmede yok; sitede iki sayı birlikte yoksa yazı çizilmez.
    ('kalan bilinmiyor', 500, null, null, false),
  ]) {
    final deal = _deal(total, left);

    testWidgets('$name: kart', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, DealCard(deal: deal, now: testNow, onTap: () {}, onFavorite: () {}));
      expect(find.textContaining(RegExp('Kalan|Tükendi|Sınırsız|mevcut')), text == null ? findsNothing : findsOneWidget);
      if (text != null) expect(find.text(text), findsOneWidget);
      expect(find.byType(AppProgressBar), bar ? findsOneWidget : findsNothing);
      expect(find.bySemanticsLabel(RegExp('20 gün kaldı${text == null ? r'$' : ', $text'}')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('$name: ayrıntı kutusu ve talep düğmesi', (tester) async {
      expect(DetailStockBox.hasContent(deal, null), text != null);
      expect(DetailStockBox.hasContent(deal, 1), isTrue, reason: 'kalan hak yine gösterilir');
      final (repo, _) = mockRepo();
      when(() => repo.detail('x')).thenAnswer((_) async => Success(detailOf(deal)));
      sl.registerSingleton<OpportunityRepository>(repo);
      addTearDown(sl.reset);
      await pumpTestApp(tester, session: await testSession(member: true), routes: opportunitiesRootRoutes, initial: Routes.opportunity('x'));
      expect(find.byType(DetailStockBox), text == null ? findsNothing : findsOneWidget);
      expect(find.descendant(of: find.byType(DetailStockBox), matching: find.byType(AppProgressBar)), bar ? findsOneWidget : findsNothing);
      expect(find.text('Sınırsız'), findsNothing);
      final button = tester.widget<AppButton>(find.byType(AppButton).last);
      expect((button.label, button.onPressed == null), left == 0 ? ('Tükendi', true) : ('Fırsatı Yakala', false));
      await disposeApp(tester);
    });
  }

  testWidgets('az kalan stok renkle birlikte yazıyla da belli', (tester) async {
    await _pump(tester, DetailStockBox(deal: _deal(1500, 40)));
    expect(find.text('Kalan: 40 / 1.500 · az kaldı'), findsOneWidget);
  });

  testWidgets('320 px ve büyük yazıda taşmaz', (tester) async {
    final deal = _deal(150000, 120000);
    for (final easy in [false, true]) {
      await _pump(
        tester,
        Column(
          children: [
            DealCard(deal: deal, now: testNow, onTap: () {}, onFavorite: () {}),
            DetailStockBox(deal: deal, remainingClaims: 1),
          ],
        ),
        width: 320,
        scale: 2,
        easy: easy,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
