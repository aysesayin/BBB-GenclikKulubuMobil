import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/data/models/opportunities/claim.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/opportunity_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/opportunities/opportunities_routes.dart';
import 'package:bbb_genclik_kulubu_app/features/opportunities/widgets/coupon_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import 'opp_fixtures.dart';
import 'test_app.dart';

/// C2 "+100 BUAN" çipi ve C3 "Kasada kullanınca hesabına geçer +100" kartı:
/// mock'ta tutarla, canlıda ödül yokken "Yakında" ile, mağaza derlemesinde hiç çizilmez.
void main() {
  const id = 'opp-extrempark';
  late MockOpportunityRepository repo;

  setUp(() {
    (repo, _) = mockRepo();
    sl.registerSingleton<OpportunityRepository>(repo);
  });

  tearDown(() {
    sl.reset();
    ApiConfig.backend = ApiBackend.mock;
    ApiConfig.showComingSoon = true;
  });

  void stub({required int reward}) {
    when(() => repo.detail(id)).thenAnswer((_) async => Success(detailOf(opp(id, daysLeft: 5), buanReward: reward)));
    when(() => repo.claim(id)).thenAnswer((_) async => Success(claimOf(id, buanReward: reward)));
  }

  /// Detay → "Fırsatı Yakala" → Yakalandı; [check] her iki ekranda çağrılır.
  Future<void> run(
    WidgetTester tester, {
    required void Function(bool claimed) check,
    bool easyMode = false,
    bool narrow = false,
  }) async {
    await pumpTestApp(
      tester,
      session: await testSession(member: true),
      initial: Routes.opportunity(id),
      easyMode: easyMode,
      routes: [
        ...opportunitiesRootRoutes,
        GoRoute(path: Routes.myOpportunities, builder: (_, _) => const SizedBox()),
        GoRoute(path: Routes.opportunities, builder: (_, _) => const SizedBox()),
      ],
    );
    if (narrow) {
      tester.view.physicalSize = const Size(360 * 3, 780 * 3);
      await tester.pump();
    }
    check(false);
    await tester.ensureVisible(find.text('Fırsatı Yakala'));
    await tester.tap(find.text('Fırsatı Yakala'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Fırsat senin!'), findsOneWidget);
    check(true);
    expect(tester.takeException(), isNull);
    await disposeApp(tester);
  }

  testWidgets('mock: detayda "+100 BUAN" çipi, Yakalandı\'da "+100" kartı', (tester) async {
    stub(reward: 100);
    await run(
      tester,
      check: (claimed) {
        if (!claimed) {
          expect(find.text('+100 BUAN'), findsOneWidget);
          expect(find.text('Yakında'), findsNothing);
        } else {
          expect(find.text('Kasada kullanınca hesabına geçer'), findsOneWidget);
          expect(find.text('+100'), findsOneWidget);
          expect(find.bySemanticsLabel('Kasada kullanınca hesabına +100 BUAN geçer'), findsOneWidget);
        }
      },
    );
  });

  testWidgets('mock: ödülsüz fırsatta çip ve kart çizilmez', (tester) async {
    stub(reward: 0);
    await run(
      tester,
      check: (claimed) {
        expect(find.textContaining('BUAN'), findsNothing);
        expect(find.text('Kasada kullanınca hesabına geçer'), findsNothing);
        expect(find.text('Yakında'), findsNothing);
      },
    );
  });

  testWidgets('canlı, ödül yok: aynı yerde "Yakında"', (tester) async {
    ApiConfig.backend = ApiBackend.live;
    stub(reward: 0);
    await run(
      tester,
      check: (claimed) {
        expect(find.text('Yakında'), findsOneWidget);
        expect(find.bySemanticsLabel("BU'AN ödülü yakında"), findsOneWidget);
        expect(find.textContaining('+100'), findsNothing);
        if (claimed) expect(find.text('Kasada kullanınca hesabına geçer'), findsOneWidget);
      },
    );
  });

  testWidgets('canlı, Yakında gizli (mağaza derlemesi): çip ve kart yok', (tester) async {
    ApiConfig.backend = ApiBackend.live;
    ApiConfig.showComingSoon = false;
    stub(reward: 0);
    await run(
      tester,
      check: (claimed) {
        expect(find.text('Yakında'), findsNothing);
        expect(find.text('Kasada kullanınca hesabına geçer'), findsNothing);
        expect(find.textContaining('BUAN'), findsNothing);
      },
    );
  });

  for (final live in [false, true]) {
    testWidgets('Kolay Mod + 360 px (${live ? 'canlı Yakında' : 'mock +100'}): taşma yok', (tester) async {
      if (live) ApiConfig.backend = ApiBackend.live;
      stub(reward: live ? 0 : 100);
      await run(
        tester,
        easyMode: true,
        narrow: true,
        check: (claimed) => expect(find.text(live ? 'Yakında' : (claimed ? '+100' : '+100 BUAN')), findsOneWidget),
      );
    });
  }

  for (final earned in [100, 0]) {
    testWidgets('C4 kullanılan fırsat: ${earned > 0 ? 'mock "· +100 BUAN"' : 'değer yok (canlı) → yalnız tarih'}', (tester) async {
      final item = WalletItem(
        id: 'w',
        opportunityId: id,
        status: WalletStatus.used,
        usedAt: DateTime(2026, 10, 12, 14, 20),
        buanEarned: earned,
      );
      await pumpTestApp(
        tester,
        session: await testSession(member: true),
        initial: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Scaffold(body: CouponCard(item: item, now: testNow, onTap: () {})),
          ),
        ],
      );
      expect(find.textContaining('kullanıldı'), findsOneWidget);
      expect(find.textContaining('BUAN'), earned > 0 ? findsOneWidget : findsNothing);
      await disposeApp(tester);
    });
  }
}
