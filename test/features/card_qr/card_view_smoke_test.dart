import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/card_palette.dart';
import 'package:bbb_genclik_kulubu_app/core/utils/formatters.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_wallet.dart';
import 'package:bbb_genclik_kulubu_app/data/models/card/digital_card.dart';
import 'package:bbb_genclik_kulubu_app/data/models/opportunities/claim.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/coupon.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/discount.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/card_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/coupon_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/opportunity_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/profile_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/card_qr/view/card_view.dart';
import 'package:bbb_genclik_kulubu_app/features/card_qr/widgets/card_color_picker.dart';
import 'package:bbb_genclik_kulubu_app/features/card_qr/widgets/card_details.dart';
import 'package:bbb_genclik_kulubu_app/features/card_qr/widgets/card_flip.dart';
import 'package:bbb_genclik_kulubu_app/features/card_qr/widgets/holo_card.dart';
import 'package:bbb_genclik_kulubu_app/features/opportunities/widgets/ticket_parts.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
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
          userCode: 'K7M2X9PA',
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
    when(() => buan.level()).thenAnswer((_) async => const Success(BuanLevel(level: 3, name: 'Kâşif', tiers: ['Çaylak', 'Gezgin', 'Kâşif'])));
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
  Future<void> open(WidgetTester tester, {bool easyMode = false, Size size = const Size(393, 852), ChildAccess? child}) async {
    await pumpTestApp(
      tester,
      session: await testSession(member: true),
      routes: routes,
      initial: Routes.card,
      easyMode: easyMode,
      size: size,
      childAccess: child,
    );
    await tester.pump(const Duration(milliseconds: 1200));
  }

  Finder onCard(String text) => find.descendant(of: find.byType(HoloCard), matching: find.text(text));
  Finder pin(String code) => find.byWidgetPredicate((w) => w is PinBoxes && w.parts.join() == code);

  Future<void> flip(WidgetTester tester, String target) async {
    await tester.tap(find.byType(HoloCard).evaluate().isNotEmpty && target != 'QR Okut' ? onCard(target) : find.text(target));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  testWidgets('üye: QR sayfada açık değil; kart çevrilince arka yüzde QR + kod, tekrar dokununca ön yüz', (tester) async {
    await open(tester);
    expect(onCard('Ayşe Su'), findsOneWidget);
    expect(onCard('Kâşif'), findsOneWidget); // yalnız seviye adı (site gibi)
    expect(find.textContaining('Sv '), findsNothing);
    // Sol üst köşede küçük QR simgesi (kartın arkasında QR olduğunu gösterir).
    expect(tester.widget<HoloCard>(find.byType(HoloCard)).qrBadge, isTrue);
    expect(find.text('QR için kartı çevir'), findsOneWidget);
    expect(find.text('QR Okut'), findsNothing);
    expect(pin('8315'), findsNothing);
    await flip(tester, 'Ayşe Su');
    expect(find.text('QR Okut'), findsOneWidget);
    expect(pin('8315'), findsOneWidget);
    expect(onCard('Ayşe Su'), findsNothing);
    await flip(tester, 'QR Okut');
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

  testWidgets('kart yüzünde adın altında kullanıcı kodu; kod, telefon, e-posta "Kart bilgileri"nde, kod kopyalanır', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await open(tester);
    // Adın altında, eski "Aktif üye · Katılım" satırının yerinde kullanıcı kodu; kod varken üye no yazmaz.
    expect(onCard('KULLANICI KODU'), findsOneWidget);
    expect(onCard('K7M2-X9PA'), findsOneWidget);
    expect(find.textContaining('Aktif üye'), findsNothing);
    expect(find.textContaining('Katılım'), findsNothing);
    expect(find.textContaining('ÜYE NO'), findsNothing);
    expect(find.text('0532 *** ** 47'), findsNothing);
    await tester.tap(find.text('Kart bilgileri'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 2));
    expect(find.text('Kullanıcı kodu'), findsOneWidget);
    expect(find.descendant(of: find.byType(CardDetails), matching: find.text('K7M2-X9PA')), findsOneWidget);
    expect(find.text('1234*****90'), findsOneWidget);
    expect(find.text('23 Nisan 2007'), findsOneWidget);
    await tester.dragUntilVisible(find.text('ay****@example.com'), find.byType(SingleChildScrollView).last, const Offset(0, -200));
    expect(find.text('0532 *** ** 47'), findsOneWidget);
    // Üyelik durumu ve başlangıcı kartta hiç yazmaz: "Kart bilgileri"nde de yok.
    expect(find.text('Üyelik durumu'), findsNothing);
    expect(find.text('Üyelik başlangıcı'), findsNothing);
    expect(find.text('Aktif üye'), findsNothing);
    expect(find.text('14 Eylül 2025'), findsNothing);
    await tester.dragUntilVisible(find.byTooltip('Kopyala'), find.byType(SingleChildScrollView).last, const Offset(0, 200));
    await tester.tap(find.byTooltip('Kopyala'));
    await tester.pump();
    expect(copied, 'K7M2-X9PA');
    await disposeApp(tester);
  });

  testWidgets('üyelik durumu (askıda da) ve başlangıcı ne kart yüzünde ne "Kart bilgileri"nde yazar', (tester) async {
    when(() => repo.card()).thenAnswer(
      (_) async =>
          Success(DigitalCard(firstName: 'Ayşe', lastName: 'Su', memberNo: '', status: MemberStatus.suspended, memberSince: DateTime(2025, 9, 14))),
    );
    await open(tester);
    expect(find.textContaining('Üyelik askıda'), findsNothing);
    await tester.tap(find.text('Kart bilgileri'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 2));
    expect(find.textContaining('Üyelik askıda'), findsNothing);
    expect(find.text('Üyelik başlangıcı'), findsNothing);
    expect(find.text('14 Eylül 2025'), findsNothing);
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

  testWidgets('canlı kart yüzü: kullanıcı kodu, üye no ve seviye yoksa gizlenir', (tester) async {
    when(() => repo.card()).thenAnswer((_) async => const Success(DigitalCard(firstName: 'Ayşe', lastName: 'Su', memberNo: '')));
    when(() => buan.level()).thenAnswer((_) async => const Failure(ServerException()));
    when(() => repo.token()).thenAnswer((_) async => const Success(CardToken(token: 'tok-1', pin: '004213')));
    await open(tester);
    expect(onCard('Ayşe Su'), findsOneWidget);
    expect(find.textContaining('ÜYE NO'), findsNothing);
    expect(find.textContaining('KULLANICI KODU'), findsNothing);
    expect(find.textContaining('Sv '), findsNothing);
    expect(find.text('Kâşif'), findsNothing);
    expect(find.text('Personel'), findsNothing);
    expect(find.text('Yakında'), findsNothing);
    await flip(tester, 'Ayşe Su');
    expect(pin('004213'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('kartımla kullanılanlar: her kaynak tek satırda özetiyle; son günü yaklaşanlar sırayla', (tester) async {
    final now = DateTime.now();
    final soon = now.add(const Duration(days: 3)), later = now.add(const Duration(days: 20));
    when(() => opps.mine()).thenAnswer(
      (_) async => Success([
        WalletItem(id: 'w5', opportunityId: 'o5', brand: 'Sinema', title: 'Film bileti', expiresAt: later),
        WalletItem(id: 'w1', opportunityId: 'o1', brand: 'Kafe', title: 'Kahve', expiresAt: soon),
        WalletItem(id: 'w6', opportunityId: 'o6', brand: 'Müze', title: 'Giriş', expiresAt: now.add(const Duration(days: 90))),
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
    await open(tester);
    expect(find.text('1.250'), findsOneWidget); // BUAN bakiyesi, tek şeritte
    expect(find.text('4'), findsOneWidget); // kullanılmamış fırsat
    expect(find.text(Fmt.currency(150)), findsOneWidget); // kupon bakiyesi
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pump();
    expect(find.text('Kartımla kullanılanlar'), findsOneWidget);
    expect(find.text('Fırsatlarım'), findsOneWidget);
    expect(find.text('4 kullanılmadı · 1 kullanıldı'), findsOneWidget);
    expect(find.text('Hediyelerim'), findsOneWidget);
    expect(find.text('Matara kargoda'), findsOneWidget);
    expect(find.text('Kuponlarım'), findsOneWidget);
    expect(find.text('${Fmt.currency(150)} bakiye'), findsOneWidget);
    expect(find.text('İndirimlerim'), findsNothing); // uç yok → satır çizilmez
    // Ayrıntılı listeler ve süzgeçler artık kendi ekranlarında.
    expect(find.textContaining('Tümü · '), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pump();
    expect(find.text('Son günü yaklaşanlar'), findsOneWidget);
    expect(find.text('Kahve'), findsOneWidget);
    expect(find.text('Film bileti'), findsOneWidget);
    expect(find.text('Son gün ${Fmt.dayMonth(soon)}'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Kahve')).dy, lessThan(tester.getTopLeft(find.text('Film bileti')).dy));
    expect(find.text('Giriş'), findsNothing); // son günü 30 günden uzak
    expect(find.text('Bilet'), findsNothing); // son günü yok
    await disposeApp(tester);
  });

  testWidgets('kartımla kullanılanlar: kaydı olmayan satır da görünür, boş olduğunu yazar', (tester) async {
    await open(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pump();
    expect(find.text('BUAN bakiyem'), findsOneWidget);
    expect(find.text('Kartımla kullanılanlar'), findsOneWidget);
    expect(find.text('Henüz fırsat yakalamadın'), findsOneWidget);
    expect(find.text('Henüz hediye almadın'), findsOneWidget);
    expect(find.text('Kupon bakiyen yok'), findsOneWidget);
    expect(find.text('İndirim başvurun yok'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pump();
    expect(find.text('Son günü yaklaşanlar'), findsOneWidget);
    expect(find.text('Son günü yaklaşan fırsatın yok'), findsOneWidget);
    expect(find.text('Yakında'), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('kartımla kullanılanlar: indirimler adlarıyla; fırsat ucu yoksa satır ve son gün bölümü çizilmez', (tester) async {
    when(() => opps.mine()).thenAnswer((_) async => const Failure(UnavailableException()));
    when(() => profile.discounts()).thenAnswer(
      (_) async => const Success([
        UserDiscount(id: 'd1', typeId: 'ogrenci', typeName: 'Öğrenci indirimi', status: DiscountStatus.approved),
        UserDiscount(id: 'd2', typeId: 'kardes', typeName: 'Kardeş indirimi'),
      ]),
    );
    await open(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pump();
    expect(find.text('Öğrenci indirimi · Kardeş indirimi bekliyor'), findsOneWidget);
    expect(find.text('Fırsatlarım'), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pump();
    expect(find.text('Son günü yaklaşanlar'), findsNothing);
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

  testWidgets('kart kodu ucu canlıda kapalıysa genel hata ve "Tekrar dene"; kart gösterilmez, "Yakında" yok', (tester) async {
    when(() => repo.token()).thenAnswer((_) async => const Failure(UnavailableException()));
    await open(tester);
    expect(find.text('Bu bölüm şu an kullanılamıyor.'), findsOneWidget);
    expect(find.text('Tekrar dene'), findsOneWidget);
    expect(find.textContaining('akında'), findsNothing);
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

  group('kart rengi', () {
    setUpAll(() => registerFallbackValue(CardColor.bursa));

    CardPalette shown(WidgetTester tester) => tester.widget<HoloCard>(find.byType(HoloCard, skipOffstage: false)).palette;
    Finder swatch(CardColor c) => find.byKey(Key('cardColor-${c.code}'));

    testWidgets('varsayılan Bursa yeşili; daireye dokununca kart hemen değişir ve hesaba yazılır, arka yüz de', (tester) async {
      when(() => repo.setColor(any())).thenAnswer((_) async => const Success(null));
      final handle = tester.ensureSemantics();
      await open(tester);
      expect(shown(tester), CardPalette.bursa);
      // Kartın altında, "Kart bilgileri"nin üstünde; kaydırmadan kart ve bütün daireler tek satırda görünür.
      expect(find.text('Kart rengi'), findsOneWidget);
      expect(tester.getRect(find.byType(HoloCard)).top, greaterThan(0));
      expect(tester.getTopLeft(find.byType(CardColorPicker)).dy, greaterThanOrEqualTo(tester.getBottomLeft(find.byType(HoloCard)).dy));
      expect(tester.getBottomLeft(find.byType(CardColorPicker)).dy, lessThanOrEqualTo(tester.getTopLeft(find.text('Kart bilgileri')).dy));
      expect({for (final c in CardColor.values) tester.getTopLeft(swatch(c)).dy}, hasLength(1));
      const names = ['Bursa yeşili', 'Beyaz', "BU'AN moru", 'Turkuaz', 'Lacivert', 'Mercan', 'Gece'];
      for (final (i, c) in CardColor.values.indexed) {
        expect(
          tester.getSemantics(swatch(c)),
          containsSemantics(label: names[i], isButton: true, isSelected: c == CardColor.bursa, isInMutuallyExclusiveGroup: true, hasTapAction: true),
        );
        expect(tester.getSize(swatch(c)).shortestSide, greaterThanOrEqualTo(44));
      }
      await tester.tap(swatch(CardColor.navy));
      await tester.pump();
      expect(shown(tester), CardPalette.navy);
      expect(tester.getSemantics(swatch(CardColor.navy)), containsSemantics(label: 'Lacivert', isSelected: true));
      expect(tester.getSemantics(swatch(CardColor.bursa)), containsSemantics(label: 'Bursa yeşili', isSelected: false));
      verify(() => repo.setColor(CardColor.navy)).called(1);
      handle.dispose();
      // Kart arka yüzdeyken de seçilir: QR açık kalır, arka yüzün zemini değişir.
      await flip(tester, 'Ayşe Su');
      CardPalette back() => tester.widget<CardBackFace>(find.byType(CardBackFace)).palette;
      expect(back(), CardPalette.navy);
      await tester.tap(swatch(CardColor.coral));
      await tester.pump();
      expect(back(), CardPalette.coral);
      expect(find.text('QR Okut'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('"Kart bilgileri" sayfasında renk seçimi yok', (tester) async {
      await open(tester);
      await tester.tap(find.text('Kart bilgileri'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(CardDetails), findsOneWidget);
      expect(find.byType(CardColorPicker), findsOneWidget);
      expect(find.descendant(of: find.byType(CardDetails), matching: find.byType(CardColorPicker)), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('uç sunucuda yoksa (404) eski renge döner, hata dairelerin altında yazar; yeni seçimde silinir', (tester) async {
      when(() => repo.setColor(any())).thenAnswer((_) async => const Failure(UnavailableException()));
      await open(tester);
      await tester.tap(swatch(CardColor.coral));
      await tester.pump();
      await tester.pump();
      expect(shown(tester), CardPalette.bursa);
      expect(find.byKey(const Key('cardColorError')), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(const Key('cardColorError'))).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(swatch(CardColor.coral)).dy),
      );
      expect(find.text('Bu bölüm şu an kullanılamıyor.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      when(() => repo.setColor(any())).thenAnswer((_) async => const Success(null));
      await tester.tap(swatch(CardColor.white));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('cardColorError')), findsNothing);
      expect(shown(tester), CardPalette.white);
      await disposeApp(tester);
    });

    testWidgets('seçici kaydırılıp ekrandan çıktıktan sonra gelen hata snackbar ile bildirilir', (tester) async {
      final reply = Completer<ApiResult<void>>();
      when(() => repo.setColor(any())).thenAnswer((_) => reply.future);
      await open(tester, size: const Size(320, 480));
      await tester.tap(swatch(CardColor.night));
      await tester.pump();
      expect(shown(tester), CardPalette.night);
      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pump();
      expect(find.byType(CardColorPicker, skipOffstage: false), findsNothing);
      reply.complete(const Failure(NetworkException()));
      await tester.pump();
      await tester.pump();
      expect(find.byType(SnackBar), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, 3000));
      await tester.pump();
      expect(shown(tester), CardPalette.bursa);
      await disposeApp(tester);
    });

    testWidgets('kart koyu temada da aynı renkle çizilir', (tester) async {
      Future<BoxDecoration> face(ThemeData theme) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            locale: const Locale('tr'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const HoloCard(name: 'A', memberNo: '', semanticLabel: 'k', live: false),
          ),
        );
        await tester.pump(const Duration(seconds: 1));
        final box = find.descendant(of: find.byType(HoloCard), matching: find.byType(Container)).first;
        return tester.widget<Container>(box).decoration! as BoxDecoration;
      }

      final light = await face(AppTheme.light);
      expect(light.gradient!.colors, [CardPalette.bursa.start, CardPalette.bursa.end]);
      expect(await face(AppTheme.dark), light);
    });

    testWidgets('320 px, yazı ×2 + Kolay Mod: seçici taşmaz, hedefler büyür', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, size: const Size(320, 640), easyMode: true);
      await tester.ensureVisible(find.byType(CardColorPicker));
      await tester.pump();
      for (final c in CardColor.values) {
        expect(tester.getSize(swatch(c)).shortestSide, greaterThanOrEqualTo(56));
        expect(tester.getRect(swatch(c)).right, lessThanOrEqualTo(320));
      }
      when(() => repo.setColor(any())).thenAnswer((_) async => const Failure(UnavailableException()));
      await tester.tap(swatch(CardColor.navy));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('cardColorError')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await disposeApp(tester);
    });

    testWidgets('320 px: daireler tek satırda, kart ve daireler kaydırmadan birlikte görünür', (tester) async {
      await open(tester, size: const Size(320, 568));
      expect({for (final c in CardColor.values) tester.getTopLeft(swatch(c)).dy}, hasLength(1));
      for (final c in CardColor.values) {
        expect(tester.getSize(swatch(c)).shortestSide, greaterThanOrEqualTo(44));
      }
      expect(tester.getRect(swatch(CardColor.bursa)).left, greaterThanOrEqualTo(0));
      expect(tester.getRect(swatch(CardColor.night)).right, lessThanOrEqualTo(320));
      expect(tester.getRect(find.byType(HoloCard)).top, greaterThan(0));
      expect(tester.getRect(swatch(CardColor.night)).bottom, lessThan(568 - AppSpacing.tabBarHeight));
      expect(tester.takeException(), isNull);
      await disposeApp(tester);
    });
  });

  group('Personel etiketi ve seviye rozeti', () {
    const long = 'Efsanevi Gençlik Kulübü Büyük Kaşifi';
    final tiers = [for (var i = 1; i <= 15; i++) 'Seviye $i'];

    void staffCard() => when(() => repo.card()).thenAnswer(
      (_) async => const Success(DigitalCard(firstName: 'Ayşe', lastName: 'Su', memberNo: '', userCode: 'K7M2X9PA', staff: true)),
    );

    testWidgets('personel: kart yüzünde "Personel"; ekran okuyucu sırası ad, kullanıcı kodu, Personel, seviye', (tester) async {
      staffCard();
      final handle = tester.ensureSemantics();
      await open(tester);
      expect(onCard('Personel'), findsOneWidget);
      expect(onCard('Kâşif'), findsOneWidget);
      // Etiket marka başlığının altında, seviye rozetinin solunda.
      expect(tester.getTopLeft(onCard('Personel')).dy, greaterThan(tester.getTopLeft(onCard('GENÇLİK KULÜBÜ')).dy));
      const label = 'Ayşe Su, kullanıcı kodu K7M2-X9PA, Personel, Kâşif';
      expect(tester.widget<HoloCard>(find.byType(HoloCard)).semanticLabel, label);
      expect(find.bySemanticsLabel(RegExp(RegExp.escape(label))), findsOneWidget);
      handle.dispose();
      await disposeApp(tester);
    });

    testWidgets('çocuk oturumunda "Personel" çizilmez; BUAN izni kapalıysa seviye rozeti de yok', (tester) async {
      staffCard();
      await open(tester, child: const ChildAccess(isChild: true, permissions: {ChildPermission.game}));
      expect(onCard('Ayşe Su'), findsOneWidget);
      expect(find.text('Personel'), findsNothing);
      expect(find.text('Kâşif'), findsNothing);
      expect(tester.widget<HoloCard>(find.byType(HoloCard)).semanticLabel, isNot(contains('Personel')));
      verifyNever(() => buan.level());
      await disposeApp(tester);
    });

    testWidgets('çocukta BUAN izni açıksa seviye rozeti görünür, "Personel" yine yok', (tester) async {
      staffCard();
      await open(tester, child: const ChildAccess(isChild: true, permissions: {ChildPermission.buan}));
      expect(onCard('Kâşif'), findsOneWidget);
      expect(find.text('Personel'), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('seviye tanımı yoksa (seviyeler boş) rozet yok; "Kart bilgileri"nde seviye satırı da yok', (tester) async {
      when(() => buan.level()).thenAnswer((_) async => const Success(BuanLevel(level: 1, name: 'Çaylak')));
      await open(tester);
      expect(find.text('Çaylak'), findsNothing);
      await tester.tap(find.text('Kart bilgileri'));
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 2));
      expect(find.text('Seviye'), findsNothing);
      await disposeApp(tester);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('320 px, yazı ×$scale: 15. seviyenin uzun adı ve Personel kartı taşırmaz, rozet kısalır', (tester) async {
        staffCard();
        when(() => buan.level()).thenAnswer((_) async => Success(BuanLevel(level: 15, name: long, tiers: tiers)));
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await open(tester, size: const Size(320, 640));
        expect(tester.takeException(), isNull);
        final badge = onCard(long);
        expect(badge, findsOneWidget);
        final text = tester.widget<Text>(badge);
        expect((text.maxLines, text.overflow), (1, TextOverflow.ellipsis));
        // Rozet satırın en çok %40'ı: marka başlığı ve QR simgesi yerinde kalır.
        final card = tester.getSize(find.byType(HoloCard));
        expect(tester.getSize(badge).width, lessThanOrEqualTo(card.width * HoloCard.levelMaxShare));
        expect(onCard('Personel'), findsOneWidget);
        // Tam ad ekran okuyucuda.
        expect(tester.widget<HoloCard>(find.byType(HoloCard)).semanticLabel, contains(long));
        await tester.tap(find.text('Kart bilgileri'));
        await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
        expect(find.descendant(of: find.byType(CardDetails), matching: find.text(long)), findsOneWidget);
        await disposeApp(tester);
      });
    }
  });
}
