import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/coming_soon_page.dart';
import 'package:bbb_genclik_kulubu_app/data/models/card/digital_card.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/card_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/card_qr/view/card_view.dart';
import 'package:bbb_genclik_kulubu_app/features/card_qr/widgets/card_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../opportunities/test_app.dart';
import 'card_mocks.dart';

void main() {
  late MockCardRepository repo;
  final routes = [GoRoute(path: Routes.card, builder: (_, _) => const CardView())];

  setUp(() {
    repo = MockCardRepository();
    when(() => repo.card()).thenAnswer(
      (_) async => const Success(DigitalCard(firstName: 'Ayşe', lastName: 'Su', memberNo: '0016 4821', level: 3, levelName: 'Kâşif')),
    );
    when(() => repo.token()).thenAnswer((_) async => const Success(CardToken(token: 'tok-1', pin: '8315')));
    sl.registerSingleton<CardRepository>(repo);
  });

  tearDown(() => sl.reset());

  testWidgets('üye: kart, geri sayım ve 4 haneli kod', (tester) async {
    await pumpTestApp(tester, session: await testSession(member: true), routes: routes, initial: Routes.card);
    expect(find.text('Ayşe Su'), findsOneWidget);
    expect(find.text('Sv 3 · Kâşif'), findsOneWidget);
    expect(find.text('Kod 30 sn sonra yenilenir'), findsOneWidget);
    expect(find.bySemanticsLabel('Kart kodu 8 3 1 5'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('çevrimdışı: son kod gösterilir', (tester) async {
    when(() => repo.token()).thenAnswer((_) async => const Failure(NetworkException()));
    when(() => repo.lastPin()).thenAnswer((_) async => '7719');
    await pumpTestApp(tester, session: await testSession(member: true), routes: routes, initial: Routes.card);
    expect(find.bySemanticsLabel('Kart kodu 7 7 1 9'), findsOneWidget);
    expect(find.text('Çevrimdışı · son geçerli kodun'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('kart çevirme: dokununca arka yüz (QR + kod) görünür, tekrar dokununca ön yüz', (tester) async {
    await pumpTestApp(tester, session: await testSession(member: true), routes: routes, initial: Routes.card);
    expect(find.text('Çevirmek için dokun'), findsOneWidget);
    expect(find.text('Check-in QR'), findsNothing);
    await tester.tap(find.text('Ayşe Su'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Check-in QR'), findsOneWidget);
    expect(find.text('Ayşe Su'), findsNothing);
    await tester.tap(find.text('Check-in QR'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Ayşe Su'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('eylemler: Gişede göster + pasif "Yakında" çipi; Kolay Mod alt alta', (tester) async {
    await pumpTestApp(tester, session: await testSession(member: true), routes: routes, initial: Routes.card, easyMode: true);
    expect(find.text('Gişede göster'), findsOneWidget);
    expect(find.text('Yakında'), findsOneWidget);
    expect(find.bySemanticsLabel('Cüzdana ekle, Yakında'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('canlı kart yüzü: üye no ve seviye yoksa gizlenir', (tester) async {
    when(() => repo.card()).thenAnswer(
      (_) async => const Success(DigitalCard(firstName: 'Ayşe', lastName: 'Su', memberNo: '', level: 0)),
    );
    when(() => repo.token()).thenAnswer((_) async => const Success(CardToken(token: 'tok-1', pin: '004213')));
    await pumpTestApp(tester, session: await testSession(member: true), routes: routes, initial: Routes.card);
    expect(find.text('Ayşe Su'), findsOneWidget);
    expect(find.textContaining('ÜYE NO'), findsNothing);
    expect(find.textContaining('Sv '), findsNothing);
    expect(find.bySemanticsLabel('Kart kodu 0 0 4 2 1 3'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('canlı eylemler: yalnız "Gişede göster" (QR Okut BUAN check-in, cüzdan yok)', (tester) async {
    final only = [GoRoute(path: '/t', builder: (_, _) => const Scaffold(body: CardActions(live: true)))];
    await pumpTestApp(tester, session: await testSession(member: true), routes: only, initial: '/t');
    expect(find.text('Gişede göster'), findsOneWidget);
    expect(find.text('QR Okut'), findsNothing);
    expect(find.text('Cüzdana ekle'), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('kart kodu ucu canlıda yoksa "Çok yakında"; kart gösterilmez', (tester) async {
    when(() => repo.token()).thenAnswer((_) async => const Failure(UnavailableException()));
    await pumpTestApp(tester, session: await testSession(member: true), routes: routes, initial: Routes.card);
    expect(find.byType(ComingSoonPage), findsOneWidget);
    expect(find.text('Çok yakında'), findsOneWidget);
    expect(find.text('Ayşe Su'), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('misafir: yumuşak duvar, veri istenmez', (tester) async {
    await pumpTestApp(tester, session: await testSession(member: false), routes: routes, initial: Routes.card);
    expect(find.text('Dijital kartın seni bekliyor'), findsOneWidget);
    expect(find.text('Kartımı oluştur'), findsOneWidget);
    verifyNever(() => repo.card());
    await disposeApp(tester);
  });
}
