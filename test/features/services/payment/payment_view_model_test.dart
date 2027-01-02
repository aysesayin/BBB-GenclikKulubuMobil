import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/payment.dart';
import 'package:bbb_genclik_kulubu_app/data/services/cart_payment_launcher.dart';
import 'package:bbb_genclik_kulubu_app/features/services/payment/view_model/payment_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'payment_fakes.dart';

const _valid = CardDraft(number: '4543 6002 9910 0712', expiry: '12/30', cvv: '123', holder: '  Ayşe Yılmaz ');

void main() {
  late FakePaymentRepository repo;
  late List<Duration> waits;

  PaymentViewModel build({num? amount = 120}) => PaymentViewModel(
    repo,
    request: PaymentRequest(registrationId: 'k1', amount: amount, title: 'Yüzme'),
    now: () => DateTime(2026, 12, 5),
    wait: (d) async => waits.add(d),
  );

  /// Formu gönderip bankaya kadar getirir.
  Future<PaymentViewModel> atBank() async {
    final vm = build();
    expect(await vm.submit(_valid), isNull);
    expect(vm.phase, PaymentPhase.bank);
    return vm;
  }

  setUp(() {
    repo = FakePaymentRepository();
    waits = [];
  });

  group('tutar', () {
    test('çağıran tutarı verdiyse ön bilgi yine okunur, tutar değişmez', () async {
      repo.summaryResult = const Success(PaymentSummary(amount: 99));
      final vm = build();
      expect(await vm.init(), isNull);
      expect(repo.summaries, ['k1']);
      expect(vm.amount, 120);
    });

    test('tutar yoksa hizmet bedeli sorulur; kayıt ödeme beklemiyorsa ekran gerekçeyle kapanır', () async {
      final vm = build(amount: null);
      final loading = vm.init();
      expect(vm.loadingAmount, isTrue);
      expect(await loading, isNull);
      expect((vm.amount, vm.loadingAmount), (120, false));
      expect(repo.summaries, ['k1']);

      repo.summaryResult = const Success(PaymentSummary(amount: 75, balanceDeduction: 25));
      final withBalance = build(amount: null);
      await withBalance.init();
      expect((withBalance.amount, withBalance.balanceDeduction), (75, 25));

      repo.summaryResult = const Failure(NotFoundException(serverMessage: 'Kayıt ödeme beklemiyor.'));
      final end = await build(amount: null).init();
      expect((end?.reason, end?.serverMessage, end?.outcome), (PaymentEndReason.closed, 'Kayıt ödeme beklemiyor.', PaymentOutcome.failed));
    });

    test('tutar sorulamazsa (ağ) ödeme engellenmez', () async {
      repo.summaryResult = const Failure(NetworkException());
      final vm = build(amount: null);
      expect(await vm.init(), isNull);
      expect((vm.amount, vm.loadingAmount), (null, false));
    });
  });

  group('ödeme öncesi onaylar', () {
    const a = PaymentConsent(id: 'm1', title: 'Ön bilgilendirme', body: '<p>1</p>');
    const b = PaymentConsent(id: 'm2', title: 'Sözleşme', body: '<p>2</p>');
    const b2 = PaymentConsent(id: 'm2-yeni', title: 'Sözleşme', body: '<p>2+</p>');
    const missing = Failure<PaymentStart>(ValidationException(code: 'odeme.onay_eksik', serverMessage: 'Onayla'));
    const renewed = Failure<PaymentStart>(ValidationException(code: 'onay.gecersiz_metin', serverMessage: 'Sayfayı yenile'));

    test('yayında metin yoksa ya da alınamazsa (404, ağ) ödeme eskisi gibi', () async {
      for (final r in <ApiResult<List<PaymentConsent>>>[
        const Success([]),
        const Failure(NotFoundException()),
        const Failure(NetworkException()),
      ]) {
        repo.consentResults = [r];
        final vm = build();
        await vm.init();
        expect((vm.consents.items.isEmpty, vm.canPay, vm.notice, vm.error), (true, true, null, null));
        await vm.submit(_valid);
        expect(vm.phase, PaymentPhase.bank);
      }
      expect(repo.sentConsentIds, everyElement(isEmpty));
    });

    test('yüklenirken ve hepsi işaretlenmeden ödeme başlamaz; onaylananlar istekle gider', () async {
      repo.consentResults = [
        const Success([a, b]),
      ];
      final vm = build();
      final loading = vm.init();
      expect(vm.canPay, isFalse);
      await loading;
      expect(repo.consentRequests.single, same(vm.request));
      vm.acceptConsent('m1', value: true);
      expect(vm.canPay, isFalse);
      await vm.submit(_valid);
      expect(repo.starts, isEmpty);
      vm.acceptConsent('m2', value: true);
      expect(vm.canPay, isTrue);
      vm.acceptConsent('m2', value: false);
      expect(vm.canPay, isFalse);
      vm.acceptConsent('m2', value: true);
      await vm.submit(_valid);
      expect(repo.sentConsentIds.single, ['m1', 'm2']);
      expect(vm.phase, PaymentPhase.bank);
    });

    test('onay.gecersiz_metin: liste yeniden istenir, kutular sıfırlanır, not kart yazılırken kalır; kayıt sorgulanmaz', () async {
      repo
        ..consentResults = [
          const Success([a, b]),
          const Success([a, b2]),
        ]
        ..startResult = renewed;
      final vm = build();
      await vm.init();
      vm
        ..acceptConsent('m1', value: true)
        ..acceptConsent('m2', value: true);
      expect(await vm.submit(_valid), isNull);
      expect((vm.phase, vm.notice, vm.error, vm.canPay), (PaymentPhase.form, PaymentNotice.consentRenewed, null, false));
      expect([for (final c in vm.consents.items) c.id], ['m1', 'm2-yeni']);
      expect(vm.consents.acceptedIds, isEmpty);
      expect(repo.summaries, ['k1'], reason: 'yalnız açılıştaki ön bilgi');
      vm.edited(_valid);
      expect(vm.notice, PaymentNotice.consentRenewed);

      repo.startResult = const Success(PaymentStart(kind: PaymentStartKind.free));
      vm
        ..acceptConsent('m1', value: true)
        ..acceptConsent('m2-yeni', value: true);
      expect((await vm.submit(_valid))?.reason, PaymentEndReason.paid);
      expect(repo.sentConsentIds.last, ['m1', 'm2-yeni']);
      expect(vm.notice, isNull);
    });

    test('odeme.onay_eksik: metinler ekran açıkken yayımlandı; alınamazsa "tekrar dene" ile yüklenir (aidatta da)', () async {
      const target = DuesTarget(athleteId: 'spr-1', months: ['2026-11-01']);
      repo
        ..consentResults = [
          const Success([]),
          const Failure(NetworkException()),
          const Success([a]),
        ]
        ..startResult = missing;
      final vm = PaymentViewModel(repo, request: const PaymentRequest.dues(target, amount: 600), now: () => DateTime(2026, 12, 5));
      await vm.init();
      await vm.submit(_valid);
      expect((vm.phase, vm.notice), (PaymentPhase.form, PaymentNotice.consentLoadFailed));
      await vm.reloadConsents();
      expect((vm.notice, vm.consents.items.single.id, vm.canPay), (PaymentNotice.consentMissing, 'm1', false));
      repo.startResult = const Success(PaymentStart(kind: PaymentStartKind.free));
      vm.acceptConsent('m1', value: true);
      await vm.submit(_valid);
      expect(repo.sentConsentIds, [
        <String>[],
        ['m1'],
      ]);
      expect(repo.duesStarts, hasLength(2));
    });
  });

  group('aidat', () {
    const target = DuesTarget(athleteId: 'spr-1', months: ['2026-11-01', '2026-12-01']);
    PaymentViewModel dues() => PaymentViewModel(
      repo,
      request: const PaymentRequest.dues(target, amount: 1200),
      now: () => DateTime(2026, 12, 5),
      wait: (d) async => waits.add(d),
    );

    test('aidat ucuna sporcu ve aylarla gider; banka dönüşünde sonuç aynı yoldan gelir', () async {
      final vm = dues();
      expect(await vm.init(), isNull);
      expect(vm.amount, 1200);
      expect(await vm.submit(_valid), isNull);
      expect(repo.starts, isEmpty);
      expect(repo.duesStarts.single.$1, same(target));
      expect(vm.phase, PaymentPhase.bank);
      repo.statuses.add(const Success(PaymentState.completed));
      expect((await vm.bankReturned())?.reason, PaymentEndReason.paid);
      expect(repo.summaries, isEmpty);
    });

    test('ödeme kapalıysa ekran koduyla kapanır; başka hatada form kalır ve kayıt sorulmaz', () async {
      repo.startResult = const Failure(ValidationException(code: 'aidat.odeme_kapali', serverMessage: 'Kapalı.'));
      final end = await dues().submit(_valid);
      expect((end?.reason, end?.code, end?.serverMessage), (PaymentEndReason.closed, PaymentViewModel.duesClosedCode, 'Kapalı.'));

      repo.startResult = const Failure(ValidationException(code: 'aidat.sira_atlandi', serverMessage: 'Önce Kasım.'));
      final vm = dues();
      expect(await vm.submit(_valid), isNull);
      expect((vm.phase, vm.error?.serverMessage), (PaymentPhase.form, 'Önce Kasım.'));
      expect(repo.summaries, isEmpty);
    });

    test('3D\'den erken çıkılan deneme bu arada tamamlandıysa ikinci çekim yapılmaz, ödendi sayılır', () async {
      final vm = dues();
      await vm.submit(_valid);
      await vm.bankClosed();
      expect(vm.phase, PaymentPhase.form);
      repo
        ..startResult = const Failure(ValidationException(code: 'aidat.odenemez'))
        ..statuses.add(const Success(PaymentState.completed));
      expect((await vm.submit(_valid))?.reason, PaymentEndReason.paid);
    });
  });

  group('form', () {
    test('doğrulama: boş form üç alanda hata; ad isteğe bağlı ama 60 karakteri aşamaz; Amex CVV 4 hane', () {
      final vm = build();
      expect(vm.validate(const CardDraft()), {CardField.number: 'number', CardField.expiry: 'expiry', CardField.cvv: 'cvv:3'});
      expect(vm.validate(_valid), isEmpty);
      expect(vm.validate(CardDraft(number: _valid.number, expiry: '12/30', cvv: '123', holder: 'A' * 61)), {CardField.holder: 'holder'});
      expect(vm.validate(const CardDraft(number: '3782 822463 10005', expiry: '12/30', cvv: '123')), {CardField.cvv: 'cvv:4'});
      expect(vm.validate(const CardDraft(number: '4543 6002 9910 0712', expiry: '11/26', cvv: '123')), {CardField.expiry: 'expiry'});
    });

    test('geçersiz form gönderilmez; hatalar ilk denemeden sonra canlı güncellenir', () async {
      final vm = build();
      vm.edited(const CardDraft(number: '4'));
      expect(vm.errors, isEmpty, reason: 'denemeden önce hata gösterilmez');

      expect(await vm.submit(const CardDraft(number: '4543 6002 9910 0713', expiry: '12/30', cvv: '123')), isNull);
      expect((vm.tried, vm.phase), (true, PaymentPhase.form));
      expect(vm.errors, {CardField.number: 'number'});
      expect(repo.starts, isEmpty);

      vm.edited(_valid);
      expect(vm.errors, isEmpty);
    });

    test('gönderim: rakamlar, ay/yıl (2000+), kırpılmış ad; yanıt gelince alanlar silinir; ara sayfaya POST', () async {
      final vm = build();
      var sent = 0;
      final submitting = vm.submit(_valid, onSent: () => sent++);
      expect((vm.phase, vm.busy), (PaymentPhase.starting, true));
      expect(await submitting, isNull);
      expect(sent, 1);

      final (id, card) = repo.starts.single;
      expect((id, card.number, card.expiryMonth, card.expiryYear, card.cvv, card.holder), ('k1', '4543600299100712', 12, 2030, '123', 'Ayşe Yılmaz'));

      final page = vm.bankPage!;
      expect(page.uri.toString(), '${ApiConfig.liveSiteUrl}/odeme/3d/GK1');
      expect(page.body, {'anahtar': 'anahtar-1'});
      expect((vm.phase, vm.tried), (PaymentPhase.bank, false));
      expect(vm.errors, isEmpty);
      expect(await vm.submit(_valid), isNull, reason: 'banka açıkken ikinci gönderim yok');
      expect(repo.starts, hasLength(1));
    });

    test('ad boşsa gönderilmez (null)', () async {
      await build().submit(const CardDraft(number: '4543600299100712', expiry: '1230', cvv: '123', holder: '   '));
      expect(repo.starts.single.$2.holder, isNull);
    });

    test('sunucunun kart hatası ilgili alana düşer (CVV hane sayısıyla); alan değişince silinir', () async {
      repo.startResult = const Failure(ValidationException(code: 'kart.cvv_gecersiz', serverMessage: 'CVV geçersiz.'));
      final vm = build();
      var sent = 0;
      expect(await vm.submit(_valid, onSent: () => sent++), isNull);
      expect((vm.phase, vm.error, sent), (PaymentPhase.form, null, 1));
      expect(vm.errors, {CardField.cvv: 'cvv:3'});
      expect(repo.summaries, isEmpty, reason: 'kart hatasında kaydın durumu sorulmaz');

      vm.edited(_valid);
      expect(vm.errors, isEmpty);
    });

    test('başlatılamadı, kayıt hâlâ ödeme bekliyor → form + genel hata', () async {
      repo.startResult = const Failure(ConflictException(code: 'pos.bulunamadi', serverMessage: 'Ödeme şu an alınamıyor.'));
      final vm = build();
      expect(await vm.submit(_valid), isNull);
      expect((vm.phase, vm.error?.serverMessage), (PaymentPhase.form, 'Ödeme şu an alınamıyor.'));
      expect(repo.summaries, ['k1']);
      vm.edited(_valid);
      expect(vm.error, isNull);
    });

    test('başlatılamadı, kayıt artık ödeme beklemiyor → ekran gerekçeyle kapanır', () async {
      repo
        ..startResult = const Failure(ConflictException(code: 'pos.bulunamadi', serverMessage: 'Kayıt kapandı.'))
        ..summaryResult = const Failure(NotFoundException());
      final end = await build().submit(_valid);
      expect((end?.reason, end?.serverMessage), (PaymentEndReason.closed, 'Kayıt kapandı.'));
    });

    test('önceki deneme bu arada tamamlandıysa ikinci başlatma reddi ödeme alındı sayılır', () async {
      final vm = await atBank();
      repo.statuses.addAll([const Success(PaymentState.pending), const Success(PaymentState.pending)]);
      expect(await vm.bankClosed(), isNull);
      expect((vm.phase, vm.notice), (PaymentPhase.form, PaymentNotice.bankIncomplete));

      repo
        ..startResult = const Failure(ConflictException(code: 'kayit.odeme_bekliyor'))
        ..summaryResult = const Failure(NotFoundException())
        ..statuses.add(const Success(PaymentState.completed));
      expect((await vm.submit(_valid))?.reason, PaymentEndReason.paid);
    });
  });

  group('başlatma sonucu', () {
    test('ücretsiz → ödendi; 3D\'siz tamamlandı → durum sorulur', () async {
      repo.startResult = const Success(PaymentStart(kind: PaymentStartKind.free));
      expect((await build().submit(_valid))?.reason, PaymentEndReason.paid);
      expect(repo.statusChecks, isEmpty);

      repo
        ..startResult = const Success(PaymentStart(kind: PaymentStartKind.completed, paymentId: 'p2'))
        ..statuses.add(const Success(PaymentState.completed));
      expect((await build().submit(_valid))?.reason, PaymentEndReason.paid);
      expect(repo.statusChecks, ['p2']);
    });

    test('YONLENDIR → banka adresi GET; bozuk adres → form + not', () async {
      repo.startResult = const Success(PaymentStart(kind: PaymentStartKind.redirect, paymentId: 'p3', redirectUrl: 'https://pos.example.test/3d'));
      final vm = build();
      await vm.submit(_valid);
      expect((vm.bankPage?.uri.toString(), vm.bankPage?.body), ('https://pos.example.test/3d', null));

      repo.startResult = const Success(PaymentStart(kind: PaymentStartKind.redirect, paymentId: 'p3', redirectUrl: 'bozuk'));
      final broken = build();
      expect(await broken.submit(_valid), isNull);
      expect((broken.phase, broken.notice, broken.bankPage), (PaymentPhase.form, PaymentNotice.bankPageFailed, null));
    });
  });

  group('banka dönüşü', () {
    test('dönüş → artan aralıkla yoklama; tamamlandı → ödendi', () async {
      final vm = await atBank();
      repo.statuses.addAll([const Success(PaymentState.pending), const Success(PaymentState.completed)]);
      final end = await vm.bankReturned();
      expect((end?.reason, end?.outcome), (PaymentEndReason.paid, PaymentOutcome.success));
      expect(repo.statusChecks, ['p1', 'p1']);
      expect(waits, [const Duration(seconds: 1)]);
      expect(vm.bankPage, isNull);
    });

    test('BASARISIZ → kayıt kapandı (yeniden kaydol); iade → refunded', () async {
      var vm = await atBank();
      repo.statuses.add(const Success(PaymentState(PaymentStatus.failed, rejection: PaymentRejection.bankDeclined)));
      final end = await vm.bankReturned();
      expect((end?.reason, end?.outcome), (PaymentEndReason.expired, PaymentOutcome.failed));

      vm = await atBank();
      repo.statuses.add(const Success(PaymentState(PaymentStatus.refunded)));
      expect((await vm.bankReturned())?.reason, PaymentEndReason.refunded);
    });

    test('sonuç gelmezse 6 yoklamadan sonra "bekleniyor" (1+2+3+4+5 sn); okunamayan durum beklemede sayılır', () async {
      final vm = await atBank();
      repo.statuses.add(const Failure(NetworkException()));
      final end = await vm.bankReturned();
      expect((end?.reason, end?.outcome), (PaymentEndReason.pending, PaymentOutcome.pending));
      expect(repo.statusChecks, hasLength(PaymentViewModel.maxPolls));
      expect(waits, [for (var i = 1; i < PaymentViewModel.maxPolls; i++) Duration(seconds: i)]);
    });

    test('3D\'den çıkış: 2 kısa yoklama; sonuç yoksa form + not (yeniden denenebilir); bankaya ulaştıysa sonuç', () async {
      var vm = await atBank();
      expect(await vm.bankClosed(), isNull);
      expect((vm.phase, vm.notice, repo.statusChecks.length), (PaymentPhase.form, PaymentNotice.bankIncomplete, PaymentViewModel.closedPolls));
      vm.edited(_valid);
      expect(vm.notice, isNull);

      vm = await atBank();
      repo.statuses.add(const Success(PaymentState.completed));
      expect((await vm.bankClosed())?.reason, PaymentEndReason.paid);
    });

    test('banka sayfası açılamadı: tek yoklama; sonuç yoksa form + not', () async {
      final vm = await atBank();
      expect(await vm.bankFailed(), isNull);
      expect((vm.phase, vm.notice, repo.statusChecks.length), (PaymentPhase.form, PaymentNotice.bankPageFailed, 1));
      expect(await vm.bankReturned(), isNull, reason: 'banka adımı kapandıktan sonra gelen dönüş yok sayılır');
    });

    test('banka siteye döndükten sonra çıkış: tahsilat sürüyor olabilir → tam yoklama, sonuç yoksa "bekleniyor"', () async {
      var vm = await atBank();
      vm.bankReplied();
      final end = await vm.bankClosed();
      expect((end?.reason, end?.outcome), (PaymentEndReason.pending, PaymentOutcome.pending));
      expect(vm.notice, isNull, reason: '"tahsilat yapılmadı" denmez, ikinci deneme açılmaz');
      expect(repo.statusChecks, hasLength(PaymentViewModel.maxPolls));

      // Dönüşten sonra sayfa hatası da aynı: önce tam yoklama.
      repo.statusChecks.clear();
      vm = await atBank();
      vm.bankReplied();
      repo.statuses.addAll([const Success(PaymentState.pending), const Success(PaymentState.completed)]);
      expect((await vm.bankFailed())?.reason, PaymentEndReason.paid);
    });

    test('dönüş bayrağı yeni banka sayfasında sıfırlanır; banka adımı dışında yok sayılır', () async {
      final vm = build();
      vm.bankReplied();
      expect(await vm.submit(_valid), isNull);
      expect(await vm.bankClosed(), isNull);
      expect((vm.phase, vm.notice, repo.statusChecks.length), (PaymentPhase.form, PaymentNotice.bankIncomplete, PaymentViewModel.closedPolls));
    });
  });

  group('banka reddi ve yeniden deneme', () {
    final until = DateTime(2026, 12, 5, 0, 15);
    PaymentState rejected({PaymentRejection? r = PaymentRejection.bankDeclined, DateTime? hold, bool retryable = true}) =>
        PaymentState(PaymentStatus.pending, retryable: retryable, rejection: r, holdUntil: hold);

    test('reddedildi, yer tutuluyor → yoklama durur; neden, son an ve kalan süre; ekran kapanmaz', () async {
      final vm = await atBank();
      repo.statuses.addAll([const Success(PaymentState.pending), Success(rejected(hold: until))]);
      expect(await vm.bankReturned(), isNull);
      expect(repo.statusChecks, hasLength(2), reason: 'red gelince yoklama durur');
      expect((vm.phase, vm.rejection, vm.holdUntil), (PaymentPhase.rejected, PaymentRejection.bankDeclined, until));
      expect(vm.holdLeft, const Duration(minutes: 15));
      expect(vm.busy, isFalse);
      expect(await vm.submit(_valid), isNull, reason: 'red ekranında form gönderilmez');
      expect(repo.starts, hasLength(1));
    });

    test('"Başka kartla dene": aynı kayıtla yeniden başlatılır, durum son başlatmanın odemeId\'siyle sorulur', () async {
      final vm = await atBank();
      repo.statuses.add(Success(rejected(hold: until)));
      await vm.bankReturned();
      vm.retry();
      expect((vm.phase, vm.rejection), (PaymentPhase.form, null));
      expect(vm.holdUntil, until, reason: 'süre redle uzamaz; son an aynı');

      repo.startResult = const Success(PaymentStart(kind: PaymentStartKind.bankForm, paymentId: 'p9', attemptNo: 'GK2', pageKey: 'anahtar-2'));
      expect(await vm.submit(_valid), isNull);
      expect(repo.starts.map((s) => s.$1), ['k1', 'k1']);
      repo.statuses.add(const Success(PaymentState.completed));
      expect((await vm.bankReturned())?.reason, PaymentEndReason.paid);
      expect(repo.statusChecks.last, 'p9');
    });

    test('süresiz kayıt (rezervasyonBitis yok): sayaç yok, yeniden denenebilir', () async {
      final vm = await atBank();
      repo.statuses.add(Success(rejected(r: null)));
      expect(await vm.bankReturned(), isNull);
      expect((vm.phase, vm.rejection, vm.holdUntil, vm.holdLeft), (PaymentPhase.rejected, PaymentRejection.other, null, null));
      expect(vm.holdExpired(), isNull, reason: 'süresiz kayıt kendiliğinden kapanmaz');
    });

    test('reddedildi, süre doldu (yenidenDenenebilir: false) → BASARISIZ gibi kapanır', () async {
      final vm = await atBank();
      repo.statuses.add(Success(rejected(retryable: false)));
      expect((await vm.bankReturned())?.reason, PaymentEndReason.expired);
      expect(repo.statusChecks, hasLength(1));
    });

    test('red ekranında sayaç sıfırlanınca kayıt kapanır; süre dolmadan yok sayılır', () async {
      var clock = DateTime(2026, 12, 5);
      final vm = PaymentViewModel(repo, request: const PaymentRequest(registrationId: 'k1', amount: 120), now: () => clock, wait: (_) async {});
      await vm.submit(_valid);
      repo.statuses.add(Success(rejected(hold: until)));
      await vm.bankReturned();
      expect(vm.holdExpired(), isNull);
      clock = until;
      expect(vm.holdLeft, Duration.zero);
      expect(vm.holdExpired()?.reason, PaymentEndReason.expired);
    });

    test('3D\'siz POS reddi (422 odeme.red_*): form açık kalır, neden satır içinde; kayıt durumu sorulmaz', () async {
      repo.startResult = const Failure(ValidationException(code: 'odeme.red_kart_3d_kayitli_degil', serverMessage: 'ham'));
      final vm = build();
      var sent = 0;
      expect(await vm.submit(_valid, onSent: () => sent++), isNull);
      expect((vm.phase, vm.rejection, vm.error, sent), (PaymentPhase.form, PaymentRejection.cardNot3dEnrolled, null, 1));
      expect(repo.summaries, isEmpty);

      vm.edited(_valid);
      expect(vm.rejection, PaymentRejection.cardNot3dEnrolled, reason: 'neden bir sonraki gönderime kadar görünür');
      repo.startResult = const Failure(ValidationException(code: 'odeme.red_yeni_bir_tur'));
      await vm.submit(_valid);
      expect(vm.rejection, PaymentRejection.other, reason: 'bilinmeyen tür → genel metin');
      expect(repo.starts, hasLength(2));
    });

    test('422 kayit.rezervasyon_doldu → süre doldu, yeniden kaydol (kayıt durumu sorulmadan)', () async {
      repo.startResult = const Failure(ValidationException(code: 'kayit.rezervasyon_doldu', serverMessage: 'Ödeme süresi doldu.'));
      final end = await build().submit(_valid);
      expect((end?.reason, end?.outcome), (PaymentEndReason.expired, PaymentOutcome.failed));
      expect(repo.summaries, isEmpty);
    });

    test('422 kayit.kardes_odemesi_once → ekran sunucunun gerekçesiyle kapanır (önce öteki kayıt), kayıt sorulmaz', () async {
      const why = 'Kardeş indirimi Yüzme kaydına bağlı. Önce o kaydın ödemesini tamamlayın.';
      repo.startResult = const Failure(ValidationException(code: PaymentResult.siblingFirstCode, serverMessage: why));
      final end = await build().submit(_valid);
      expect(
        (end?.reason, end?.outcome, end?.serverMessage, end?.code),
        (PaymentEndReason.siblingFirst, PaymentOutcome.failed, why, PaymentResult.siblingFirstCode),
      );
      expect(repo.summaries, isEmpty);
      expect(const PaymentResult(PaymentOutcome.failed, code: PaymentResult.siblingFirstCode).siblingFirst, isTrue);
    });
  });

  group('BankPage.isReturn', () {
    const site = ApiConfig.liveSiteUrl;

    test('yalnız sitenin /odeme sonuç sayfası', () {
      expect(BankPage.isReturn(Uri.parse('$site/odeme?deneme=GK1')), isTrue);
      expect(BankPage.isReturn(Uri.parse('$site/odeme/')), isTrue);
      expect(BankPage.isReturn(Uri.parse('$site/odeme/donus/GK1')), isFalse, reason: 'dönüş rotası sitede işlenmeli');
      expect(BankPage.isReturn(Uri.parse('$site/odeme/3d/GK1')), isFalse);
      expect(BankPage.isReturn(Uri.parse('https://pos.example.test/odeme')), isFalse);
      final http = Uri.parse(site).replace(scheme: 'http');
      expect(BankPage.isReturn(http.replace(path: '/odeme')), isFalse);
    });

    test('isCallback: yalnız sitenin /odeme/donus rotası (tahsilat adımı)', () {
      expect(BankPage.isCallback(Uri.parse('$site/odeme/donus/GK1')), isTrue);
      expect(BankPage.isCallback(Uri.parse('$site/odeme/donus')), isTrue);
      expect(BankPage.isCallback(Uri.parse('$site/odeme/donusler')), isFalse);
      expect(BankPage.isCallback(Uri.parse('$site/odeme/3d/GK1')), isFalse);
      expect(BankPage.isCallback(Uri.parse('$site/odeme?deneme=GK1')), isFalse);
      expect(BankPage.isCallback(Uri.parse('https://pos.example.test/odeme/donus/GK1')), isFalse);
    });

    test('kart verisi metne dökülmez', () {
      expect('$_valid', isNot(contains('4543')));
      expect('${const CardInput(number: '4543600299100712', expiryMonth: 1, expiryYear: 2030, cvv: '123')}', isNot(contains('4543')));
    });
  });
}
