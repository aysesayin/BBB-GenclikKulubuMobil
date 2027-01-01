import 'dart:async';

import 'package:bbb_genclik_kulubu_app/features/buan/tasks/steps/view_model/step_source.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:mocktail/mocktail.dart';

class _MockHealth extends Mock implements Health {}

/// Telefonun adım geçmişi (iOS CoreMotion, Android Recording API). iOS'ta izin sorulmadıysa ilk sorgu sorar; [grant]
/// cevabı.
class _FakeHistory extends PhoneStepHistory {
  _FakeHistory({this.state = PhoneStepHistory.authorized, this.total = 0, this.grant = true});

  int state;
  int? total;
  final bool grant;
  final asked = <DateTime>[];
  var subscribed = 0;

  @override
  Future<int> status() async => state;

  @override
  Future<void> subscribe() async => subscribed++;

  /// Telefon sayarının şu anki değeri (null: yanıt yok).
  int? raw;

  @override
  Future<int?> counter() async => raw;

  @override
  Future<int?> steps(DateTime from, DateTime to, {Duration timeout = Duration.zero}) async {
    asked.add(from);
    if (state == PhoneStepHistory.notDetermined) state = grant ? PhoneStepHistory.authorized : PhoneStepHistory.denied;
    return state == PhoneStepHistory.authorized ? total : null;
  }
}

/// Health Connect'te bir uygulamanın yazdığı adım kaydı ([minutes]: kaydın süresi; varsayılan saatlik kayıt).
HealthDataPoint _steps(String source, num steps, {int minutes = 60}) => HealthDataPoint(
  uuid: '$source-$steps',
  value: NumericHealthValue(numericValue: steps),
  type: HealthDataType.STEPS,
  unit: HealthDataUnit.COUNT,
  dateFrom: DateTime(2026),
  dateTo: DateTime(2026).add(Duration(minutes: minutes)),
  sourcePlatform: HealthPlatformType.googleHealthConnect,
  sourceDeviceId: '',
  sourceId: '',
  sourceName: source,
);

/// Android'de Health Connect okuması: aralığın başına göre kayıtlar.
void _stubAndroid(_MockHealth health, FutureOr<List<HealthDataPoint>> Function(DateTime from) points) => when(
  () => health.getHealthDataFromTypes(
    types: any(named: 'types'),
    startTime: any(named: 'startTime'),
    endTime: any(named: 'endTime'),
    recordingMethodsToFilter: any(named: 'recordingMethodsToFilter'),
  ),
).thenAnswer((inv) async => points(inv.namedArguments[#startTime] as DateTime));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _MockHealth health;
  // Sabit saat: gün başındaki sınır (gece yarısından beri geçen süre) testi günün saatine bağlamasın. Okumalar arasında
  // dakikalar geçtiğini göstermek için ileri alınır.
  late DateTime clock;

  setUpAll(() {
    registerFallbackValue(DateTime(2026));
    registerFallbackValue(<HealthDataType>[]);
    registerFallbackValue(<RecordingMethod>[]);
  });

  setUp(() {
    clock = DateTime(2026, 12, 18, 15);
    health = _MockHealth();
    when(() => health.configure()).thenAnswer((_) async {});
    when(() => health.isHealthConnectAvailable()).thenAnswer((_) async => true);
    when(() => health.requestAuthorization(any(), permissions: any(named: 'permissions'))).thenAnswer((_) async => true);
    when(
      () => health.getTotalStepsInInterval(any(), any(), includeManualEntry: any(named: 'includeManualEntry')),
    ).thenAnswer((_) async => 4200);
  });

  test('elle girilen adımlar sayılmaz: bugünün ve dünün toplamı manuel kayıtlar dışarıda okunur', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS; // Android'deki izin isteği eklenti ister
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final sensor = HealthStepSensor(health: health, clock: () => clock);
    expect(await sensor.stepsSinceBoot().first, 4200);
    expect(await sensor.yesterdayTotal(), 4200);
    verify(() => health.getTotalStepsInInterval(any(), any(), includeManualEntry: false)).called(2);
    verifyNever(() => health.getTotalStepsInInterval(any(), any(), includeManualEntry: true));
  });

  test('önceki günler takvim günüyle, eskiden yeniye okunur; kaydı olmayan gün 0 (gün atlanmaz)', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final starts = <DateTime>[];
    when(() => health.getTotalStepsInInterval(any(), any(), includeManualEntry: any(named: 'includeManualEntry'))).thenAnswer((inv) async {
      final from = inv.positionalArguments[0] as DateTime;
      starts.add(from);
      return starts.length == 2 ? null : 1000 * starts.length;
    });
    final days = await HealthStepSensor(health: health, clock: () => clock).previousDays(3);
    final now = clock;
    expect(starts, [for (var i = 3; i >= 1; i--) DateTime(now.year, now.month, now.day - i)]);
    expect(days.map((d) => (d.date, d.steps)), [(starts[0], 1000), (starts[1], 0), (starts[2], 3000)]);
  });

  test('bir gün okunamazsa hafta hiç verilmez (grafik gün atlamaz, payda küçülmez)', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var calls = 0;
    when(() => health.getTotalStepsInInterval(any(), any(), includeManualEntry: any(named: 'includeManualEntry'))).thenAnswer((_) async {
      if (++calls == 2) throw StateError('okunamadı');
      return 5000;
    });
    expect(await HealthStepSensor(health: health, clock: () => clock).previousDays(3), isEmpty);
  });

  group('Android: Health Connect\'e adım gelmezse telefonun adım sayarı (Xiaomi)', () {
    late String? store;
    late StepTracker tracker;
    late StreamController<int> phone;
    late bool phoneGranted;

    // Adım geçmişi yok (testte kanal yanıtsız: `status` unavailable, `steps` null). Sahte nesneyle aynı sonuç gerçek
    // platform mesajı beklenmeden gelir: okuma sırası tam takım yükünde de değişmez, sahte saatle de çalışır.
    HealthStepSensor sensor({Duration phoneEvery = Duration.zero, Duration? interval}) => HealthStepSensor(
      health: health,
      clock: () => clock,
      tracker: tracker,
      phoneSteps: () => phone.stream,
      phonePermission: ({required ask}) async => phoneGranted,
      history: _FakeHistory(state: PhoneStepHistory.unavailable),
      phoneEvery: phoneEvery,
      interval: interval ?? const Duration(minutes: 1),
    );

    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      store = null;
      tracker = StepTracker(read: () => store, write: (v) async => store = v);
      unawaited(tracker.markDisclosed()); // izinlerden önceki bilgilendirme onaylandı
      phone = StreamController<int>.broadcast();
      phoneGranted = true;
      _stubAndroid(health, (_) => const []);
    });

    tearDown(() async {
      debugDefaultTargetPlatformOverride = null;
      await phone.close();
    });

    Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 20));

    test('Health Connect 0 derken telefon sayarının bugünkü artışı bildirilir', () async {
      final got = <int>[];
      final sub = sensor().stepsSinceBoot().listen(got.add);
      await tick();
      phone.add(10000); // günün ilk okuması: çıpa
      await tick();
      clock = clock.add(const Duration(minutes: 5)); // okumalar arasında dakikalar geçer
      phone.add(10450);
      await tick();
      await sub.cancel();
      expect(got.last, 450);
      expect(got, isNot(contains(10450)), reason: 'açılıştan beri sayı değil, bugünkü artış');
    });

    test('Health Connect toplamı büyükse o bildirilir: ikisi toplanmaz, yalnız okumadan sonraki adımlar eklenir', () async {
      _stubAndroid(health, (_) => [_steps('com.sec.android.app.shealth', 3000)]);
      final now = clock;
      tracker
        ..record(10000, now.subtract(const Duration(hours: 1)))
        ..record(12000, now); // telefon sayarı bugün 2000 (Health Connect'in 3000'ü bunları zaten içerir)
      final got = <int>[];
      final sub = sensor().stepsSinceBoot().listen(got.add);
      await tick();
      expect(got, [3000], reason: '3000 + 2000 değil');
      phone.add(12000);
      await tick();
      clock = clock.add(const Duration(minutes: 5)); // okumalar arasında dakikalar geçer
      phone.add(12300); // okumadan sonra 300 adım
      await tick();
      await sub.cancel();
      expect(got, [3000, 3300]);
    });

    test('Health Connect yoksa (kurulu değil) yalnız telefon sayarıyla çalışır', () async {
      when(() => health.isHealthConnectAvailable()).thenAnswer((_) async => false);
      final got = <int>[];
      final sub = sensor().stepsSinceBoot().listen(got.add);
      await tick();
      phone
        ..add(200)
        ..add(260);
      await tick();
      await sub.cancel();
      expect(got, [0, 60]);
      verifyNever(() => health.requestAuthorization(any(), permissions: any(named: 'permissions')));
    });

    test('Health Connect izni reddedilse de telefon sayarı izinliyse devam eder', () async {
      when(() => health.requestAuthorization(any(), permissions: any(named: 'permissions'))).thenAnswer((_) async => false);
      final got = <int>[];
      final sub = sensor().stepsSinceBoot().listen(got.add);
      await tick();
      phone
        ..add(1)
        ..add(31);
      await tick();
      await sub.cancel();
      expect(got.last, 30);
    });

    test('ikisinin de izni yoksa "izin yok" hatası', () async {
      when(() => health.requestAuthorization(any(), permissions: any(named: 'permissions'))).thenAnswer((_) async => false);
      phoneGranted = false;
      await expectLater(sensor().stepsSinceBoot(), emitsError(isA<StepSensorException>().having((e) => e.denied, 'denied', true)));
    });

    test('cihazda adım sayar yoksa Health Connect ile devam eder', () async {
      _stubAndroid(health, (_) => [_steps('com.google.android.apps.fitness', 700)]);
      final events = <Object>[];
      final sub = sensor().stepsSinceBoot().listen(events.add, onError: events.add);
      await tick();
      phone.addError(StateError('StepCount not available'));
      await tick();
      await sub.cancel();
      expect(events, [700]);
    });

    test('telefon sayarındaki artış her adımda değil, en sık phoneEvery aralıkla bildirilir', () {
      when(() => health.isHealthConnectAvailable()).thenAnswer((_) async => false);
      final got = <int>[];
      // Sahte saat: aralık zamanlayıcısı tam takım yükünde gecikmez.
      fakeAsync((async) {
        final sub = sensor(phoneEvery: const Duration(milliseconds: 150)).stepsSinceBoot().listen(got.add);
        async.elapse(const Duration(milliseconds: 20));
        phone.add(100); // ilk okuma hemen
        async.elapse(const Duration(milliseconds: 20));
        for (var i = 1; i <= 5; i++) {
          phone.add(100 + i);
        }
        async.elapse(const Duration(milliseconds: 149));
        expect(got, [0], reason: 'aralık dolmadan yeni değer yok');
        async.elapse(const Duration(milliseconds: 51));
        unawaited(sub.cancel());
        async.flushMicrotasks();
      });
      expect(got, [0, 5], reason: 'aralık dolunca son değer bir kez');
    });

    test('açılıştaki sessiz okuma telefon sayarını da kaydeder ve büyüğü döndürür', () async {
      when(() => health.hasPermissions(any(), permissions: any(named: 'permissions'))).thenAnswer((_) async => true);
      await tracker.markConsent(); // adım görevinde izin verildi
      final s = HealthStepSensor(
        health: health,
        clock: () => clock,
        tracker: tracker,
        phoneSteps: () => Stream.value(5000),
        phonePermission: ({required ask}) async {
          expect(ask, isFalse, reason: 'açılışta izin sorulmaz');
          return true;
        },
      );
      expect(await s.todayTotalSilently(), 0); // çıpa: günün ilk okuması
      clock = clock.add(const Duration(minutes: 5)); // okumalar arasında dakikalar geçer
      final s2 = HealthStepSensor(
        health: health,
        clock: () => clock,
        tracker: tracker,
        phoneSteps: () => Stream.value(5900),
        phonePermission: ({required ask}) async => true,
      );
      expect(await s2.todayTotalSilently(), 900);
    });

    test('telefon sayarı izni yoksa sessiz okuma eskisi gibi yalnız Health Connect', () async {
      when(() => health.hasPermissions(any(), permissions: any(named: 'permissions'))).thenAnswer((_) async => false);
      phoneGranted = false;
      expect(await sensor().todayTotalSilently(), isNull);
    });

    test('Android 8–9: izin hep "verildi" ama adım görevi hiç açılmadıysa sessiz okumada telefon okunmaz', () async {
      when(() => health.hasPermissions(any(), permissions: any(named: 'permissions'))).thenAnswer((_) async => false);
      var listened = false;
      final s = HealthStepSensor(
        health: health,
        clock: () => clock,
        tracker: tracker,
        phoneSteps: () {
          listened = true;
          return Stream.value(5000);
        },
        phonePermission: ({required ask}) async => true,
      );
      expect(await s.todayTotalSilently(), isNull);
      expect(listened, isFalse);
      // Adım görevinde izin verilince sonraki açılışlarda okunur.
      final sub = s.stepsSinceBoot().listen((_) {}, onError: (_) {});
      await tick();
      await sub.cancel();
      expect(tracker.consented, isTrue);
    });

    test('bilgilendirme onaylanmadıysa izin eskiden verilmiş olsa da sessizce okunmaz', () async {
      when(() => health.hasPermissions(any(), permissions: any(named: 'permissions'))).thenAnswer((_) async => true);
      _stubAndroid(health, (_) => [_steps('com.sec.android.app.shealth', 4000)]);
      store = null;
      await tracker.markConsent();
      expect(await sensor().todayTotalSilently(), isNull);
      expect(await sensor().yesterdayTotal(), isNull);
      await tracker.markDisclosed();
      expect(await sensor().todayTotalSilently(), 4000);
    });

    test('sessiz okuma sayar ilk değeri vermezse dinlemeyi bırakır (sensör arka planda açık kalmaz)', () async {
      await tracker.markConsent();
      var cancelled = false;
      final silent = StreamController<int>(onCancel: () => cancelled = true);
      final s = HealthStepSensor(
        health: health,
        clock: () => clock,
        tracker: tracker,
        phoneSteps: () => silent.stream,
        phonePermission: ({required ask}) async => true,
      );
      when(() => health.isHealthConnectAvailable()).thenAnswer((_) async => false);
      await s.todayTotalSilently();
      expect(cancelled, isTrue);
    }, timeout: const Timeout(Duration(seconds: 10)));

    test('yalnız telefon sayarı: sayar ilk değeri geç verse de kayıtlı bugünkü değer hemen bildirilir', () async {
      when(() => health.isHealthConnectAvailable()).thenAnswer((_) async => false);
      final now = clock;
      tracker
        ..record(1000, now.subtract(const Duration(minutes: 30)))
        ..record(1800, now);
      final got = <int>[];
      final sub = sensor().stepsSinceBoot().listen(got.add);
      await tick();
      expect(got, [800], reason: 'sayardan olay gelmeden; ekran "adım sayar yok"a düşmez');
      phone.add(1800); // aynı değer: yeniden bildirilmez
      await tick();
      phone.add(1850);
      await tick();
      await sub.cancel();
      expect(got, [800, 850]);
    });

    test('Fiziksel etkinlik izni reddedildi ve Health Connect\'te adım yok: "izin yok" (0\'da beklenmez)', () async {
      phoneGranted = false;
      final events = <Object>[];
      final sub = sensor().stepsSinceBoot().listen(events.add, onError: events.add);
      await tick();
      await sub.cancel();
      expect(events, [isA<StepSensorException>().having((e) => e.denied, 'denied', true)]);
    });

    test('Fiziksel etkinlik izni reddedilse de Health Connect\'te adım varsa o bildirilir', () async {
      phoneGranted = false;
      _stubAndroid(health, (_) => [_steps('com.mi.health', 2400)]);
      final got = <int>[];
      final sub = sensor().stepsSinceBoot().listen(got.add);
      await tick();
      await sub.cancel();
      expect(got, [2400]);
    });

    test('Health Connect toplamı gün içinde düşmez (okuma yarım ya da boş dönerse)', () {
      var answer = [_steps('android', 1500)];
      _stubAndroid(health, (_) => answer);
      final got = <int>[];
      // Sahte saat: ilk okuma kesin boş yanıttan önce biter, 40 ms'lik okumalar tam takım yükünde kaymaz.
      fakeAsync((async) {
        final sub = sensor(interval: const Duration(milliseconds: 40)).stepsSinceBoot().listen(got.add);
        async.flushMicrotasks();
        expect(got, [1500], reason: 'ilk okuma');
        answer = const [];
        async.elapse(const Duration(milliseconds: 100)); // 40 ve 80 ms'de iki boş okuma
        unawaited(sub.cancel());
        async.flushMicrotasks();
      });
      expect(got, [1500, 1500, 1500], reason: 'her okuma bildirilir; boş okuma toplamı düşürmez');
    });

    test('kaynak satırı: adımlar telefon sayarından gelirken "Adım sayar", Health Connect büyükken değil', () async {
      final s = sensor();
      final sub = s.stepsSinceBoot().listen((_) {});
      await tick();
      phone.add(100);
      await tick();
      clock = clock.add(const Duration(minutes: 5)); // okumalar arasında dakikalar geçer
      phone.add(400);
      await tick();
      expect(s.phoneSource, isTrue);
      await sub.cancel();

      _stubAndroid(health, (_) => [_steps('com.sec.android.app.shealth', 9000)]);
      final s2 = sensor();
      final sub2 = s2.stepsSinceBoot().listen((_) {});
      await tick();
      await sub2.cancel();
      expect(s2.phoneSource, isFalse);
    });

    test('dünün toplamı: Health Connect boşsa telefon sayarının dün son okunan değeri', () async {
      final now = clock;
      final yesterday = DateTime(now.year, now.month, now.day - 1, 20);
      tracker
        ..record(5000, yesterday.subtract(const Duration(hours: 2)))
        ..record(11200, yesterday);
      expect(await sensor().yesterdayTotal(), 6200);
      tracker.record(11300, now); // bugünün ilk okuması: dün saklanır
      expect(await sensor().yesterdayTotal(), 6200);
    });
  });

  group('Android: telefonun adım geçmişi (Recording API, uygulama kapalıyken de kaydeder)', () {
    late String? store;
    late StepTracker tracker;
    late StreamController<int> phone;
    late _FakeHistory history;
    late bool phoneGranted;

    HealthStepSensor sensor() => HealthStepSensor(
      health: health,
      clock: () => clock,
      tracker: tracker,
      phoneSteps: () => phone.stream,
      phonePermission: ({required ask}) async => phoneGranted,
      history: history,
      phoneEvery: Duration.zero,
    );

    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      store = null;
      tracker = StepTracker(read: () => store, write: (v) async => store = v);
      unawaited(tracker.markDisclosed()); // izinlerden önceki bilgilendirme onaylandı
      phone = StreamController<int>.broadcast();
      phoneGranted = true;
      history = _FakeHistory(total: 7400);
      when(() => health.isHealthConnectAvailable()).thenAnswer((_) async => false); // Xiaomi Android 13
      _stubAndroid(health, (_) => const []);
    });

    tearDown(() async {
      debugDefaultTargetPlatformOverride = null;
      await phone.close();
    });

    Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 20));

    test('Health Connect yokken günün tamamı adım geçmişinden (uygulama açılmadan atılanlar dahil)', () async {
      final s = sensor();
      final got = <int>[];
      final sub = s.stepsSinceBoot().listen(got.add);
      await tick();
      phone
        ..add(20000) // günün ilk okuması: telefon sayarı 0'dan başlar
        ..add(20100);
      await tick();
      await sub.cancel();
      expect(got.first, 7400);
      expect(got.last, 7500, reason: 'geçmiş okumasından sonra yürünen 100 adım canlı eklenir');
      expect(s.phoneSource, isTrue);
      final now = clock;
      expect(history.asked.first, DateTime(now.year, now.month, now.day), reason: 'gece yarısından beri');
    });

    test('sonraki okuma gecikmeli kaynağı düşük yazsa da gösterilen sayı düşmez; yeni okumadan sonra artış yeniden', () {
      final got = <int>[];
      // Sahte saat: 60 ms'deki okuma kesin geçmiş 7600'e döndükten sonra (gerçek saatte bu sıra yükte kayardı).
      fakeAsync((async) {
        final s = HealthStepSensor(
          health: health,
          clock: () => clock,
          tracker: tracker,
          phoneSteps: () => phone.stream,
          phonePermission: ({required ask}) async => true,
          history: history,
          phoneEvery: Duration.zero,
          interval: const Duration(milliseconds: 60),
        );
        final sub = s.stepsSinceBoot().listen(got.add);
        async.elapse(const Duration(milliseconds: 20)); // geçmiş 7400
        phone.add(100);
        async.elapse(const Duration(milliseconds: 20));
        clock = clock.add(const Duration(minutes: 5)); // okumalar arasında dakikalar geçer
        phone.add(400); // okumadan sonra 300 adım → 7700
        async.elapse(const Duration(milliseconds: 10));
        expect(got.last, 7700);
        history.total = 7600; // geçmiş son dakikaları henüz yazmamış
        async.elapse(const Duration(milliseconds: 20)); // 60 ms: okuma 7600
        expect(history.asked, hasLength(2));
        expect(got.last, 7700, reason: 'düşmez');
        phone.add(500); // yeni okumadan sonra 100 adım
        async.elapse(const Duration(milliseconds: 20));
        unawaited(sub.cancel());
        async.flushMicrotasks();
      });
      expect(got.last, 7700, reason: '7600 + 100: gösterilenin altında kalır, sayı yine düşmez');
      expect(got, orderedEquals([...got]..sort()));
    });

    test('ekran yeniden açılınca bugün en son okunan toplamın altında başlamaz (geçmiş gecikmeli yazar)', () async {
      await tracker.rememberToday(8200, clock);
      history.total = 7900;
      final got = <int>[];
      final sub = sensor().stepsSinceBoot().listen(got.add);
      await tick();
      await sub.cancel();
      expect(got, [8200]);
      history.total = 8600;
      expect(await sensor().todayTotal(), 8600);
      expect(tracker.knownToday(clock), 8600, reason: 'okunan toplam saklanır');
    });

    test('uygulama öne gelince hemen okunur; arka plandayken okunmaz', () async {
      final binding = TestWidgetsFlutterBinding.instance;
      final s = HealthStepSensor(
        health: health,
        clock: () => clock,
        tracker: tracker,
        phoneSteps: () => phone.stream,
        phonePermission: ({required ask}) async => true,
        history: history,
        interval: const Duration(hours: 1),
      );
      final got = <int>[];
      final sub = s.stepsSinceBoot().listen(got.add);
      await tick();
      expect(got, [7400]);
      for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        binding.handleAppLifecycleStateChanged(state);
      }
      history.total = 7900;
      await tick();
      expect(got, [7400], reason: 'bir saatlik aralık dolmadı, öne gelmedi');
      for (final state in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        binding.handleAppLifecycleStateChanged(state);
      }
      await tick();
      await sub.cancel();
      expect(got, [7400, 7900]);
    });

    test('izin verilince kayıt başlatılır; izin yoksa başlatılmaz', () async {
      final sub = sensor().stepsSinceBoot().listen((_) {}, onError: (_) {});
      await tick();
      await sub.cancel();
      expect(history.subscribed, 1);

      phoneGranted = false;
      history = _FakeHistory(state: PhoneStepHistory.denied);
      final sub2 = sensor().stepsSinceBoot().listen((_) {}, onError: (_) {});
      await tick();
      await sub2.cancel();
      expect(history.subscribed, 0);
    });

    test('açılıştaki sessiz okuma kaydı başlatır (izin bu sürümden önce verildiyse) ve günün tamamını döndürür', () async {
      await tracker.markConsent();
      expect(await sensor().todayTotalSilently(), 7400);
      expect(history.subscribed, 1);
      phoneGranted = false;
      history = _FakeHistory(state: PhoneStepHistory.denied);
      expect(await sensor().todayTotalSilently(), isNull);
      expect(history.subscribed, 0, reason: 'izin yoksa sorulmaz, kayıt başlatılmaz');
    });

    test('dün ve önceki günler de adım geçmişinden (hafta çizilir)', () async {
      history.total = 5200;
      final s = sensor();
      expect(await s.yesterdayTotal(), 5200);
      expect((await s.previousDays(6)).map((d) => d.steps), List.filled(6, 5200));
    });

    test('Health Connect büyükse o: Samsung Health\'in saat adımları dahil', () async {
      when(() => health.isHealthConnectAvailable()).thenAnswer((_) async => true);
      _stubAndroid(health, (_) => [_steps('com.sec.android.app.shealth', 9100)]);
      final s = sensor();
      expect(await s.stepsSinceBoot().first, 9100);
      expect(s.phoneSource, isFalse);
    });

    test('Xiaomi: adım geçmişi tavanı aşarsa (hatalı kayıt) okunmamış sayılır; telefon sayarıyla devam, 500 bin gösterilmez', () async {
      history.total = 500000;
      final got = <int>[];
      final sub = sensor().stepsSinceBoot().listen(got.add);
      await tick();
      phone
        ..add(480000) // sayar aylardır sayıyor: taban
        ..add(0); // dinleme başlarken bir kez 0
      await tick();
      clock = clock.add(const Duration(minutes: 5)); // okumalar arasında dakikalar geçer
      phone.add(480250);
      await tick();
      await sub.cancel();
      expect(got, [0, 250]);
      expect(await sensor().yesterdayTotal(), 0, reason: 'dünün 500 bini de gönderilmez');
      expect(await sensor().todayTotal(), 250);
    });

    test('Play hizmetleri yoksa (Google\'sız Huawei) telefon sayarıyla devam', () async {
      history = _FakeHistory(state: PhoneStepHistory.unavailable);
      final got = <int>[];
      final sub = sensor().stepsSinceBoot().listen(got.add);
      await tick();
      phone
        ..add(300)
        ..add(420);
      await tick();
      await sub.cancel();
      expect(got, [0, 120]);
    });
  });

  group('Telefon sayarı: gece yarısını aşan artış ve bekletilen değer', () {
    late StepTracker t;
    setUp(() {
      String? store;
      t = StepTracker(read: () => store, write: (v) async => store = v);
    });

    test('adım geçmişi yoksa önceki okumadan beri atılanlar süreye göre dün ile bugün arasında bölünür', () {
      t
        ..record(49000, DateTime(2026, 12, 17, 20), split: true)
        ..record(50000, DateTime(2026, 12, 17, 22), split: true); // dün 1000
      expect(t.record(58000, DateTime(2026, 12, 18, 18), split: true), 7200, reason: '20 saatin 18 saati bugün');
      expect(t.yesterday(DateTime(2026, 12, 18, 18)), 1800);
      expect(t.record(58100, DateTime(2026, 12, 18, 18, 5), split: true), 7300);
    });

    test('birkaç gün açılmadıysa yalnız dünün ve bugünün payı yazılır', () {
      t.record(10000, DateTime(2026, 12, 15), split: true);
      expect(t.record(17000, DateTime(2026, 12, 18, 12), split: true), 1000);
      expect(t.yesterday(DateTime(2026, 12, 18, 12)), 2000);
    });

    test('adım geçmişi varsa bölünmez; telefon yeniden başladıysa ve olamayacak artışta da', () {
      t.record(50000, DateTime(2026, 12, 17, 22));
      expect(t.record(58000, DateTime(2026, 12, 18, 18)), 0);
      expect(t.record(300, DateTime(2026, 12, 19, 9), split: true), 0, reason: 'yeniden başladı');
      expect(t.record(500000, DateTime(2026, 12, 20, 9), split: true), 0, reason: 'bir günde 500 bin olmaz');
    });

    test('önce eski, hemen ardından güncel değer gelirse aradaki adımlar silinmez', () {
      t.record(50000, DateTime(2026, 12, 18, 9), split: true);
      expect(t.record(50000, DateTime(2026, 12, 18, 12), split: true), 0);
      expect(t.record(53000, DateTime(2026, 12, 18, 12, 0, 1), split: true), 3000);
      expect(t.record(73000, DateTime(2026, 12, 18, 12, 0, 2), split: true), 3000, reason: 'ani sıçrama yine sayılmaz');
    });

    test('günün ilk okuması dünkü değeri tekrarlarsa da bölünür', () {
      t.record(50000, DateTime(2026, 12, 17, 22), split: true);
      expect(t.record(50000, DateTime(2026, 12, 18, 18), split: true), 0);
      final now = DateTime(2026, 12, 18, 18, 0, 1);
      expect(t.record(58000, now, split: true), 7200);
      expect(t.yesterday(now), 800);
    });
  });

  group('Android: sayar yeni adım beklenmeden okunur', () {
    late StepTracker tracker;
    late StreamController<int> phone;
    late _FakeHistory history;

    HealthStepSensor sensor() => HealthStepSensor(
      health: health,
      clock: () => clock,
      tracker: tracker,
      phoneSteps: () => phone.stream,
      phonePermission: ({required ask}) async => true,
      history: history,
      phoneEvery: Duration.zero,
    );
    Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 20));
    void lifecycle(List<AppLifecycleState> states) => states.forEach(TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged);

    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      String? store;
      tracker = StepTracker(read: () => store, write: (v) async => store = v);
      unawaited(tracker.markDisclosed()); // izinlerden önceki bilgilendirme onaylandı
      phone = StreamController<int>.broadcast();
      history = _FakeHistory(state: PhoneStepHistory.unavailable);
      when(() => health.isHealthConnectAvailable()).thenAnswer((_) async => false);
      _stubAndroid(health, (_) => throw StateError('Health Connect yok'));
    });

    tearDown(() async {
      debugDefaultTargetPlatformOverride = null;
      await phone.close();
    });

    test('Google\'sız Huawei: açılışta, öne gelince ve "Adımlarımı güncelle"de; dünün payı düne', () async {
      await tracker.markConsent();
      tracker.record(50000, DateTime(2026, 12, 17, 21), split: true);
      history.raw = 56000; // 18 saatte 6000: 15 saati bugün
      final s = sensor();
      final got = <int>[];
      final sub = s.stepsSinceBoot().listen(got.add);
      await tick();
      expect(got.last, 5000);
      expect(await s.yesterdayTotal(), 1000);
      lifecycle([AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);
      clock = clock.add(const Duration(hours: 1));
      history.raw = 58000;
      lifecycle([AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);
      await tick();
      expect(got.last, 7000, reason: 'arka planda atılan 2000, yeni adım beklenmeden');
      clock = clock.add(const Duration(minutes: 5));
      history.raw = 58400;
      expect(await s.todayTotal(), 7400);
      await sub.cancel();
    });

    test('adım geçmişi varken arka planda atılanlar iki kez sayılmaz', () async {
      history = _FakeHistory(total: 2000)..raw = 50000;
      final got = <int>[];
      final sub = sensor().stepsSinceBoot().listen(got.add);
      await tick();
      phone.add(50000);
      await tick();
      expect(got.last, 2000);
      lifecycle([AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);
      clock = clock.add(const Duration(hours: 1));
      history
        ..total = 5000
        ..raw = 53000;
      lifecycle([AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);
      await tick();
      expect(got.last, 5000);
      clock = clock.add(const Duration(minutes: 1));
      phone.add(53010); // dinleme ilk yeni adımda gelir
      await tick();
      expect(got.last, 5010, reason: '8010 değil');
      await sub.cancel();
    });
  });

  test('Health Connect\'te hiçbir günde adım yoksa hafta çizilmez (sıfırlar uydurulmaz)', () async {
    _stubAndroid(health, (_) => const []);
    expect(await HealthStepSensor(health: health, clock: () => clock).previousDays(6), isEmpty);
  });

  group('Android: Health Connect toplamı', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    test('aynı yürüyüşü yazan uygulamalar toplanmaz: uygulama başına toplanır, en büyüğü alınır', () async {
      _stubAndroid(
        health,
        (_) => [
          _steps('com.sec.android.app.shealth', 1000),
          _steps('com.sec.android.app.shealth', 2000),
          _steps('android', 2800), // Health Connect'in telefon sayacı
          _steps('com.google.android.apps.fitness', 500),
        ],
      );
      expect(await HealthStepSensor(health: health, clock: () => clock).todayTotal(), 3000);
    });

    test('elle girilen kayıtlar okunmaz; toplam paketin (tüm uygulamaları toplayan) yolundan okunmaz', () async {
      _stubAndroid(health, (_) => [_steps('android', 1234)]);
      expect(await HealthStepSensor(health: health, clock: () => clock).yesterdayTotal(), 1234);
      verify(
        () => health.getHealthDataFromTypes(
          types: [HealthDataType.STEPS],
          startTime: any(named: 'startTime'),
          endTime: any(named: 'endTime'),
          recordingMethodsToFilter: [RecordingMethod.manual],
        ),
      ).called(1);
      verifyNever(() => health.getTotalStepsInInterval(any(), any(), includeManualEntry: any(named: 'includeManualEntry')));
    });

    test('kayıt yoksa 0', () async {
      _stubAndroid(health, (_) => const []);
      expect(await HealthStepSensor(health: health, clock: () => clock).todayTotal(), 0);
    });

    test('günlük tavanı aşan uygulama (hatalı kayıt) sayılmaz, diğerleri kalır', () async {
      // Kayıtlar tek tek süresine göre olur ama uygulamanın günü 125 bin.
      _stubAndroid(health, (_) => [for (var i = 0; i < 5; i++) _steps('com.mi.health', 25000, minutes: 1440), _steps('android', 6400)]);
      expect(await HealthStepSensor(health: health, clock: () => clock).todayTotal(), 6400);
    });

    test('süresine göre olamayacak kayıt (birden 20 bin, 10 dakikada 30 bin) ve eksi kayıt sayılmaz; aynı uygulamanın diğerleri kalır', () async {
      _stubAndroid(
        health,
        (_) => [
          _steps('com.mi.health', 30000, minutes: 10),
          _steps('com.mi.health', 20000, minutes: 1), // birden 20 bin
          _steps('com.mi.health', -500, minutes: 5),
          _steps('com.mi.health', 4200, minutes: 60),
          _steps('com.mi.health', 15000, minutes: 1440), // saatin gün özeti: süresine göre olur
        ],
      );
      expect(await HealthStepSensor(health: health, clock: () => clock).todayTotal(), 19200);
    });

    test('gün başında süreye göre olamayacak toplam sayılmaz (gece 00:30\'da 15 bin)', () async {
      _stubAndroid(health, (_) => [_steps('com.mi.health', 300, minutes: 1), _steps('android', 9000, minutes: 30)]);
      final history = _FakeHistory(total: 15000);
      final s = HealthStepSensor(health: health, history: history, clock: () => DateTime(2026, 12, 18, 0, 30));
      expect(await s.todayTotal(), 9000, reason: '30 dakikada en çok ~10 bin');
      history.total = 10000;
      expect(await s.todayTotal(), 10000);
    });
  });

  group('Fiziksel etkinlik izni', () {
    const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
    late int status;
    late List<String> calls;

    setUp(() {
      calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return switch (call.method) {
          'checkPermissionStatus' => status,
          // Android 8–9'da eklenti bu izni istemez ve "reddedildi" (0) döndürür.
          'requestPermissions' => {19: 0},
          _ => null,
        };
      });
    });

    tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    test('Android 8–9: izin gerekmiyor (durum "verildi") → istenmeden verildi sayılır', () async {
      status = 1;
      expect(await HealthStepSensor.activityPermission(ask: true), isTrue);
      expect(calls, ['checkPermissionStatus']);
    });

    test('izin yoksa istenir; reddedilirse false', () async {
      status = 0;
      expect(await HealthStepSensor.activityPermission(ask: true), isFalse);
      expect(calls, ['checkPermissionStatus', 'requestPermissions']);
    });

    test('sessiz okumada izin istenmez', () async {
      status = 0;
      expect(await HealthStepSensor.activityPermission(ask: false), isFalse);
      expect(calls, ['checkPermissionStatus']);
    });
  });

  group('iOS: Apple Sağlık izni reddedilirse (toplam hep 0) iPhone\'un kendi adım kaydı', () {
    late _FakeHistory motion;

    HealthStepSensor sensor() => HealthStepSensor(health: health, history: motion, clock: () => clock);

    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      motion = _FakeHistory(total: 3120);
      when(
        () => health.getTotalStepsInInterval(any(), any(), includeManualEntry: any(named: 'includeManualEntry')),
      ).thenAnswer((_) async => 0);
    });

    tearDown(() => debugDefaultTargetPlatformOverride = null);

    test('Apple Sağlık 0 derken iPhone\'un kaydındaki günün tamamı bildirilir (uygulama açılmadan atılanlar dahil)', () async {
      final s = sensor();
      expect(await s.stepsSinceBoot().first, 3120);
      expect(s.phoneSource, isTrue);
      final now = clock;
      expect(motion.asked.last, DateTime(now.year, now.month, now.day), reason: 'gece yarısından beri');
    });

    test('Apple Sağlık toplamı (saat dahil) büyükse o bildirilir', () async {
      when(
        () => health.getTotalStepsInInterval(any(), any(), includeManualEntry: any(named: 'includeManualEntry')),
      ).thenAnswer((_) async => 9000);
      final s = sensor();
      expect(await s.stepsSinceBoot().first, 9000);
      expect(s.phoneSource, isFalse);
    });

    test('Hareket ve Fitness izni sorulmadıysa adım ekranında sorulur; verilirse kullanılır', () async {
      motion = _FakeHistory(state: PhoneStepHistory.notDetermined, total: 700);
      expect(await sensor().stepsSinceBoot().first, 700);
    });

    test('Hareket ve Fitness izni sorulup reddedilir, Apple Sağlık da 0 (izni de kapalı olabilir): "izin yok"', () async {
      motion = _FakeHistory(state: PhoneStepHistory.notDetermined, total: 700, grant: false);
      await expectLater(sensor().stepsSinceBoot(), emitsError(isA<StepSensorException>().having((e) => e.denied, 'denied', true)));
      expect(motion.asked, hasLength(1), reason: 'yalnız izin sorusu');
    });

    test('Hareket ve Fitness izni reddedildiyse yalnız Apple Sağlık', () async {
      motion = _FakeHistory(state: PhoneStepHistory.denied, total: 700);
      when(
        () => health.getTotalStepsInInterval(any(), any(), includeManualEntry: any(named: 'includeManualEntry')),
      ).thenAnswer((_) async => 250);
      expect(await sensor().stepsSinceBoot().first, 250);
      expect(motion.asked, isEmpty);
    });

    test('Apple Sağlık açılamasa da iPhone\'un kaydı izinliyse sayılır', () async {
      when(() => health.requestAuthorization(any(), permissions: any(named: 'permissions'))).thenThrow(StateError('HealthKit yok'));
      when(
        () => health.getTotalStepsInInterval(any(), any(), includeManualEntry: any(named: 'includeManualEntry')),
      ).thenThrow(StateError('HealthKit yok'));
      expect(await sensor().stepsSinceBoot().first, 3120);
    });

    test('ikisi de yoksa "kullanılamıyor"', () async {
      motion = _FakeHistory(state: PhoneStepHistory.unavailable);
      when(() => health.requestAuthorization(any(), permissions: any(named: 'permissions'))).thenThrow(StateError('HealthKit yok'));
      await expectLater(sensor().stepsSinceBoot(), emitsError(isA<StepSensorException>()));
    });

    test('açılıştaki sessiz okuma: izin verildiyse iPhone\'un kaydı da okunur, sorulmadıysa sorulmaz', () async {
      expect(await sensor().todayTotalSilently(), 3120);
      motion = _FakeHistory(state: PhoneStepHistory.notDetermined, total: 500);
      when(
        () => health.getTotalStepsInInterval(any(), any(), includeManualEntry: any(named: 'includeManualEntry')),
      ).thenAnswer((_) async => 4200);
      expect(await sensor().todayTotalSilently(), 4200);
      expect(motion.asked, isEmpty, reason: 'izin penceresi adım ekranı dışında çıkmaz');
    });

    test('dün ve önceki günler de iPhone\'un kaydından (Apple Sağlık boşken hafta çizilir)', () async {
      motion.total = 6400;
      final s = sensor();
      expect(await s.yesterdayTotal(), 6400);
      final week = await s.previousDays(6);
      expect(week.map((d) => d.steps), List.filled(6, 6400));
    });

    test('günlük tavanı aşan toplam (hatalı kayıt) okunmamış sayılır, diğer kaynak kalır', () async {
      when(
        () => health.getTotalStepsInInterval(any(), any(), includeManualEntry: any(named: 'includeManualEntry')),
      ).thenAnswer((_) async => maxDailySteps + 1);
      expect(await sensor().todayTotal(), 3120);
      motion.total = 640000;
      expect(await sensor().todayTotal(), isNull);
    });
  });
}
