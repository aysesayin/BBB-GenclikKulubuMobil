import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/theme/card_palette.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_wallet.dart';
import 'package:bbb_genclik_kulubu_app/data/models/card/digital_card.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/features/card_qr/view_model/card_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'card_mocks.dart';

void main() {
  late MockCardRepository repo;
  late DateTime now;
  const card = DigitalCard(firstName: 'Ayşe', lastName: 'Su', memberNo: '0016 4821', maskedTckn: '1234*****90');
  const token = CardToken(token: 'tok-1', pin: '8315');

  setUp(() {
    repo = MockCardRepository();
    now = DateTime(2026, 10, 16, 12);
    when(() => repo.card()).thenAnswer((_) async => const Success(card));
    when(() => repo.token()).thenAnswer((_) async => const Success(token));
  });

  CardViewModel build() => CardViewModel(repo, clock: () => now, autoTick: false);

  test('kart + token yüklenir; 30 sn geri sayım', () async {
    final vm = build();
    await vm.load();
    expect(vm.card, isA<ViewSuccess<DigitalCard>>());
    expect(vm.card.dataOrNull?.fullName, 'Ayşe Su');
    expect(vm.pin, '8315');
    expect(vm.secondsLeft, 30);
    now = now.add(const Duration(seconds: 12));
    expect(vm.secondsLeft, 18);
    expect(vm.ringValue, closeTo(.6, .001));
  });

  test('süre dolunca tick yeni token ister', () async {
    final vm = build();
    await vm.load();
    vm.setActive(true);
    now = now.add(const Duration(seconds: 31));
    when(() => repo.token()).thenAnswer((_) async => const Success(CardToken(token: 'tok-2', pin: '4402')));
    vm.tick();
    await Future<void>.delayed(Duration.zero);
    expect(vm.token?.token, 'tok-2');
    expect(vm.secondsLeft, 30);
    verify(() => repo.token()).called(2);
  });

  test('sekme gizliyken tick hiçbir şey yapmaz', () async {
    final vm = build();
    await vm.load();
    now = now.add(const Duration(seconds: 40));
    vm.tick();
    verify(() => repo.token()).called(1);
  });

  test('çevrimdışı: son geçerli kod güvenli depodan', () async {
    when(() => repo.token()).thenAnswer((_) async => const Failure(NetworkException()));
    when(() => repo.lastPin()).thenAnswer((_) async => '7719');
    final vm = build();
    await vm.load();
    expect(vm.offline, isTrue);
    expect(vm.token, isNull);
    expect(vm.pin, '7719');
  });

  test('sunucu hatası: çevrimdışı değil, kod yok', () async {
    when(() => repo.token()).thenAnswer((_) async => const Failure(ServerException()));
    final vm = build();
    await vm.load();
    expect(vm.offline, isFalse);
    expect(vm.pin, isNull);
    expect(vm.tokenError, isA<ServerException>());
    verifyNever(() => repo.lastPin());
  });

  test('kart kodu ucu canlıda kapalı: genel hata, kendiliğinden yeniden denenmez', () async {
    when(() => repo.token()).thenAnswer((_) async => const Failure(UnavailableException()));
    final vm = build();
    await vm.load();
    expect(vm.unavailable, isTrue);
    expect(vm.offline, isFalse);
    vm.setActive(true);
    now = now.add(const Duration(minutes: 1));
    vm.tick();
    verify(() => repo.token()).called(1);
    verifyNever(() => repo.lastPin());
  });

  test('ağ ya da sunucu hatası "uç kapalı" sayılmaz', () async {
    when(() => repo.token()).thenAnswer((_) async => const Failure(ServerException()));
    final vm = build();
    await vm.load();
    expect(vm.unavailable, isFalse);
  });

  test('geri dönünce süresi dolmuşsa yenilenir', () async {
    final vm = build();
    await vm.load();
    vm.setActive(true);
    vm.setActive(false);
    now = now.add(const Duration(minutes: 2));
    vm.setActive(true);
    await Future<void>.delayed(Duration.zero);
    verify(() => repo.token()).called(2);
  });

  group('seviye rozeti (buan/seviye)', () {
    late MockUsageBuanRepository buan;
    const level = BuanLevel(level: 12, name: 'Efsanevi Gençlik Kulübü Büyük Kaşifi', tiers: ['Çaylak', 'Gezgin']);

    setUp(() {
      buan = MockUsageBuanRepository();
      when(() => buan.level()).thenAnswer((_) async => const Success(level));
    });

    CardViewModel withBuan({ChildAccess access = ChildAccess.adult}) =>
        CardViewModel(repo, clock: () => now, autoTick: false, buan: buan, childAccess: () => access);

    test('seviye tanımlıysa yalnız seviye adı ("Sv N" yok)', () async {
      final vm = withBuan();
      await vm.load();
      expect(vm.levelName, 'Efsanevi Gençlik Kulübü Büyük Kaşifi');
    });

    test('seviyeler boşsa ya da ad boşsa rozet yok', () async {
      when(() => buan.level()).thenAnswer((_) async => const Success(BuanLevel(level: 1, name: 'Çaylak')));
      final vm = withBuan();
      await vm.load();
      expect(vm.levelName, isNull);
      when(() => buan.level()).thenAnswer((_) async => const Success(BuanLevel(level: 1, name: '  ', tiers: ['Çaylak'])));
      await vm.load();
      expect(vm.levelName, isNull);
    });

    test('seviye okunamazsa rozet yok; kart yine gelir', () async {
      when(() => buan.level()).thenAnswer((_) async => const Failure(ServerException()));
      final vm = withBuan();
      await vm.load();
      expect(vm.levelName, isNull);
      expect(vm.card.dataOrNull?.fullName, 'Ayşe Su');
    });

    test('çocukta BUAN izni kapalıysa seviye hiç istenmez; açıksa gelir', () async {
      final off = withBuan(access: const ChildAccess(isChild: true, permissions: {ChildPermission.game}));
      await off.load();
      expect(off.levelName, isNull);
      verifyNever(() => buan.level());
      final on = withBuan(access: const ChildAccess(isChild: true, permissions: {ChildPermission.buan}));
      await on.load();
      expect(on.levelName, level.name);
    });

    test('BuanRepository verilmezse (turnike) seviye istenmez', () async {
      final vm = build();
      await vm.load();
      expect(vm.levelName, isNull);
    });
  });

  group('kart rengi', () {
    test('iyimser: seçim anında değişir, yazılınca kalır; aynı renk istek göndermez', () async {
      final reply = Completer<ApiResult<void>>();
      when(() => repo.setColor(CardColor.navy)).thenAnswer((_) => reply.future);
      final vm = build();
      await vm.load();
      expect(vm.color, CardColor.bursa);
      expect(await vm.setColor(CardColor.bursa), isNull);
      final done = vm.setColor(CardColor.navy);
      expect(vm.color, CardColor.navy);
      expect(vm.card.dataOrNull?.cardColor, CardColor.bursa);
      reply.complete(const Success(null));
      expect(await done, isNull);
      expect((vm.color, vm.card.dataOrNull?.cardColor), (CardColor.navy, CardColor.navy));
      verify(() => repo.setColor(CardColor.navy)).called(1);
      verifyNever(() => repo.setColor(CardColor.bursa));
    });

    test('yazılamazsa eski renge döner ve hatayı verir; sonra yeniden denenebilir', () async {
      when(() => repo.setColor(CardColor.coral)).thenAnswer((_) async => const Failure(UnavailableException()));
      final vm = build();
      await vm.load();
      final seen = <CardColor>[];
      vm.addListener(() => seen.add(vm.color));
      expect(await vm.setColor(CardColor.coral), isA<UnavailableException>());
      expect(seen, [CardColor.coral, CardColor.bursa]);
      when(() => repo.setColor(CardColor.coral)).thenAnswer((_) async => const Success(null));
      expect(await vm.setColor(CardColor.coral), isNull);
      expect(vm.color, CardColor.coral);
    });

    test('hızlı seçimler sırayla yazılır, son seçim kalır', () async {
      final sent = <CardColor>[];
      final first = Completer<ApiResult<void>>();
      when(() => repo.setColor(CardColor.navy)).thenAnswer((_) {
        sent.add(CardColor.navy);
        return first.future;
      });
      when(() => repo.setColor(CardColor.night)).thenAnswer((_) async {
        sent.add(CardColor.night);
        return const Success(null);
      });
      final vm = build();
      await vm.load();
      final done = vm.setColor(CardColor.navy);
      await vm.setColor(CardColor.white);
      await vm.setColor(CardColor.night);
      expect(sent, [CardColor.navy]);
      first.complete(const Failure(ServerException()));
      expect(await done, isNull); // ilk seçimin hatası, yerine geçen seçim yazıldığı için bildirilmez
      expect(sent, [CardColor.navy, CardColor.night]);
      expect(vm.color, CardColor.night);
    });

    test('yazmadan önce başlamış profil okuması eski rengi geri getirmez', () async {
      when(() => repo.setColor(CardColor.navy)).thenAnswer((_) async => const Success(null));
      final vm = build();
      await vm.load();
      final late = Completer<ApiResult<DigitalCard>>();
      when(() => repo.card()).thenAnswer((_) => late.future);
      final refresh = vm.refresh();
      await vm.setColor(CardColor.navy);
      late.complete(const Success(card));
      await refresh;
      expect(vm.color, CardColor.navy);
    });
  });
}
