import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application_details.dart';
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
    when(() => repo.refundRequests()).thenAnswer((_) async => const Success([]));
  });

  group('bekleme listesi teklifleri', () {
    final open = WaitlistOffer(id: 't1', applicationId: 'a9', title: 'Yüzme Kursu', place: 'Fethiye', deadline: kNow.add(const Duration(hours: 3)));
    final expired = WaitlistOffer(id: 't2', applicationId: 'a8', title: 'Tenis', deadline: kNow.subtract(const Duration(minutes: 1)));

    test('Devam eden ve Yedekte sekmelerinde (site gibi), süresi geçmemiş teklifler', () async {
      when(() => repo.offers()).thenAnswer((_) async => Success([open, expired]));
      final vm = build();
      await vm.load();
      expect(vm.offers.map((o) => o.id), ['t1']);
      vm.setTab(ApplicationsTab.reserve);
      expect(vm.offers.map((o) => o.id), ['t1']);
      vm.setTab(ApplicationsTab.past);
      expect(vm.offers, isEmpty);
      vm.setTab(ApplicationsTab.cancelRefund);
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

  test('Devam eden sekmesi: açık başvurular, sayılar ve ilk bilet açık; liste bir kez okunur', () async {
    final vm = build();
    await vm.load();
    expect(vm.visible.map((a) => a.id), ['a1', 'a2', 'a3']);
    expect(vm.counts, {ApplicationsTab.active: 3, ApplicationsTab.reserve: 0, ApplicationsTab.past: 1, ApplicationsTab.incomplete: 0, ApplicationsTab.cancelRefund: 1});
    expect(vm.openTicketId, 'a1');
    vm.setTab(ApplicationsTab.past);
    expect(vm.visible.map((a) => a.id), ['a4']);
    vm.setTab(ApplicationsTab.cancelRefund);
    expect(vm.visible.map((a) => a.id), ['a5']);
    verify(() => repo.list()).called(1);
  });

  group('site gibi dört sekme', () {
    final all = [
      const Application(id: 'k1', title: 'Onaylı', status: ApplicationStatus.approved),
      const Application(id: 'k2', title: 'Belge', status: ApplicationStatus.documentReview),
      const Application(id: 'k3', title: 'Yedek', status: ApplicationStatus.waitlist),
      const Application(id: 'k4', title: 'Bitti', status: ApplicationStatus.attended),
      const Application(id: 'k5', title: 'Bıraktı', status: ApplicationStatus.left),
      const Application(id: 'k6', title: 'İptal', status: ApplicationStatus.cancelled),
      const Application(id: 'k7', title: 'İadeli', status: ApplicationStatus.approved),
      const Application(
        id: 'k8',
        title: 'Talep bekliyor',
        status: ApplicationStatus.approved,
        cancelRequest: CancelRequest(id: 'r', status: CancelRequestStatus.pending),
      ),
      const Application(id: 'k9', title: 'Bilinmiyor'),
    ];

    test('her kayıt tek sekmede: iade açılan kayıt İptal ve iadeler\'e, talep bekliyorsa yerinde kalır', () async {
      when(() => repo.list(status: any(named: 'status'))).thenAnswer((_) async => Success(all));
      when(() => repo.refundRequests()).thenAnswer(
        (_) async => const Success([
          RefundRequest(registrationId: 'k7', status: RequestStatus.completed, requested: 400),
          RefundRequest(registrationId: 'k8', status: RequestStatus.pending, requested: 200),
        ]),
      );
      final vm = build();
      await vm.load();
      List<String> ids(ApplicationsTab t) {
        vm.setTab(t);
        return [for (final a in vm.visible) a.id];
      }

      expect(ids(ApplicationsTab.active), ['k1', 'k2', 'k8', 'k9']);
      expect(ids(ApplicationsTab.reserve), ['k3']);
      expect(ids(ApplicationsTab.past), ['k4', 'k5']);
      expect(ids(ApplicationsTab.cancelRefund), ['k6', 'k7']);
      expect(vm.refundOf(all[6])?.requested, 400);
      expect(vm.refundOf(all[0]), isNull);
    });

    test('iade listesi alınamazsa ana liste yine görünür', () async {
      when(() => repo.list(status: any(named: 'status'))).thenAnswer((_) async => Success(all));
      when(() => repo.refundRequests()).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = build();
      await vm.load();
      expect(vm.counts[ApplicationsTab.cancelRefund], 1);
      expect(vm.visible, hasLength(5));
    });
  });

  group('hizmet türü ve kişi süzgeci', () {
    final all = [
      const Application(id: 'h1', title: 'Yüzme', status: ApplicationStatus.approved, category: 'Yüzme Kursu'),
      const Application(id: 'h2', title: 'Çocuk yüzme', status: ApplicationStatus.approved, category: 'Yüzme Kursu', forChild: true),
      const Application(id: 'h3', title: 'Tenis', status: ApplicationStatus.attended, category: 'Spor Okulu', forChild: true),
      const Application(id: 'h4', title: 'Konser', status: ApplicationStatus.cancelled, category: 'Çocuk Etkinliği'),
    ];

    setUp(() => when(() => repo.list(status: any(named: 'status'))).thenAnswer((_) async => Success(all)));

    test('seçenekler Türkçe sırayla; süzgeç sayıları değiştirir', () async {
      final vm = build();
      await vm.load();
      expect(vm.categories, ['Çocuk Etkinliği', 'Spor Okulu', 'Yüzme Kursu']);
      expect((vm.showCategoryFilter, vm.showPersonFilter), (true, true));

      vm.setCategory('Yüzme Kursu');
      expect(vm.counts, {ApplicationsTab.active: 2, ApplicationsTab.reserve: 0, ApplicationsTab.past: 0, ApplicationsTab.incomplete: 0, ApplicationsTab.cancelRefund: 0});
      vm.setPerson(ApplicationsPerson.children);
      expect(vm.visible.map((a) => a.id), ['h2']);
      vm.setPerson(ApplicationsPerson.me);
      expect(vm.visible.map((a) => a.id), ['h1']);
      vm.setCategory(null);
      expect(vm.counts[ApplicationsTab.cancelRefund], 1);
      expect(vm.counts[ApplicationsTab.past], 0);
    });

    test('tek hizmet türü / çocuk kaydı yoksa süzgeç gösterilmez; kaybolan hizmet türü seçimi sıfırlanır', () async {
      final vm = build();
      await vm.load();
      vm.setCategory('Spor Okulu');
      when(() => repo.list(status: any(named: 'status'))).thenAnswer((_) async => Success([all[0], all[3]]));
      await vm.load();
      expect(vm.category, isNull);
      expect(vm.showPersonFilter, isFalse);
      when(() => repo.list(status: any(named: 'status'))).thenAnswer((_) async => Success([all[0]]));
      await vm.load();
      expect(vm.showCategoryFilter, isFalse);
    });
  });

  group('Tamamlanmayanlar', () {
    const half = Application(id: 'y1', title: 'Yarım', status: ApplicationStatus.paymentIncomplete, canCancel: false);

    test('yalnız böyle başvuru varken görünür; iptal sayılmaz', () async {
      final vm = build();
      await vm.load();
      expect(vm.tabs, isNot(contains(ApplicationsTab.incomplete)));

      when(() => repo.list(status: any(named: 'status'))).thenAnswer((_) async => Success([...apps, half]));
      await vm.load();
      expect(vm.tabs, ApplicationsTab.values);
      expect((vm.counts[ApplicationsTab.incomplete], vm.counts[ApplicationsTab.cancelRefund]), (1, 1));
      vm.setTab(ApplicationsTab.incomplete);
      expect(vm.visible.map((a) => a.id), ['y1']);
    });

    test('para iadesi açılmışsa İptal ve iadeler\'de kalır', () async {
      when(() => repo.list(status: any(named: 'status'))).thenAnswer((_) async => const Success([half]));
      when(() => repo.refundRequests()).thenAnswer(
        (_) async => const Success([RefundRequest(registrationId: 'y1', status: RequestStatus.pending, requested: 100)]),
      );
      final vm = build();
      await vm.load();
      expect(vm.tabs, isNot(contains(ApplicationsTab.incomplete)));
      expect(vm.counts[ApplicationsTab.cancelRefund], 1);
    });

    test('bağlantı açtıysa kayıt yokken de görünür', () async {
      final tab = ApplicationsTab.fromQuery('tamamlanmayan');
      final vm = ApplicationsViewModel(repo, payment: payment, now: clock.call, initialTab: tab);
      await vm.load();
      expect(vm.tab, ApplicationsTab.incomplete);
      expect(vm.tabs, contains(ApplicationsTab.incomplete));
    });
  });

  test('bağlantıdaki sekme (?durum=) site değerleriyle', () async {
    expect(ApplicationsTab.fromQuery('aktif'), ApplicationsTab.active);
    expect(ApplicationsTab.fromQuery('yedek'), ApplicationsTab.reserve);
    expect(ApplicationsTab.fromQuery('gecmis'), ApplicationsTab.past);
    expect(ApplicationsTab.fromQuery('iptal-iade'), ApplicationsTab.cancelRefund);
    expect(ApplicationsTab.fromQuery('bilinmeyen'), ApplicationsTab.active);
    expect(ApplicationsTab.fromQuery(null), ApplicationsTab.active);

    final vm = ApplicationsViewModel(repo, payment: payment, now: clock.call, initialTab: ApplicationsTab.cancelRefund);
    await vm.load();
    expect(vm.tab, ApplicationsTab.cancelRefund);
    expect(vm.visible.map((a) => a.id), ['a5']);
    expect(vm.counts[ApplicationsTab.active], 3);
    verify(() => repo.list()).called(1);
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
      verify(() => repo.list()).called(2);
    });

    test('kart ekranı tutar ve adla açılır, sonucu döner; ödeme sürerken ikinci dokunuş ve iptal yok sayılır', () async {
      when(() => repo.pay('a3')).thenAnswer((_) async => const Success(CheckoutResult(orderId: 'a3', amount: 120)));
      when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.pending));
      final vm = build();
      await vm.load();
      const summary = RegistrationSummary(title: 'Kurs', details: 'Deniz (9) · Mihraplı · Sal–Per 17:00', forChild: true);
      final first = vm.pay('a3', title: 'Kurs', summary: summary);
      expect(vm.isPaying('a3'), isTrue);
      expect(await vm.pay('a3'), isNull);
      expect(await vm.cancel('a3'), isNull);
      verifyNever(() => repo.cancel(any()));
      expect((await first)?.kind, PaymentOutcome.pending);
      final request = verify(() => payment.pay(captureAny())).captured.single as PaymentRequest;
      expect((request.registrationId, request.amount, request.title), ('a3', 120, 'Kurs'));
      // Ödeme ekranının üstündeki özet kaydın ayrıntısıyla gelir.
      expect(request.summary, same(summary));
      verify(() => repo.list()).called(2);
    });

    test('banka reddi (kayıt kapandı) → gerekçe döner, liste yenilenir; vazgeçince yenilenmez', () async {
      when(() => repo.pay('a3')).thenAnswer((_) async => const Success(CheckoutResult(orderId: 'a3', amount: 120)));
      when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.failed, message: 'Reddedildi', closed: true));
      final vm = build();
      await vm.load();
      final declined = await vm.pay('a3');
      expect((declined?.kind, declined?.message, declined?.closed), (PaymentOutcome.failed, 'Reddedildi', true));
      verify(() => repo.list()).called(2);

      when(() => payment.pay(any())).thenAnswer((_) async => const PaymentResult(PaymentOutcome.cancelled));
      expect((await vm.pay('a3'))?.kind, PaymentOutcome.cancelled);
      verifyNever(() => repo.list());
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
      verify(() => repo.list()).called(1);
    });
  });

  test('iptal başarılı → durum güncellenir, İptal ve iadeler\'e geçer', () async {
    when(() => repo.cancel('a1')).thenAnswer((_) async => const Success(CancelResult(couponAmount: 100)));
    final vm = build();
    await vm.load();
    expect(await vm.cancel('a1'), isNull);
    expect(vm.visible.map((a) => a.id), ['a2', 'a3']);
    expect(vm.counts[ApplicationsTab.active], 2);
    expect(vm.counts[ApplicationsTab.cancelRefund], 2);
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

  test('hiç başvuru yoksa ViewEmpty; sekmede yoksa liste boş, sayılar durur', () async {
    when(() => repo.list(status: any(named: 'status'))).thenAnswer((_) async => Success([apps[3]]));
    final vm = build();
    await vm.load();
    expect(vm.state, isA<ViewSuccess<List<Application>>>());
    expect(vm.visible, isEmpty);
    expect(vm.counts[ApplicationsTab.past], 1);

    when(() => repo.list(status: any(named: 'status'))).thenAnswer((_) async => const Success(<Application>[]));
    await vm.load();
    expect(vm.state, isA<ViewEmpty<List<Application>>>());
  });
}
