import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application.dart';
import 'package:bbb_genclik_kulubu_app/data/models/services/application_details.dart';
import 'package:bbb_genclik_kulubu_app/features/services/applications/view_model/application_detail_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'svc_fixtures.dart';

const _app = Application(id: 'k1', title: 'Yüzme', status: ApplicationStatus.approved, sourceId: 'p1', childId: 'c1', paid: true);

void main() {
  late MockApplicationRepository repo;

  setUp(() {
    repo = MockApplicationRepository();
    when(() => repo.attendance('k1')).thenAnswer(
      (_) async => Success([AttendanceRecord(lessonId: 'd1', date: DateTime(2026, 12), status: AttendanceStatus.absent, makeUpAllowed: true)]),
    );
    when(() => repo.makeUpRequests()).thenAnswer(
      (_) async => const Success([
        MakeUpRequest(id: 't1', registrationId: 'k1', lessonId: 'd1', status: RequestStatus.pending),
        MakeUpRequest(id: 't2', registrationId: 'baska', lessonId: 'x'),
      ]),
    );
    when(() => repo.refundRequests()).thenAnswer((_) async => const Failure(NetworkException()));
    when(() => repo.remainingQuota('p1', childId: 'c1')).thenAnswer((_) async => const Success([RemainingQuota(name: 'Ay', remaining: 2, total: 8)]));
    when(() => repo.consents('k1')).thenAnswer((_) async => const Success([AcceptedConsent(title: 'KVKK')]));
  });

  test('yükleme: bu kaydın talepleri süzülür, yan bölüm hatası boş kalır, kalan hak çocukla sorulur', () async {
    final vm = ApplicationDetailViewModel(repo, _app);
    await vm.load();
    final d = (vm.state as ViewSuccess<ApplicationDetails>).data;
    expect(d.attendance.single.makeUpAllowed, isTrue);
    expect(d.makeUps.map((m) => m.id), ['t1']);
    expect(d.refunds, isEmpty);
    expect(d.quotas.single.remaining, 2);
    expect(d.consents.single.title, 'KVKK');
  });

  test('katılımlar düşerse hata; telafi hatası döner, başarıda yeniden yüklenir', () async {
    when(() => repo.attendance('k1')).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = ApplicationDetailViewModel(repo, _app);
    await vm.load();
    expect(vm.state, isA<ViewError<ApplicationDetails>>());

    when(() => repo.requestMakeUp('k1', lessonId: 'd1', reason: MakeUpReason.excuse, note: null))
        .thenAnswer((_) async => const Failure(ValidationException(code: 'telafi.kapali')));
    expect((await vm.requestMakeUp('d1', MakeUpReason.excuse, null))?.code, 'telafi.kapali');
    verify(() => repo.attendance('k1')).called(1);

    when(() => repo.requestRefund('k1', note: 'not')).thenAnswer((_) async => const Success(RefundResult(couponCode: 'K-1')));
    expect(await vm.requestRefund('not'), isNull);
    expect(vm.lastRefund?.couponCode, 'K-1');
    verify(() => repo.attendance('k1')).called(1);
  });
}
