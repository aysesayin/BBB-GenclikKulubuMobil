import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/session/session_controller.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/app_theme.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_reward.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/gift_wallet_codes.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/view/reward_detail_view.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/view_model/reward_detail_view_model.dart';
import 'package:bbb_genclik_kulubu_app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';

import 'buan_fixtures.dart';

class _MockSession extends Mock implements SessionController {}

void main() {
  late MockBuanRepository repo;
  late _MockSession session;
  late List<ApiResult<BuanRedeemResult>> answers;

  setUpAll(() async {
    registerFallbackValue(reward());
    await initializeDateFormatting('tr');
    Provider.debugCheckInvalidValueType = null;
  });

  setUp(() {
    repo = MockBuanRepository(balance: 12450);
    session = _MockSession();
    when(() => session.isAuthenticated).thenReturn(true);
    when(() => repo.reward('rwd-teleferik')).thenAnswer((_) async => Success(reward()));
    answers = [const Success(BuanRedeemResult(code: 'TLF-48QK'))];
    when(() => repo.redeem(any(), idempotencyKey: any(named: 'idempotencyKey'))).thenAnswer((_) async {
      final r = answers.removeAt(0);
      if (r is Success<BuanRedeemResult>) repo.balanceNotifier.value = 4450;
      return r;
    });
  });

  Future<RewardDetailViewModel> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var n = 0;
    final vm = RewardDetailViewModel(repo, 'rwd-teleferik', keyFactory: () => 'key-${++n}');
    await tester.pumpWidget(
      Provider<SessionController>.value(
        value: session,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
          home: ChangeNotifierProvider<RewardDetailViewModel>.value(value: vm, child: const RewardDetailBody()),
        ),
      ),
    );
    await vm.load();
    await tester.pumpAndSettle();
    return vm;
  }

  testWidgets('üye: BUAN ile Al → onay sheet → Onayla → başarı ekranı', (tester) async {
    await pump(tester);
    expect(find.text('Teleferik + sucuk ekmek'), findsOneWidget);
    expect(find.text('4.450'), findsOneWidget, reason: 'takastan sonra önizlemesi');

    await tester.tap(find.text('BUAN ile Al'));
    await tester.pumpAndSettle();
    expect(find.text('Takası onayla'), findsOneWidget);
    expect(find.text('Bakiyen 12.450 → 4.450 BUAN olacak. Bu işlem geri alınamaz.'), findsOneWidget);

    await tester.tap(find.text('Onayla'));
    await tester.pumpAndSettle();

    verify(() => repo.redeem(any(), idempotencyKey: 'key-1')).called(1);
    expect(find.text('Takası onayla'), findsNothing);
    expect(find.text('Ödülün hazır!'), findsOneWidget);
    expect(find.text('TLF-48QK'), findsOneWidget);
    expect(find.text('Kalan bakiye: 4.450 BUAN · Kod “Fırsatlarım”da'), findsOneWidget);
  });

  testWidgets('açıklamadaki HTML okunur metin olur: etiket ve varlık görünmez, paragraf ve maddeler kalır', (tester) async {
    when(() => repo.reward('rwd-teleferik')).thenAnswer(
      (_) async => Success(
        reward().copyWith(
          description: '<p><strong>Gidiş dönüş</strong> bilet &amp; ikram.<br>İki kişilik.</p><ul><li>Hafta içi</li><li>Hafta sonu</li></ul>'
              '<p>Ayrıntı: <a href="https://bursa.bel.tr" rel="noopener noreferrer">site</a></p>',
        ),
      ),
    );
    await pump(tester);

    expect(find.text('Gidiş dönüş bilet & ikram.\nİki kişilik.', findRichText: true), findsOneWidget);
    expect(find.text('Hafta içi', findRichText: true), findsOneWidget);
    expect(find.text('Hafta sonu', findRichText: true), findsOneWidget);
    expect(find.textContaining('Ayrıntı: site', findRichText: true), findsOneWidget);
    expect(find.textContaining(RegExp(r'</?[a-z]|&amp;'), findRichText: true), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('düz metin açıklama olduğu gibi görünür', (tester) async {
    when(() => repo.reward('rwd-teleferik')).thenAnswer((_) async => Success(reward().copyWith(description: 'Uludağ teleferiği, gidiş dönüş.')));
    await pump(tester);
    expect(find.text('Uludağ teleferiği, gidiş dönüş.', findRichText: true), findsOneWidget);
  });

  testWidgets('hata sheet içinde gösterilir; kesin redden sonra tekrar deneme yeni anahtarla', (tester) async {
    answers = [const Failure(ConflictException(serverMessage: 'Stok tükendi')), const Success(BuanRedeemResult(code: 'TLF-48QK'))];
    await pump(tester);
    await tester.tap(find.text('BUAN ile Al'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Onayla'));
    await tester.pumpAndSettle();
    expect(find.text('Stok tükendi'), findsOneWidget);
    expect(find.text('Takası onayla'), findsOneWidget);

    await tester.tap(find.text('Onayla'));
    await tester.pumpAndSettle();
    verify(() => repo.redeem(any(), idempotencyKey: 'key-1')).called(1);
    verify(() => repo.redeem(any(), idempotencyKey: 'key-2')).called(1);
    expect(find.text('Ödülün hazır!'), findsOneWidget);
  });

  testWidgets('zaman aşımından sonra sheet kapatılıp yeniden açılınca AYNI anahtar gider', (tester) async {
    answers = [const Failure(NetworkException()), const Success(BuanRedeemResult(code: 'TLF-48QK'))];
    await pump(tester);
    await tester.tap(find.text('BUAN ile Al'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Onayla'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();
    expect(find.text('Takası onayla'), findsNothing);

    await tester.tap(find.text('BUAN ile Al'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Onayla'));
    await tester.pumpAndSettle();
    verify(() => repo.redeem(any(), idempotencyKey: 'key-1')).called(2);
    verifyNever(() => repo.redeem(any(), idempotencyKey: 'key-2'));
    expect(find.text('Ödülün hazır!'), findsOneWidget);
  });

  testWidgets('Vazgeç sheet’i kapatır, takas yapılmaz', (tester) async {
    await pump(tester);
    await tester.tap(find.text('BUAN ile Al'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();
    expect(find.text('Takası onayla'), findsNothing);
    verifyNever(() => repo.redeem(any(), idempotencyKey: any(named: 'idempotencyKey')));
  });

  testWidgets('misafir: misafir duvarı açılır, takas yapılmaz', (tester) async {
    when(() => session.isAuthenticated).thenReturn(false);
    await pump(tester);
    await tester.tap(find.text('BUAN ile Al'));
    await tester.pumpAndSettle();
    expect(find.text('Takası onayla'), findsNothing);
    verifyNever(() => repo.redeem(any(), idempotencyKey: any(named: 'idempotencyKey')));
  });

  testWidgets('bakiye yetmiyorsa buton pasif ve eksik tutarı söyler', (tester) async {
    repo.balanceNotifier.value = 5000;
    await pump(tester);
    expect(find.text('3.000 BUAN eksik'), findsOneWidget);
    await tester.tap(find.text('3.000 BUAN eksik'));
    await tester.pumpAndSettle();
    expect(find.text('Takası onayla'), findsNothing);
  });

  group('Kimin puanıyla?', () {
    const wallets = GiftWallets(
      childWalletsOpen: true,
      ownSpendable: 12450,
      children: [
        GiftChildWallet(childId: 'chd-ela', name: 'Ela', spendable: 9200, hasCentralAccount: true),
        GiftChildWallet(childId: 'chd-deniz', name: 'Deniz', hasCentralAccount: false),
      ],
    );

    void stubChild(List<ApiResult<BuanRedeemResult>> results) => when(
      () => repo.redeem(
        any(),
        idempotencyKey: any(named: 'idempotencyKey'),
        childId: any(named: 'childId'),
      ),
    ).thenAnswer((_) async => results.removeAt(0));

    testWidgets('seçim yoksa bölüm çizilmez', (tester) async {
      await pump(tester);
      expect(find.text('Kimin puanıyla?'), findsNothing);
    });

    testWidgets('çocuğun cüzdanıyla: onay metni çocuğun adıyla, gövdede childId, kalan çocuğun', (tester) async {
      when(() => repo.giftWallets()).thenAnswer((_) async => const Success(wallets));
      stubChild([const Success(BuanRedeemResult(code: 'TLF-48QK', balance: 1200))]);
      await pump(tester);
      await tester.scrollUntilVisible(find.text('Kimin puanıyla?'), 200);
      expect(find.text('Kendi puanım'), findsOneWidget);
      expect(find.text('12.450 BU\'AN harcanabilir'), findsOneWidget);
      expect(find.text('Deniz'), findsNothing, reason: 'Bursa Hesabı bağlı olmayan çocuk listelenmez (site)');
      await tester.tap(find.text('Ela'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('BUAN ile Al'));
      await tester.pumpAndSettle();
      expect(find.text('8.000 BU\'AN, Ela adlı çocuğunun cüzdanından düşülecek.'), findsOneWidget);
      expect(find.text('Sonrasında harcanabilir 1.200 BU\'AN kalır.'), findsOneWidget);
      await tester.tap(find.text('Onayla'));
      await tester.pumpAndSettle();

      verify(() => repo.redeem(any(), idempotencyKey: 'key-1', childId: 'chd-ela')).called(1);
      expect(find.text('Ödülün hazır!'), findsOneWidget);
      expect(find.text('Ela cüzdanında kalan harcanabilir BU\'AN: 1.200'), findsOneWidget);
      expect(repo.balanceNotifier.value, 12450, reason: 'velinin bakiyesi değişmez');
    });

    testWidgets('cocuk_cuzdani_kapali: sitenin metni, seçim gizlenir', (tester) async {
      when(() => repo.giftWallets()).thenAnswer((_) async => const Success(wallets));
      stubChild([const Failure(MaintenanceException(code: GiftWalletCodes.closed, serverMessage: 'sunucu'))]);
      await pump(tester);
      await tester.scrollUntilVisible(find.text('Ela'), 200);
      await tester.tap(find.text('Ela'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('BUAN ile Al'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Onayla'));
      await tester.pumpAndSettle();
      expect(find.text('Çocuğunun puanıyla hediye alma şu an kullanılamıyor.'), findsOneWidget);
      expect(find.text('Bakiyen 12.450 → 4.450 BUAN olacak. Bu işlem geri alınamaz.'), findsOneWidget, reason: 'kendi puanıyla devam');
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(find.text('Kimin puanıyla?'), findsNothing);
    });
  });
}
