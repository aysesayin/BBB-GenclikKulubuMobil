import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application_details.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/benefits.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/cart.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/payment.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_extras.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/session.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/application_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/cart_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/facility_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/cart_payment_launcher.dart';
import 'package:mocktail/mocktail.dart';

/// Yardımcı uçların (uygunluk, öneri, seri, iptal önizleme, gönderilen yanıtlar) varsayılanı boş: o uçlara bakmayan
/// testler eskisi gibi çalışır, bakan test kendi `when`'iyle ezer.
class MockFacilityRepository extends Mock implements FacilityRepository {
  MockFacilityRepository() {
    when(() => groupAvailability(any(), childId: any(named: 'childId'))).thenAnswer((_) async => const Success(<GroupAvailability>[]));
    when(() => programSeries(any())).thenAnswer((_) async => const Success(<ProgramPeriod>[]));
    when(() => applicationSuggestions(childId: any(named: 'childId'))).thenAnswer((_) async => const Success(<String, String>{}));
    when(
      () => programConditions(any(), participantId: any(named: 'participantId'), child: any(named: 'child')),
    ).thenAnswer((_) async => const Failure(NotFoundException()));
    when(cachedSportsCatalog).thenReturn(null);
    when(cachedTennisProducts).thenReturn(null);
  }
}

class MockCartRepository extends Mock implements CartRepository {
  MockCartRepository() {
    when(() => itemApplication(any())).thenAnswer((_) async => const Success(null));
    when(() => itemConsents(any())).thenAnswer((_) async => const Success(<AcceptedConsent>[]));
    // İndirim önizlemesi varsayılanı boş döküm: kayıt özeti çizilmez.
    when(
      () => discountPreview(programId: any(named: 'programId'), amount: any(named: 'amount'), childId: any(named: 'childId')),
    ).thenAnswer((_) async => const Success(DiscountPreview.none));
  }
}

class MockApplicationRepository extends Mock implements ApplicationRepository {
  MockApplicationRepository() {
    when(() => cancelPreview(any())).thenAnswer((_) async => const Success(null));
    when(() => submittedApplication(any())).thenAnswer((_) async => const Success(null));
  }
}

class MockPaymentLauncher extends Mock implements PaymentLauncher {}

/// `payment.pay(any())` için: mocktail özel tipte yedek değer ister.
void registerPaymentFallback() => registerFallbackValue(const PaymentRequest(registrationId: ''));

/// Elle ilerletilen saat.
class FakeClock {
  FakeClock(this.value);

  DateTime value;

  DateTime call() => value;

  void advance(Duration d) => value = value.add(d);
}

/// 16 Ekim 2026 Cuma 12:00 — "bugün".
final kNow = DateTime(2026, 10, 16, 12);

const kSelf = Participant(id: 'usr-demo', name: 'Ayşe Su', age: 19, gender: Gender.female);
const kChild = Participant(id: 'chd-deniz', name: 'Deniz', age: 9, gender: Gender.male, relation: Relation.child);

SessionWeek sessionWeek({bool swim = true, List<SessionDay>? days, List<SessionSlot>? slots}) => SessionWeek(
  itemId: 'itm-fethiye-gunluk',
  title: 'Günlük Giriş',
  facilityName: 'Fethiye Havuzu',
  rules: ItemRules(requiresSwimConfirmation: swim),
  participants: const [kSelf, kChild],
  days:
      days ??
      [for (var i = 0; i < 7; i++) SessionDay(date: DateTime(2026, 10, 12 + i), status: i == 3 ? DayStatus.holiday : DayStatus.open)],
  slots:
      slots ??
      [
        slot('s-fri-18-f', DateTime(2026, 10, 16, 18), gender: Gender.female),
        slot('s-fri-18-m', DateTime(2026, 10, 17, 18), gender: Gender.male),
        slot('s-wed-14-c', DateTime(2026, 10, 14, 14), status: SlotStatus.cancelled),
        slot('s-thu-10', DateTime(2026, 10, 15, 10)),
        slot('s-sat-10-full', DateTime(2026, 10, 17, 10), booked: 60),
        slot('s-mon-08', DateTime(2026, 10, 12, 8)),
        slot('s-sat-14', DateTime(2026, 10, 17, 14)),
      ],
);

SessionDay sessionDay(DateTime date) => SessionDay(date: date, status: DayStatus.open);

SessionSlot slot(String id, DateTime start, {Gender gender = Gender.mixed, int booked = 20, SlotStatus status = SlotStatus.open}) =>
    SessionSlot(
      id: id,
      start: start,
      end: start.add(const Duration(hours: 1)),
      label: 'Günlük',
      gender: gender,
      price: 100,
      capacity: 60,
      booked: booked,
      status: status,
    );

const kCartItem = CartItem(
  id: 'crt-1',
  title: 'Bayan Günlük Giriş',
  itemId: 'itm-fethiye-gunluk',
  facilityName: 'Fethiye Havuzu',
  participantName: 'Ayşe Su',
  forSelf: true,
  price: 100,
);

const kStudent = EligibleDiscount(id: 'dsc-ogrenci', name: 'Öğrenci indirimi', rate: 50, status: DiscountStatus.approved);
const kSibling = EligibleDiscount(id: 'dsc-kardes', name: 'Kardeş indirimi', rate: 20, status: DiscountStatus.pending);
const kWallet = CouponWallet(
  balance: 30,
  items: [Coupon(id: 'c1', title: 'Telafi kuponu', value: 30)],
);

CartSnapshot cartSnapshot(DateTime deadline, {List<CartItem> items = const [kCartItem]}) => CartSnapshot(
  cart: Cart(items: items),
  deadline: deadline,
);
