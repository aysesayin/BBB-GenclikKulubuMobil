import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/coming_soon_page.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_wallet.dart';
import 'package:bbb_genclik_kulubu_app/data/models/card/digital_card.dart';
import 'package:bbb_genclik_kulubu_app/data/models/opportunities/claim.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/coupon.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/discount.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/card_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/coupon_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/opportunity_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/profile_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/card_qr/view/card_view.dart';
import 'package:bbb_genclik_kulubu_app/features/card_qr/widgets/holo_card.dart';
import 'package:bbb_genclik_kulubu_app/features/opportunities/widgets/ticket_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../opportunities/test_app.dart';
import 'card_mocks.dart';

void main() {
  late MockCardRepository repo;
  late MockUsageOpportunityRepository opps;
  late MockUsageBuanRepository buan;
  late MockUsageCouponRepository coupons;
  late MockUsageProfileRepository profile;
  final routes = [GoRoute(path: Routes.card, builder: (_, _) => const CardView())];

  setUp(() {
    repo = MockCardRepository();
    when(() => repo.card()).thenAnswer(
      (_) async => Success(
        DigitalCard(
          firstName: 'Ayşe',
          lastName: 'Su',
          memberNo: '0016 4821',
          level: 3,
          levelName: 'Kâşif',
          userId: '8f3c2a1e-5b7d-4c9a-9e21-4d6f0b8a3c17',
          maskedTckn: '1234*****90',
          birthDate: DateTime(2007, 4, 23),
          memberSince: DateTime(2025, 9, 14),
          status: MemberStatus.active,
          phoneMasked: '0532 *** ** 47',
          emailMasked: 'ay****@example.com',
        ),
      ),
    );
    when(() => repo.token()).thenAnswer((_) async => const Success(CardToken(token: 'tok-1', pin: '8315')));
    sl.registerSingleton<CardRepository>(repo);
    opps = MockUsageOpportunityRepository();
    buan = MockUsageBuanRepository();
    coupons = MockUsageCouponRepository();
    profile = MockUsageProfileRepository();
    when(() => opps.mine()).thenAnswer((_) async => const Success(<WalletItem>[]));
    when(() => buan.wallet()).thenAnswer((_) async => const Success(BuanWallet(balance: 1250)));
    when(() => buan.myGifts()).thenAnswer((_) async => const Success(MyGiftsPage()));
    when(() => coupons.wallet()).thenAnswer((_) async => const Success(CouponWallet()));
    when(() => profile.discounts()).thenAnswer((_) async => const Success(<UserDiscount>[]));
    sl
      ..registerSingleton<OpportunityRepository>(opps)
      ..registerSingleton<BuanRepository>(buan)
      ..registerSingleton<CouponRepository>(coupons)
      ..registerSingleton<ProfileRepository>(profile);
  });

  tearDown(() => sl.reset());

  /// Kartım açılış animasyonu (1,1 sn) bitene kadar ilerletir.
  Future<void> open(WidgetTester tester, {bool easyMode = false}) async {
    await pumpTestApp(tester, session: await testSession(member: true), routes: routes, initial: Routes.card, easyMode: easyMode);
    await tester.pump(const Duration(milliseconds: 1200));
  }

  Finder onCard(String text) => find.descendant(of: find.byType(HoloCard), matching: find.text(text));
  Finder pin(String code) => find.byWidgetPredicate((w) => w is PinBoxes && w.parts.join() == code);

  Future<void> flip(WidgetTester tester, String target) async {
    await tester.tap(find.byType(HoloCard).evaluate().isNotEmpty && target != 'Check-in QR' ? onCard(target) : find.text(target));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  testWidgets('üye: QR sayfada açık değil; kart çevrilince arka yüzde QR + kod, tekrar dokununca ön yüz', (tester) async {
    await open(tester);
    expect(onCard('Ayşe Su'), findsOneWidget);
    expect(onCard('Sv 3 · Kâşif'), findsOneWidget);
    expect(find.text('QR için kartı çevir'), findsOneWidget);
    expect(find.text('Check-in QR'), findsNothing);
    expect(pin('8315'), findsNothing);
    await flip(tester, 'Ayşe Su');
    expect(find.text('Check-in QR'), findsOneWidget);
    expect(pin('8315'), findsOneWidget);
    expect(onCard('Ayşe Su'), findsNothing);
    await flip(tester, 'Check-in QR');
    expect(onCard('Ayşe Su'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('çevrimdışı: arka yüzde son kod', (tester) async {
    when(() => repo.token()).thenAnswer((_) async => const Failure(NetworkException()));
    when(() => repo.lastPin()).thenAnswer((_) async => '7719');
    await open(tester);
    await flip(tester, 'Ayşe Su');
    expect(pin('7719'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('kart yüzünde kimlik yok, üyelik satırı var; kimlik, telefon, e-posta "Kart bilgileri"nde, kimlik kopyalanır', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await open(tester);
    expect(onCard('Aktif üye'), findsOneWidget);
    expect(onCard('Katılım: Eylül 2025'), findsOneWidget);
    expect(find.textContaining('8f3c2a1e'), findsNothing);
    expect(find.text('0532 *** ** 47'), findsNothing);
    await tester.tap(find.text('Kart bilgileri'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 2));
    expect(find.text('8f3c2a1e-5b7d-4c9a-9e21-4d6f0b8a3c17'), findsOneWidget);
    expect(find.text('1234*****90'), findsOneWidget);
    expect(find.text('23 Nisan 2007'), findsOneWidget);
    await tester.dragUntilVisible(find.text('ay****@example.com'), find.byType(SingleChildScrollView).last, const Offset(0, -200));
    expect(find.text('0532 *** ** 47'), findsOneWidget);
    expect(find.text('Üyelik durumu'), findsOneWidget);
    await tester.dragUntilVisible(find.byTooltip('Kopyala'), find.byType(SingleChildScrollView).last, const Offset(0, 200));
    await tester.tap(find.byTooltip('Kopyala'));
    await tester.pump();
    expect(copied, '8f3c2a1e-5b7d-4c9a-9e21-4d6f0b8a3c17');
    await disposeApp(tester);
  });

  testWidgets('askıdaki üyelik kartta görünür', (tester) async {
    when(() => repo.card()).thenAnswer(
      (_) async =>
          Success(DigitalCard(firstName: 'Ayşe', lastName: 'Su', memberNo: '', status: MemberStatus.suspended, memberSince: DateTime(2025, 9, 14))),
    );
    await open(tester);
    expect(onCard('Üyelik askıda'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('eylemler: QR Oku + QR Göster; kartta ve sayfada "Yakında" yok; Kolay Mod', (tester) async {
    await open(tester, easyMode: true);
    expect(find.text('QR Oku'), findsOneWidget);
    expect(find.text('QR Göster'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pump();
    expect(find.textContaining('Cüzdana'), findsNothing);
    expect(find.text('Yakında'), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('canlı kart yüzü: üye no ve seviye yoksa gizlenir', (tester) async {
    when(() => repo.card()).thenAnswer((_) async => const Success(DigitalCard(firstName: 'Ayşe', lastName: 'Su', memberNo: '', level: 0)));
    when(() => repo.token()).thenAnswer((_) async => const Success(CardToken(token: 'tok-1', pin: '004213')));
    await open(tester);
    expect(onCard('Ayşe Su'), findsOneWidget);
    expect(find.textContaining('ÜYE NO'), findsNothing);
    expect(find.textContaining('Sv '), findsNothing);
    expect(find.text('Yakında'), findsNothing);
    await flip(tester, 'Ayşe Su');
    expect(pin('004213'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('kartımla neler var: fırsat, hediye, kupon, indirim; kullanılmadı / kullanıldı süzgeci', (tester) async {
    when(() => opps.mine()).thenAnswer(
      (_) async => Success([
        WalletItem(id: 'w1', opportunityId: 'o1', brand: 'Kafe', title: 'Kahve', expiresAt: DateTime(2027, 1, 5)),
        const WalletItem(id: 'w2', opportunityId: 'o2', brand: 'Teleferik', title: 'Bilet'),
        WalletItem(id: 'w3', opportunityId: 'o3', brand: 'Kitap Durağı', title: 'Kitap', status: WalletStatus.used, usedAt: DateTime(2026, 11, 2)),
        const WalletItem(id: 'w4', opportunityId: 'o4', brand: 'Dil Okulu', title: 'Kurs', status: WalletStatus.expired),
      ]),
    );
    when(() => buan.myGifts()).thenAnswer(
      (_) async => Success(
        MyGiftsPage(
          items: [MyGift(id: 'g1', title: 'Matara', points: 800, createdAt: DateTime(2026, 11, 20), status: GiftStatus.shipped)],
        ),
      ),
    );
    when(() => coupons.wallet()).thenAnswer(
      (_) async => const Success(
        CouponWallet(
          balance: 150,
          items: [Coupon(id: 'c1', title: 'Havuz iadesi', value: 150, used: true)],
        ),
      ),
    );
    when(() => profile.discounts()).thenAnswer((_) async => const Failure(UnavailableException()));
    final show = ApiConfig.showComingSoon;
    ApiConfig.showComingSoon = true;
    addTearDown(() => ApiConfig.showComingSoon = show);
    await open(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pump();
    expect(find.text('Kartımla neler var'), findsOneWidget);
    expect(find.text('1.250'), findsOneWidget); // BUAN bakiyesi
    expect(find.text('Fırsatlarım'), findsOneWidget);
    expect(find.text('Kafe · Kahve'), findsOneWidget);
    expect(find.text('Dil Okulu · Kurs'), findsOneWidget);
    expect(find.text('Kullanılmadı · 2'), findsOneWidget);
    await tester.ensureVisible(find.text('Kullanıldı · 1'));
    await tester.pump();
    await tester.tap(find.text('Kullanıldı · 1'));
    await tester.pump();
    expect(find.text('Kitap Durağı · Kitap'), findsOneWidget);
    expect(find.text('Kafe · Kahve'), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pump();
    expect(find.text('Matara'), findsOneWidget);
    expect(find.text('Kargoya verildi'), findsOneWidget);
    expect(find.text('Havuz iadesi'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pump();
    expect(find.text('İndirimlerim'), findsOneWidget); // uç yok → "Yakında"
    await disposeApp(tester);
  });

  testWidgets('kartımla neler var: kaydı olmayan bölüm çizilmez', (tester) async {
    await open(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -800));
    await tester.pump();
    expect(find.text('Kartımla neler var'), findsOneWidget);
    expect(find.text('Fırsatlarım'), findsNothing);
    expect(find.text('Hediyelerim'), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('BUAN kutusu: çizgi yok — hata olunca "Tekrar dene", ucu yoksa kutu çizilmez', (tester) async {
    when(() => buan.wallet()).thenAnswer((_) async => const Failure(NetworkException()));
    await open(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pump();
    expect(find.text('—'), findsNothing);
    expect(find.text('Tekrar dene'), findsOneWidget);
    expect(find.text('BUAN bakiyem'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('BUAN kutusu: canlıda ucu yoksa gizli', (tester) async {
    when(() => buan.wallet()).thenAnswer((_) async => const Failure(UnavailableException()));
    await open(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pump();
    expect(find.text('BUAN bakiyem'), findsNothing);
    expect(find.text('Kupon bakiyem'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('kart kodu ucu canlıda yoksa "Çok yakında"; kart gösterilmez', (tester) async {
    when(() => repo.token()).thenAnswer((_) async => const Failure(UnavailableException()));
    await open(tester);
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
