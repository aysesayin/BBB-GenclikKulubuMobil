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

  test('belge incelemesindeki kayıtta belgeler okunur; yeniden yükleme çocukla gider, başarıda yeniden yüklenir', () async {
    const app = Application(
      id: 'k1',
      title: 'Yüzme',
      status: ApplicationStatus.documentReview,
      sourceId: 'p1',
      childId: 'c1',
      documentReview: DocumentReview.returned,
    );
    const doc = RegistrationDocument(id: 'kb1', name: 'Sağlık raporu', decision: DocumentDecision.rejected);
    when(() => repo.documents('k1')).thenAnswer((_) async => const Success([doc]));
    final vm = ApplicationDetailViewModel(repo, app);
    await vm.load();
    expect((vm.state as ViewSuccess<ApplicationDetails>).data.documents.single.canReupload, isTrue);

    when(() => repo.reuploadDocument('k1', 'kb1', path: '/a.jpg', name: 'a.jpg', childId: 'c1')).thenAnswer((_) async => const Success(null));
    expect(await vm.reuploadDocument(doc, path: '/a.jpg', name: 'a.jpg'), isNull);
    verify(() => repo.documents('k1')).called(2);
  });

  test('belge incelemesi olmayan kayıtta belgeler sorulmaz', () async {
    final vm = ApplicationDetailViewModel(repo, _app);
    await vm.load();
    verifyNever(() => repo.documents(any()));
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
  });
}
