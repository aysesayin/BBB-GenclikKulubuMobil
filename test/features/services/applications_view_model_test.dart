import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/cart.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/payment.dart';
import 'package:bbb_genclik_kulubu_app/data/services/cart_payment_launcher.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/view_model/applications_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'svc_fixtures.dart';

void main() {
  late MockApplicationRepository repo;
  late MockPaymentLauncher payment;
  late FakeClock clock;

  final apps = [
    const Application(
      id: 'a1',
      title: 'Fethiye',
      status: ApplicationStatus.approved,
      paid: true,
      ticket: ApplicationTicket(qrToken: 'q', code: '5271'),
    ),
    const Application(
      id: 'a2',
      title: 'Uludağ',
      status: ApplicationStatus.accepted,
      ticket: ApplicationTicket(qrToken: 'q2', code: '8834'),
    ),
    Application(
      id: 'a3',
      title: 'Kurs',
      status: ApplicationStatus.pendingPayment,
      paymentDueAt: kNow.add(const Duration(hours: 22, minutes: 10)),
    ),
    const Application(id: 'a4', title: 'Kariyer', status: ApplicationStatus.attended, earnedBuan: 300, canCancel: false),
    const Application(id: 'a5', title: 'Gürsu', status: ApplicationStatus.cancelled, couponAmount: 30, canCancel: false),
  ];

  ApplicationsViewModel build() => ApplicationsViewModel(repo, payment: payment, now: clock.call);

  setUpAll(registerPaymentFallback);

  setUp(() {
    repo = MockApplicationRepository();
    payment = MockPaymentLauncher();
    clock = FakeClock(kNow);
    when(() => repo.list(status: any(named: 'status'))).thenAnswer((_) async => Success(apps));
    when(() => repo.offers()).thenAnswer((_) async => const Success([]));
  });

  group('bekleme listesi teklifleri', () {
    final open = WaitlistOffer(id: 't1', applicationId: 'a9', title: 'Yüzme Kursu', place: 'Fethiye', deadline: kNow.add(const Duration(hours: 3)));
    final expired = WaitlistOffer(id: 't2', applicationId: 'a8', title: 'Tenis', deadline: kNow.subtract(const Duration(minutes: 1)));

    test('yalnız aktif sekmede ve süresi geçmemiş teklifler', () async {
      when(() => repo.offers()).thenAnswer((_) async => Success([open, expired]));
      final vm = build();
      await vm.load();
      expect(vm.offers.map((o) => o.id), ['t1']);
      await vm.setTab(ApplicationsTab.past);
      expect(vm.offers, isEmpty);
    });

    test('kabul / ret yanıtı gönderilir, liste yenilenir; hata döner', () async {
      when(() => repo.offers()).thenAnswer((_) async => Success([open]));
      when(() => repo.respondOffer(any(), accept: any(named: 'accept'))).thenAnswer((_) async => const Success<void>(null));
      final vm = build();
      await vm.load();
      when(() => repo.offers()).thenAnswer((_) async => const Success([]));
      expect(await vm.respondOffer(open, accept: true), isNull);
      verify(() => repo.respondOffer('t1', accept: true)).called(1);
      expect(vm.offers, isEmpty);

      when(() => repo.respondOffer(any(), accept: any(named: 'accept')))
          .thenAnswer((_) async => const Failure<void>(ValidationException(code: 'teklif.yanitlanamaz')));
      expect((await vm.respondOffer(open, accept: false))?.code, 'teklif.yanitlanamaz');
    });
  });

  test('aktif sekme: aktif başvurular, sayaç ve ilk bilet açık', () async {
    final vm = build();
    await vm.load();
    expect(vm.visible.map((a) => a.id), ['a1', 'a2', 'a3']);
    expect(vm.activeCount, 3);
    expect(vm.openTicketId, 'a1');
    verify(() => repo.list(status: 'active')).called(1);
  });

  test('geçmiş sekmesi durum filtresiyle yüklenir; aktif sayacı korunur', () async {
    final vm = build();
    await vm.load();
    await vm.setTab(ApplicationsTab.past);
    expect(vm.visible.map((a) => a.id), ['a4', 'a5']);
    expect(vm.activeCount, 3);
    verify(() => repo.list(status: 'past')).called(1);
  });

  test('bağlantıdaki sekme (?durum=): iptal / iade Geçmiş\'i açar, aktif sayısı ayrıca okunur', () async {
    expect(ApplicationsTab.fromQuery('iptal-iade'), ApplicationsTab.past);
    expect(ApplicationsTab.fromQuery('gecmis'), ApplicationsTab.past);
    expect(ApplicationsTab.fromQuery('aktif'), ApplicationsTab.active);
    expect(ApplicationsTab.fromQuery('yedek'), ApplicationsTab.active);
    expect(ApplicationsTab.fromQuery(null), ApplicationsTab.active);

    final vm = ApplicationsViewModel(repo, payment: payment, now: clock.call, initialTab: ApplicationsTab.past);
    await vm.load();
    await Future<void>.delayed(Duration.zero);
    expect(vm.tab, ApplicationsTab.past);
    expect(vm.visible.map((a) => a.id), ['a4', 'a5']);
    expect(vm.activeCount, 3);
    verify(() => repo.list(status: 'past')).called(1);
    verify(() => repo.list(status: 'active')).called(1);
    verifyNever(() => repo.offers());
  });

  test('bilet aç / kapa', () async {
    final vm = build();
    await vm.load();
    vm.toggleTicket('a1');
    expect(vm.openTicketId, isNull);
    vm.toggleTicket('a2');
    expect(vm.openTicketId, 'a2');
  });

  group('canlı bilet (açılınca üretilir)', () {
    const live = Application(id: 'k1', title: 'Kurs', status: ApplicationStatus.approved, ticketOnDemand: true);

    setUp(() => when(() => repo.list(status: any(named: 'status'))).thenAnswer((_) async => const Success([live])));

    test('listede bilet yok; ilk açılışta üretilir, kapatıp açınca süresi geçmediyse yeniden istenmez', () async {
      when(() => repo.ticket('k1')).thenAnswer(
        (_) async => Success(ApplicationTicket(qrToken: 'SIGNED', code: 'NED1', validUntil: kNow.add(const Duration(minutes: 5)))),
      );
      final vm = build();
      await vm.load();
      expect(vm.openTicketId, isNull, reason: 'süreli bilet kendiliğinden üretilmez');
      expect(vm.hasTicket(live), isTrue);
      expect(vm.ticketOf(live), isNull);

      expect(await vm.toggleTicket('k1'), isNull);
      expect(vm.openTicketId, 'k1');
      expect(vm.ticketOf(live)?.qrToken, 'SIGNED');

      await vm.toggleTicket('k1');
      expect(vm.openTicketId, isNull);
      await vm.toggleTicket('k1');
      verify(() => repo.ticket('k1')).called(1);

      // Süresi geçen bilet yeniden üretilir.
      await vm.toggleTicket('k1');
      clock.advance(const Duration(minutes: 6));
      await vm.toggleTicket('k1');
      verify(() => repo.ticket('k1')).called(1);
    });

    test('üretilemezse hata döner, bilet kapalı kalır', () async {
      when(() => repo.ticket('k1')).thenAnswer((_) async => const Failure(ConflictException(serverMessage: 'Ödeme kesinleşmedi')));
      final vm = build();
      await vm.load();
      expect(await vm.toggleTicket('k1'), isA<ConflictException>());
      expect(vm.openTicketId, isNull);
      expect(vm.isTicketLoading('k1'), isFalse);
    });
  });

  group('ödeme bekleyen kayıt ("Öde")', () {
    test('ödeme gerekmedi (indirim sıfırladı) → success, liste yenilenir', () async {
      when(() => repo.pay('a3')).thenAnswer((_) async => const Success(CheckoutResult(orderId: 'a3', status: CheckoutStatus.paid)));
      final vm = build();
      await vm.load();
      final attempt = await vm.pay('a3');
      expect(attempt?.kind, PaymentOutcome.success);
      expect(vm.isPaying('a3'), isFalse);
      verifyNever(() => payment.pay(any()));
      verify(() => repo.list(status: 'active')).called(2);
    });

    test('kart ekranı tutar ve adla açılır, sonucu döner; ödeme sürerken ikinci dokunuş ve iptal yok sayılır', () async {
      when(() => repo.pay('a3')).thenAnswer((_) async => const Success(CheckoutResult(orderId: 'a3', amount: 120)));
      when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.pending));
      final vm = build();
      await vm.load();
      final first = vm.pay('a3', title: 'Kurs');
      expect(vm.isPaying('a3'), isTrue);
      expect(await vm.pay('a3'), isNull);
      expect(await vm.cancel('a3'), isNull);
      verifyNever(() => repo.cancel(any()));
      expect((await first)?.kind, PaymentOutcome.pending);
      final request = verify(() => payment.pay(captureAny())).captured.single as PaymentRequest;
      expect((request.registrationId, request.amount, request.title), ('a3', 120, 'Kurs'));
      verify(() => repo.list(status: 'active')).called(2);
    });

    test('banka reddi (kayıt kapandı) → gerekçe döner, liste yenilenir; vazgeçince yenilenmez', () async {
      when(() => repo.pay('a3')).thenAnswer((_) async => const Success(CheckoutResult(orderId: 'a3', amount: 120)));
      when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.failed, message: 'Reddedildi', closed: true));
      final vm = build();
      await vm.load();
      final declined = await vm.pay('a3');
      expect((declined?.kind, declined?.message, declined?.closed), (PaymentOutcome.failed, 'Reddedildi', true));
      verify(() => repo.list(status: 'active')).called(2);

      when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.cancelled));
      expect((await vm.pay('a3'))?.kind, PaymentOutcome.cancelled);
      verifyNever(() => repo.list(status: 'active'));
      expect(vm.isPaying('a3'), isFalse);
    });

    test('sunucu ödemeyi başlatamazsa gerekçe döner, liste yenilenmez', () async {
      when(() => repo.pay('a3')).thenAnswer(
        (_) async => const Success(CheckoutResult(orderId: 'a3', status: CheckoutStatus.failed, message: 'Rezervasyon süresi doldu.')),
      );
      final vm = build();
      await vm.load();
      final attempt = await vm.pay('a3');
      expect(attempt?.kind, PaymentOutcome.failed);
      expect(attempt?.message, 'Rezervasyon süresi doldu.');
      verify(() => repo.list(status: 'active')).called(1);
    });
  });

  test('ödeme son tarihine kalan saat yukarı yuvarlanır', () async {
    final vm = build();
    expect(vm.hoursLeft(apps[2]), 23);
    clock.advance(const Duration(days: 1));
    expect(vm.hoursLeft(apps[2]), 0);
    expect(vm.hoursLeft(apps[0]), isNull);
  });

  test('iptal başarılı → durum güncellenir, aktiften düşer', () async {
    when(() => repo.cancel('a1')).thenAnswer((_) async => const Success(CancelResult(couponAmount: 100)));
    final vm = build();
    await vm.load();
    expect(await vm.cancel('a1'), isNull);
    expect(vm.visible.map((a) => a.id), ['a2', 'a3']);
    expect(vm.activeCount, 2);
    expect(vm.openTicketId, isNull);
    final cancelled = vm.state.dataOrNull!.firstWhere((a) => a.id == 'a1');
    expect(cancelled.status, ApplicationStatus.cancelled);
    expect(cancelled.couponAmount, 100);
    expect(cancelled.canCancel, isFalse);
  });

  test('iptal hatası döner, liste değişmez', () async {
    when(() => repo.cancel('a2')).thenAnswer((_) async => const Failure(ForbiddenException()));
    final vm = build();
    await vm.load();
    expect(await vm.cancel('a2'), isA<ForbiddenException>());
    expect(vm.visible, hasLength(3));
    expect(vm.isBusy('a2'), isFalse);
  });

  test('aktif başvuru yoksa ViewEmpty', () async {
    when(() => repo.list(status: any(named: 'status'))).thenAnswer((_) async => Success([apps[3]]));
    final vm = build();
    await vm.load();
    expect(vm.state, isA<ViewEmpty<List<Application>>>());
    expect(vm.activeCount, 0);
  });
}
