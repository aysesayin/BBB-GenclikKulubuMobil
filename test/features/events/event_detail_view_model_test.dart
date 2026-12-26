import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/data/models/events/event_detail.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/program_application.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/event_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/events/view_model/event_detail_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/services/selection/view_model/program_selection_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../services/svc_fixtures.dart';

class _MockRepo extends Mock implements EventRepository {}

EventDetail _detail({
  int count = 34,
  int capacity = 50,
  bool waitlist = false,
  DateTime? deadline,
  EventQuota? quota,
  String status = 'none',
  DateTime? startsAt,
  DateTime? endsAt,
}) => EventDetail(
  id: 'evt-uludag-yuruyus',
  title: 'Uludağ Doğa Yürüyüşü',
  categoryId: 'doga',
  categoryLabel: 'Doğa ve Macera',
  startsAt: startsAt ?? DateTime(2026, 10, 18, 8, 30),
  endsAt: endsAt,
  capacity: capacity,
  attendeeCount: count,
  waitlistOpen: waitlist,
  applyDeadline: deadline,
  quota: quota,
  applicationStatus: status,
);

void main() {
  final now = DateTime(2026, 10, 16, 12);
  late _MockRepo repo;
  late EventDetailViewModel vm;

  setUp(() {
    repo = _MockRepo();
    vm = EventDetailViewModel(repo, 'evt-uludag-yuruyus', clock: () => now);
  });

  Future<void> loadWith(EventDetail d) async {
    when(() => repo.detail('evt-uludag-yuruyus')).thenAnswer((_) async => Success(d));
    await vm.load();
  }

  test('başvuru ekranından dönen sonuç → applied, katılımcı +1, sunucu mesajı', () async {
    await loadWith(_detail());
    expect(vm.cta, EventCta.apply);
    expect(vm.waitlistMode, isFalse);

    final outcome = vm.applied(const EventApplyResult(message: 'Başvurun alındı'));

    expect(outcome!.kind, EventApplyKind.applied);
    expect(outcome.message, 'Başvurun alındı');
    expect(vm.cta, EventCta.applied);
    expect(vm.state.dataOrNull!.attendeeCount, 35);
  });

  test('ücretli etkinlik: ödeme tamamlanmadı → paymentPending (kayıt var: CTA applied, katılımcı +1); sonuç bekleniyor', () async {
    await loadWith(_detail());
    final payBy = DateTime.utc(2026, 10, 16, 15, 5);
    final outcome = vm.applied(
      EventApplyResult(status: 'paymentPending', registrationId: 'k1', message: 'POS yanıt vermedi', payBy: payBy),
    );
    expect(outcome!.kind, EventApplyKind.paymentPending);
    expect(outcome.message, 'POS yanıt vermedi');
    expect(outcome.payBy, payBy);
    expect(vm.cta, EventCta.applied);
    expect(vm.state.dataOrNull!.attendeeCount, 35);
    expect(vm.applied(const EventApplyResult(status: 'paymentProcessing'))!.kind, EventApplyKind.paymentProcessing);
  });

  test('ücretli etkinlik: banka reddetti → failed (kayıt iptal: CTA ve katılımcı sayısı değişmez)', () async {
    await loadWith(_detail());
    final outcome = vm.applied(const EventApplyResult(status: 'paymentFailed', registrationId: 'k1', message: 'Reddedildi'));
    expect((outcome!.kind, outcome.message), (EventApplyKind.failed, 'Reddedildi'));
    expect(vm.cta, EventCta.apply);
    expect(vm.state.dataOrNull!.attendeeCount, 34);
  });

  test('sunucu sayıyı verirse o kullanılır', () async {
    await loadWith(_detail());
    vm.applied(const EventApplyResult(attendeeCount: 40));
    expect(vm.state.dataOrNull!.attendeeCount, 40);
  });

  test('dolu + bekleme listesi → bekleme kipi; sonuç waitlisted (sayı değişmez)', () async {
    await loadWith(_detail(count: 50, waitlist: true));
    expect(vm.cta, EventCta.waitlist);
    expect(vm.waitlistMode, isTrue);

    final outcome = vm.applied(const EventApplyResult(status: 'waitlisted'));

    expect(outcome!.kind, EventApplyKind.waitlisted);
    expect(vm.cta, EventCta.waitlisted);
    expect(vm.state.dataOrNull!.attendeeCount, 50);
  });

  test('başvuru ekranı açıkken ikinci kez açılmaz', () async {
    await loadWith(_detail());
    expect(vm.canApply, isTrue);
    vm.setApplying(value: true);
    expect(vm.canApply, isFalse);
    vm.setApplying(value: false);
    expect(vm.canApply, isTrue);
  });

  test('CTA durumları: dolu, kapandı, kota, zaten başvurulmuş', () async {
    await loadWith(_detail(count: 50));
    expect(vm.cta, EventCta.full);

    await loadWith(_detail(deadline: DateTime(2026, 10, 15)));
    expect(vm.cta, EventCta.closed);

    await loadWith(_detail(deadline: DateTime(2026, 10, 16)));
    expect(vm.cta, EventCta.apply, reason: 'yalnız tarih → gün sonuna kadar açık');

    await loadWith(_detail(quota: const EventQuota(title: '6 ayda 1', eligible: false)));
    expect(vm.cta, EventCta.quotaBlocked);

    await loadWith(_detail(status: 'applied'));
    expect(vm.cta, EventCta.applied);
  });

  test('bitmiş etkinlik (bitiş, yoksa başlangıç geçmiş) → kapandı; sürmekte olan açık', () async {
    await loadWith(_detail(startsAt: DateTime(2026, 10, 14, 9), endsAt: DateTime(2026, 10, 15, 17)));
    expect(vm.cta, EventCta.closed);
    expect(vm.canApply, isFalse);

    await loadWith(_detail(startsAt: DateTime(2026, 10, 16, 9)));
    expect(vm.cta, EventCta.closed, reason: 'bitiş yok → başlangıç ölçü');

    await loadWith(_detail(startsAt: DateTime(2026, 10, 15, 9), endsAt: DateTime(2026, 10, 17, 17)));
    expect(vm.cta, EventCta.apply, reason: 'sürüyor');

    await loadWith(_detail(startsAt: DateTime(2026, 10, 16)));
    expect(vm.cta, EventCta.apply, reason: 'yalnız tarih → gün sonuna kadar sürer');

    await loadWith(_detail(startsAt: DateTime(2026, 10, 1), status: 'applied'));
    expect(vm.cta, EventCta.applied, reason: 'başvurulmuşsa durum korunur');
  });

  test('canlıda kayıt kapalı (applicationStatus: closed) → kapandı, başvurulamaz', () async {
    await loadWith(_detail(status: 'closed'));
    expect(vm.cta, EventCta.closed);
    expect(vm.canApply, isFalse);
  });

  test('uygun değilse başvurulamaz', () async {
    await loadWith(_detail(count: 50));
    expect(vm.canApply, isFalse);
  });

  group('sayfadaki seçim', () {
    late MockFacilityRepository facility;
    late List<ProgramSelectionViewModel> made;

    setUp(() {
      facility = MockFacilityRepository();
      made = [];
      when(() => facility.programApplication(any())).thenAnswer(
        (_) async => const Success(ProgramApplication(programId: 'evt-uludag-yuruyus', participants: [kSelf, kChild])),
      );
      vm = EventDetailViewModel(
        repo,
        'evt-uludag-yuruyus',
        clock: () => now,
        selection: (d) {
          final s = ProgramSelectionViewModel(facility, MockCartRepository(), programId: d.id, price: d.price, guest: made.isEmpty);
          made.add(s);
          return s;
        },
      );
    });

    test('kayıt açıkken bir kez kurulur; kapalıyken ve başvurulmuşken yok', () async {
      expect(vm.selection, isNull, reason: 'yüklenmeden önce');
      await loadWith(_detail(status: 'closed'));
      expect((vm.selection, made.length), (null, 0));
      await loadWith(_detail());
      await loadWith(_detail(waitlist: true, count: 50));
      expect((vm.selection, made.length), (made.single, 1));
      vm.applied(const EventApplyResult());
      expect(vm.selection, isNull);
      vm.dispose();
      expect(made.single.isDisposed, isTrue);
    });

    test('misafir giriş yapınca seçim üyenin kişileriyle yeniden kurulur', () async {
      await loadWith(_detail());
      await pumpEventQueue();
      expect((vm.selection!.guest, vm.selection!.participants.length), (true, 0));
      vm.restartSelection();
      await pumpEventQueue();
      expect(made.first.isDisposed, isTrue);
      expect((vm.selection!.guest, vm.selection!.participant?.id), (false, 'usr-demo'));
      vm.dispose();
    });
  });

  test('belge incelemesine giren başvuru: documentReview; ödeme bekleyen kayıt varsa ödeme sonucu önce gelir', () async {
    await loadWith(_detail());
    final review = vm.applied(const EventApplyResult(documentReview: true, paymentAfterReview: true));
    expect((review?.kind, review?.paymentAfterReview, vm.cta), (EventApplyKind.documentReview, true, EventCta.applied));
    await loadWith(_detail());
    final pending = vm.applied(const EventApplyResult(status: 'paymentPending', documentReview: true));
    expect(pending?.kind, EventApplyKind.paymentPending);
  });

  test('haftalık program kapalı başlar; düğmeyle açılır ve kapanır (§5.4)', () async {
    await loadWith(_detail());
    expect(vm.weeklyOpen, isFalse);
    var notified = 0;
    vm
      ..addListener(() => notified++)
      ..toggleWeekly();
    expect(vm.weeklyOpen, isTrue);
    vm.toggleWeekly();
    expect((vm.weeklyOpen, notified), (false, 2));
  });
}
