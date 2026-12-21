import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_reward.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/gift_wallet_codes.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/market/view_model/reward_detail_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'buan_fixtures.dart';

void main() {
  late MockBuanRepository repo;
  late int keySeq;

  RewardDetailViewModel build() => RewardDetailViewModel(repo, 'rwd-teleferik', keyFactory: () => 'key-${++keySeq}');

  setUpAll(() => registerFallbackValue(reward()));

  setUp(() {
    keySeq = 0;
    repo = MockBuanRepository(balance: 12450);
    when(() => repo.reward('rwd-teleferik')).thenAnswer((_) async => Success(reward()));
  });

  void stubRedeem(List<ApiResult<BuanRedeemResult>> results) {
    when(() => repo.redeem(any(), idempotencyKey: any(named: 'idempotencyKey'))).thenAnswer((_) async {
      final r = results.removeAt(0);
      if (r is Success<BuanRedeemResult>) repo.balanceNotifier.value = 4450;
      return r;
    });
  }

  test('fiyat, bakiye ve takastan sonra önizlemesi', () async {
    final vm = build();
    await vm.load();
    expect(vm.balance, 12450);
    expect(vm.balanceAfter, 4450);
    expect(vm.canAfford, isTrue);
    expect(vm.canRedeem, isTrue);
  });

  test('bakiye her açılışta ve yenilemede okunur: sonradan kazanılan puan görünür', () async {
    var balance = 5000;
    when(() => repo.loadGiftBalance()).thenAnswer((_) async {
      repo.balanceNotifier.value = balance;
      return Success(balance);
    });
    final vm = build();
    await vm.load();
    expect(vm.canAfford, isFalse);
    balance = 9000;
    await vm.refresh();
    expect(vm.balance, 9000);
    expect(vm.canAfford, isTrue);
    verify(() => repo.loadGiftBalance()).called(2);
  });

  test('bakiye yetmiyorsa takas kapalı ve eksik tutar hesaplanır', () async {
    repo.balanceNotifier.value = 5000;
    final vm = build();
    await vm.load();
    expect(vm.canRedeem, isFalse);
    expect(vm.missing, 3000);
    expect(await vm.redeem(), isFalse);
    verifyNever(() => repo.redeem(any(), idempotencyKey: any(named: 'idempotencyKey')));
  });

  test('stok bitmişse takas kapalı', () async {
    when(() => repo.reward('rwd-teleferik')).thenAnswer((_) async => Success(reward(stock: 0)));
    final vm = build();
    await vm.load();
    expect(vm.soldOut, isTrue);
    expect(vm.canRedeem, isFalse);
  });

  test('başarılı takas: sonuç, eski/yeni bakiye', () async {
    stubRedeem([const Success(BuanRedeemResult(code: 'TLF-48QK'))]);
    final vm = build();
    await vm.load();
    vm.beginRedeem();
    expect(await vm.redeem(), isTrue);
    expect(vm.result?.code, 'TLF-48QK');
    expect(vm.balanceBefore, 12450);
    expect(vm.balance, 4450);
    expect(vm.redeeming, isFalse);
    verify(() => repo.redeem(any(), idempotencyKey: 'key-1')).called(1);
  });

  test('ağ hatası sonrası tekrar deneme AYNI idempotency anahtarını kullanır', () async {
    stubRedeem([const Failure(NetworkException()), const Success(BuanRedeemResult(code: 'X'))]);
    final vm = build();
    await vm.load();
    vm.beginRedeem();
    expect(await vm.redeem(), isFalse);
    expect(vm.redeemError, isA<NetworkException>());
    expect(await vm.redeem(), isTrue);
    verify(() => repo.redeem(any(), idempotencyKey: 'key-1')).called(2);
    expect(vm.redeemError, isNull);
  });

  test('sheet kapatılıp yeniden açılınca yeni anahtar üretilir', () async {
    stubRedeem([const Failure(ConflictException()), const Success(BuanRedeemResult(code: 'X'))]);
    final vm = build();
    await vm.load();
    vm.beginRedeem();
    await vm.redeem();
    vm.cancelRedeem();
    expect(vm.idempotencyKey, isNull);
    vm.beginRedeem();
    await vm.redeem();
    verify(() => repo.redeem(any(), idempotencyKey: 'key-1')).called(1);
    verify(() => repo.redeem(any(), idempotencyKey: 'key-2')).called(1);
  });

  test('zaman aşımı sonrası sheet kapatılıp yeniden açılınca AYNI anahtar gider; bakiye yeniden okunur', () async {
    stubRedeem([const Failure(NetworkException()), const Success(BuanRedeemResult(code: 'X'))]);
    final vm = build();
    await vm.load();
    clearInteractions(repo);
    vm.beginRedeem();
    expect(await vm.redeem(), isFalse);
    verify(() => repo.loadGiftBalance()).called(1);
    vm.cancelRedeem();
    expect(vm.idempotencyKey, 'key-1');
    vm.beginRedeem();
    expect(vm.idempotencyKey, 'key-1');
    expect(await vm.redeem(), isTrue);
    verify(() => repo.redeem(any(), idempotencyKey: 'key-1')).called(2);
    verifyNever(() => repo.redeem(any(), idempotencyKey: 'key-2'));
  });

  test('5xx belirsizdir: anahtar korunur', () async {
    stubRedeem([const Failure(ServerException(statusCode: 504))]);
    final vm = build();
    await vm.load();
    vm.beginRedeem();
    await vm.redeem();
    vm.cancelRedeem();
    vm.beginRedeem();
    expect(vm.idempotencyKey, 'key-1');
  });

  test('başarıdan sonra anahtar bırakılır; sonraki takas yeni anahtar alır', () async {
    stubRedeem([const Success(BuanRedeemResult(code: 'X'))]);
    final vm = build();
    await vm.load();
    vm.beginRedeem();
    expect(await vm.redeem(), isTrue);
    expect(vm.idempotencyKey, isNull);
    vm.beginRedeem();
    expect(vm.idempotencyKey, 'key-2');
  });

  test('varsayılan anahtar UUID v4 biçiminde', () async {
    stubRedeem([const Success(BuanRedeemResult(code: 'X'))]);
    final vm = RewardDetailViewModel(repo, 'rwd-teleferik');
    await vm.load();
    vm.beginRedeem();
    final key = vm.idempotencyKey!;
    expect(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$').hasMatch(key), isTrue, reason: key);
  });

  test('kargo hediyesi: adres tamamlanmadan takas yok; adres gönderilir, başarıdan sonra bırakılır', () async {
    when(() => repo.reward('rwd-teleferik')).thenAnswer((_) async => Success(reward().copyWith(delivery: GiftDelivery.cargo)));
    when(
      () => repo.redeem(any(), idempotencyKey: any(named: 'idempotencyKey'), address: any(named: 'address')),
    ).thenAnswer((_) async => const Success(BuanRedeemResult(code: '')));
    final vm = build();
    await vm.load();
    expect(vm.needsAddress, isTrue);
    expect(vm.canStart, isTrue);
    expect(vm.canRedeem, isFalse);
    expect(await vm.redeem(), isFalse);

    const address = GiftAddress(fullName: 'A B', phone: '05550000000', address: 'Cad. 1', city: 'Bursa', district: 'Nilüfer');
    vm.setAddress(address);
    vm.beginRedeem();
    expect(await vm.redeem(), isTrue);
    verify(() => repo.redeem(any(), idempotencyKey: 'key-1', address: address)).called(1);
    expect(vm.address, isNull);
  });

  test('kişi sınırı dolduysa takas kapalı', () async {
    when(() => repo.reward('rwd-teleferik')).thenAnswer((_) async => Success(reward().copyWith(blockReason: 'limit_doldu')));
    final vm = build();
    await vm.load();
    expect(vm.limitReached, isTrue);
    expect(vm.canStart, isFalse);
  });

  group('Kimin puanıyla?', () {
    const ela = GiftChildWallet(childId: 'chd-ela', name: 'Ela', spendable: 9200, hasCentralAccount: true);
    const can = GiftChildWallet(childId: 'chd-can', name: 'Can', spendable: 3000, hasCentralAccount: true);
    const unknown = GiftChildWallet(childId: 'chd-bilinmez', name: 'Bilinmez', hasCentralAccount: true);
    const noCentral = GiftChildWallet(childId: 'chd-deniz', name: 'Deniz', hasCentralAccount: false);
    const wallets = GiftWallets(childWalletsOpen: true, ownSpendable: 12450, children: [ela, can, unknown, noCentral]);

    void stubWallets(GiftWallets w) => when(() => repo.giftWallets()).thenAnswer((_) async => Success(w));

    void stubChildRedeem(List<ApiResult<BuanRedeemResult>> results) {
      when(
        () => repo.redeem(
          any(),
          idempotencyKey: any(named: 'idempotencyKey'),
          childId: any(named: 'childId'),
        ),
      ).thenAnswer((_) async => results.removeAt(0));
    }

    Failure<BuanRedeemResult> fail(AppException e) => Failure(e);

    test('varsayılan kendi puanı; seçilebilir cüzdanlar merkeze bağlı olanlar', () async {
      stubWallets(wallets);
      final vm = build();
      await vm.load();
      expect(vm.selectedChild, isNull);
      expect(vm.childWallets.map((c) => c.childId), ['chd-ela', 'chd-can', 'chd-bilinmez']);
      expect(vm.spendable, 12450);
      vm.selectWallet('chd-deniz');
      expect(vm.selectedChild, isNull, reason: 'Bursa Hesabı bağlı olmayan çocuk seçilemez');
    });

    test('özellik kapalıysa ya da uç okunamazsa seçim yok', () async {
      stubWallets(const GiftWallets(ownSpendable: 100));
      final vm = build();
      await vm.load();
      expect(vm.childWallets, isEmpty);
      when(() => repo.giftWallets()).thenAnswer((_) async => const Failure(ServerException(statusCode: 502)));
      await vm.refresh();
      expect(vm.childWallets, isEmpty);
    });

    test('çocuk oturumunda hediye-cuzdanlarim hiç istenmez', () async {
      stubWallets(wallets);
      final vm = RewardDetailViewModel(repo, 'rwd-teleferik', childAccess: () => const ChildAccess(isChild: true));
      await vm.load();
      expect(vm.childWallets, isEmpty);
      verifyNever(() => repo.giftWallets());
      vm.selectWallet('chd-ela');
      expect(vm.selectedChild, isNull);
    });

    test('cüzdan değişince yeni Idempotency-Key; gövdede cuzdanSahibiCocukId', () async {
      stubWallets(wallets);
      stubChildRedeem([fail(const NetworkException()), const Success(BuanRedeemResult(code: 'C', balance: 1200))]);
      final vm = build();
      await vm.load();
      vm.beginRedeem();
      expect(vm.idempotencyKey, 'key-1');
      vm.selectWallet('chd-ela');
      expect(vm.idempotencyKey, isNull, reason: 'önceki anahtar kendi cüzdanına aitti');
      vm.beginRedeem();
      expect(await vm.redeem(), isFalse, reason: 'belirsiz hata');
      expect(vm.idempotencyKey, 'key-2', reason: 'aynı cüzdanda yeniden deneme aynı anahtar');
      vm.selectWallet(null);
      vm.selectWallet('chd-ela');
      vm.beginRedeem();
      expect(vm.idempotencyKey, 'key-3');
      expect(await vm.redeem(), isTrue);
      verify(() => repo.redeem(any(), idempotencyKey: 'key-2', childId: 'chd-ela')).called(1);
      verify(() => repo.redeem(any(), idempotencyKey: 'key-3', childId: 'chd-ela')).called(1);
    });

    test('kendi puanıyla alımda childId gönderilmez', () async {
      stubWallets(wallets);
      stubChildRedeem([const Success(BuanRedeemResult(code: 'X'))]);
      final vm = build();
      await vm.load();
      vm.beginRedeem();
      expect(await vm.redeem(), isTrue);
      verify(() => repo.redeem(any(), idempotencyKey: 'key-1')).called(1);
      expect(vm.paidBy, isNull);
    });

    test('uygunluk: çocukta katalogdaki bakiye engeli yok sayılır, çocuğun harcanabiliriyle karşılaştırılır', () async {
      // Velinin bakiyesi yetmiyor (katalog yetersiz_bakiye).
      repo.balanceNotifier.value = 1000;
      when(() => repo.reward('rwd-teleferik')).thenAnswer((_) async => Success(reward().copyWith(blockReason: 'yetersiz_bakiye')));
      stubWallets(wallets);
      final vm = build();
      await vm.load();
      expect(vm.canAfford, isFalse);
      vm.selectWallet('chd-ela');
      expect((vm.canAfford, vm.canStart, vm.balanceAfter), (true, true, 1200));
      vm.selectWallet('chd-can');
      expect((vm.canAfford, vm.missing), (false, 5000));
      vm.selectWallet('chd-bilinmez');
      expect((vm.spendable, vm.canAfford), (null, false), reason: 'bakiye bilinmiyor');
    });

    test('uygunluk: çocukta stok ve limit engeli geçerli', () async {
      stubWallets(wallets);
      when(() => repo.reward('rwd-teleferik')).thenAnswer((_) async => Success(reward().copyWith(blockReason: 'limit_doldu')));
      final vm = build();
      await vm.load();
      vm.selectWallet('chd-ela');
      expect((vm.canAfford, vm.canStart), (false, false));
      when(() => repo.reward('rwd-teleferik')).thenAnswer((_) async => Success(reward(stock: 0)));
      await vm.refresh();
      expect(vm.selectedChild?.childId, 'chd-ela');
      expect(vm.canStart, isFalse);
    });

    test('başarı: kalan çocuğun cüzdanı; velinin paylaşılan bakiyesi değişmez; liste tazelenir', () async {
      stubWallets(wallets);
      stubChildRedeem([const Success(BuanRedeemResult(code: 'C', balance: 1200))]);
      final vm = build();
      await vm.load();
      vm.selectWallet('chd-ela');
      vm.beginRedeem();
      clearInteractions(repo);
      expect(await vm.redeem(), isTrue);
      expect(vm.paidBy?.childId, 'chd-ela');
      expect((vm.balanceBefore, vm.balanceAfterRedeem), (9200, 1200));
      expect(vm.balance, 12450);
      await pumpEventQueue();
      verify(() => repo.giftWallets()).called(1);
    });

    test('cocuk_bulunamadi (404): liste tazelenir, çocuk yoksa kendi puanına dönülür', () async {
      var current = wallets;
      when(() => repo.giftWallets()).thenAnswer((_) async => Success(current));
      stubChildRedeem([fail(const NotFoundException(code: GiftWalletCodes.childNotFound))]);
      final vm = build();
      await vm.load();
      vm.selectWallet('chd-ela');
      vm.beginRedeem();
      current = const GiftWallets(childWalletsOpen: true, children: [can]);
      expect(await vm.redeem(), isFalse);
      verify(() => repo.redeem(any(), idempotencyKey: 'key-1', childId: 'chd-ela')).called(1);
      await pumpEventQueue();
      expect(vm.selectedChild, isNull);
      expect(vm.childWallets.map((c) => c.childId), ['chd-can']);
      expect(vm.redeemError?.code, GiftWalletCodes.childNotFound);
      expect(vm.idempotencyKey, isNull);
    });

    test('cocuk_cuzdani_kapali (503): seçim gizlenir, kendi puanıyla devam', () async {
      stubWallets(wallets);
      stubChildRedeem([fail(const MaintenanceException(code: GiftWalletCodes.closed))]);
      final vm = build();
      await vm.load();
      vm.selectWallet('chd-ela');
      vm.beginRedeem();
      expect(await vm.redeem(), isFalse);
      expect(vm.childWallets, isEmpty);
      expect(vm.selectedChild, isNull);
      expect(vm.spendable, 12450);
      expect(vm.redeemError?.code, GiftWalletCodes.closed);
    });

    for (final (name, error) in [
      ('cuzdan_secilemez (403)', const ForbiddenException(code: GiftWalletCodes.notSelectable)),
      ('cocuk_merkez_hesabi_yok (422)', const ValidationException(code: GiftWalletCodes.childNoCentral)),
      ('cuzdan_yetkisi_yok (403)', const ForbiddenException(code: GiftWalletCodes.noPermission)),
      ('yetersiz_bakiye (422)', const ValidationException(code: GiftWalletCodes.insufficient)),
      ('idempotency_catisiyor (409)', const ConflictException(code: GiftWalletCodes.keyConflict)),
    ]) {
      test('$name: hata gösterilir, anahtar bırakılır, liste tazelenir', () async {
        stubWallets(wallets);
        stubChildRedeem([fail(error)]);
        final vm = build();
        await vm.load();
        vm.selectWallet('chd-ela');
        vm.beginRedeem();
        clearInteractions(repo);
        expect(await vm.redeem(), isFalse);
        await pumpEventQueue();
        expect(vm.redeemError?.code, error.code);
        expect(vm.idempotencyKey, isNull);
        verify(() => repo.giftWallets()).called(1);
      });
    }
  });
}
