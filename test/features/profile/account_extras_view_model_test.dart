import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/account_extras.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/account_ops.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_profile.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/account_extras_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/qualifications/view_model/qualification_apply_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/qualifications/view_model/qualifications_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/report_card/view_model/report_card_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/settings/view_model/login_links_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'helpers.dart';

class _MockExtras extends Mock implements AccountExtrasRepository {}

const _child = ChildProfile(id: 'c1', displayName: 'Deniz', age: 9);
const _pending = Qualification(id: 'n1', type: 'engelli', status: QualificationStatus.pending, source: 'belge');
const _approved = Qualification(id: 'n2', type: 'ogrenci', status: QualificationStatus.approved, source: 'ogrenim_servisi');
const _list = QualificationList(items: [_pending, _approved], applicableTypes: ['gazi', 'engelli']);
const _doc = QualificationDocument(path: '/a/b.jpg', mime: 'image/jpeg', sizeBytes: 1000);

void main() {
  late _MockExtras extras;
  late MockProfileRepository profile;

  setUpAll(() {
    registerProfileFallbacks();
    registerFallbackValue(<QualificationDocument>[]);
  });

  setUp(() {
    extras = _MockExtras();
    profile = MockProfileRepository();
    when(() => profile.children()).thenAnswer((_) async => const Success([_child]));
    when(() => profile.accountOperations()).thenAnswer((_) async => const Success(AccountOps.allOpen));
  });

  group('ReportCardViewModel', () {
    test('geçmiş yeniden eskiye sıralanır, doluluk üst sınırdan', () async {
      when(() => extras.reportCard()).thenAnswer(
        (_) async => Success(
          ReportCard(
            score: 40,
            delayMinutes: 0,
            permission: ReportCardPermission.normal,
            history: [
              ReportCardEntry(id: 'a', event: 'KATILIM_VAR', change: 1, after: 40, at: DateTime(2026, 11)),
              ReportCardEntry(id: 'b', event: 'KATILIM_YOK', change: -5, after: 39, at: DateTime(2026, 12)),
            ],
          ),
        ),
      );
      final vm = ReportCardViewModel(extras);
      await vm.load();
      expect(vm.state.dataOrNull!.history.map((e) => e.id), ['b', 'a']);
      expect(vm.fill, 0.4);
    });

    test('hata ekranda kalır', () async {
      when(() => extras.reportCard()).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = ReportCardViewModel(extras);
      await vm.load();
      expect(vm.state, isA<ViewError<ReportCard>>());
    });
  });

  group('QualificationsViewModel', () {
    var reconnects = 0;
    AppException? reconnectResult;
    QualificationsViewModel build() => QualificationsViewModel(
      extras,
      profile,
      keyFactory: () => 'key-1',
      reconnect: () async {
        reconnects++;
        return reconnectResult;
      },
    );

    setUp(() {
      reconnects = 0;
      reconnectResult = null;
      when(() => extras.qualifications(childId: any(named: 'childId'))).thenAnswer((_) async => const Success(_list));
    });

    test('işlem yakında: liste istenmez', () async {
      when(() => profile.accountOperations()).thenAnswer((_) async => const Success(AccountOps.allSoon));
      final vm = build();
      await vm.load();
      expect(vm.opState, AccountOpState.soon);
      verifyNever(() => extras.qualifications(childId: any(named: 'childId')));
    });

    test('açık: liste ve çocuklar; kişi seçimi çocuk sorgusuyla yeniden yükler', () async {
      final vm = build();
      await vm.load();
      expect((vm.opState, vm.children.single.id, vm.canApply), (AccountOpState.open, 'c1', true));
      await vm.selectPerson('c1');
      verify(() => extras.qualifications(childId: 'c1')).called(1);
      expect(vm.childName, 'Deniz');
    });

    test('scope_yetersiz → yeniden bağlan; başarılı bağlanma durumu baştan okur', () async {
      when(() => extras.qualifications(childId: any(named: 'childId')))
          .thenAnswer((_) async => const Failure(ValidationException(code: 'nitelik_basvuru.scope_yetersiz')));
      final vm = build();
      await vm.load();
      expect(vm.opState, AccountOpState.reconnect);
      when(() => extras.qualifications(childId: any(named: 'childId'))).thenAnswer((_) async => const Success(_list));
      await vm.reconnect();
      expect((reconnects, vm.opState), (1, AccountOpState.open));
      verify(() => profile.accountOperations()).called(2);
    });

    test('kapalı (503) → yakında; bağlanma iptali hata göstermez', () async {
      when(() => extras.qualifications(childId: any(named: 'childId')))
          .thenAnswer((_) async => const Failure(MaintenanceException(code: 'nitelik_basvuru.kapali')));
      final vm = build();
      await vm.load();
      expect(vm.opState, AccountOpState.soon);
      reconnectResult = const CancelledException();
      await vm.reconnect();
      expect(vm.error, isNull);
    });

    test('geri çekme: başarıda bildirim + yenileme; 409 hata olarak kalır', () async {
      when(() => extras.withdrawQualification(any(), key: any(named: 'key'), childId: any(named: 'childId')))
          .thenAnswer((_) async => const Success(null));
      final vm = build();
      await vm.load();
      expect(await vm.withdraw(_pending), isTrue);
      expect(vm.notice, QualificationNotice.withdrawn);
      verify(() => extras.withdrawQualification('n1', key: 'key-1')).called(1);
      expect(await vm.withdraw(_approved), isFalse);
      when(() => extras.withdrawQualification(any(), key: any(named: 'key'), childId: any(named: 'childId')))
          .thenAnswer((_) async => const Failure(ConflictException(code: 'nitelik_basvuru.geri_cekilemez')));
      expect(await vm.withdraw(_pending), isFalse);
      expect(vm.error?.code, 'nitelik_basvuru.geri_cekilemez');
    });
  });

  group('QualificationApplyViewModel', () {
    var keys = 0;
    QualificationApplyViewModel build({List<String> types = const ['gazi', 'engelli', 'sehit_yakini'], String? childId}) =>
        QualificationApplyViewModel(extras, types: types, childId: childId, keyFactory: () => 'k${++keys}');

    void stubApply(ApiResult<String> result) => when(
      () => extras.applyQualification(
        type: any(named: 'type'),
        detail: any(named: 'detail'),
        documents: any(named: 'documents'),
        key: any(named: 'key'),
        childId: any(named: 'childId'),
      ),
    ).thenAnswer((_) async => result);

    setUp(() => keys = 0);

    test('türler tasarım sırasıyla; tek tür önceden seçili', () {
      expect(build().types, ['engelli', 'sehit_yakini', 'gazi']);
      expect(build(types: ['gazi']).type, 'gazi');
    });

    test('eksik alanlar istek atmadan işaretlenir', () async {
      final vm = build()..setType('engelli');
      expect(await vm.submit(), isFalse);
      expect(vm.issues, {QualificationFormIssue.rate, QualificationFormIssue.documents, QualificationFormIssue.consent});
      vm.setType('sehit_yakini');
      await vm.submit();
      expect(vm.issues, contains(QualificationFormIssue.relation));
      verifyNever(
        () => extras.applyQualification(
          type: any(named: 'type'),
          detail: any(named: 'detail'),
          documents: any(named: 'documents'),
          key: any(named: 'key'),
          childId: any(named: 'childId'),
        ),
      );
    });

    test('10 MB üstü belge eklenmez; en çok 3 belge', () {
      final vm = build()..addDocument(const QualificationDocument(path: 'x', mime: 'image/png', sizeBytes: 11 * 1024 * 1024));
      expect(vm.documents, isEmpty);
      expect(vm.issues, {QualificationFormIssue.documentTooLarge});
      vm
        ..addDocument(_doc)
        ..addDocument(_doc)
        ..addDocument(_doc)
        ..addDocument(_doc);
      expect((vm.documents.length, vm.canAddDocument), (3, false));
    });

    test('gönderim: ayrıntı ve çocuk geçer; ağ hatasında aynı key, girdi değişince yeni', () async {
      stubApply(const Failure(NetworkException()));
      final vm = build(childId: 'c1')
        ..setType('engelli')
        ..setRate('45')
        ..addDocument(_doc)
        ..setConsent(true);
      expect(await vm.submit(), isFalse);
      expect(await vm.submit(), isFalse);
      verify(() => extras.applyQualification(type: 'engelli', detail: {'engelOrani': '45'}, documents: [_doc], key: 'k1', childId: 'c1'))
          .called(2);
      vm.setRate('50');
      stubApply(const Success('n9'));
      expect(await vm.submit(), isTrue);
      verify(() => extras.applyQualification(type: 'engelli', detail: {'engelOrani': '50'}, documents: [_doc], key: 'k2', childId: 'c1'))
          .called(1);
    });

    test('merkez engeli (yeniden giriş) blocked olarak döner, hata gösterilmez', () async {
      stubApply(const Failure(ValidationException(code: 'merkezi_kimlik.yeniden_giris')));
      final vm = build(types: ['gazi'])
        ..addDocument(_doc)
        ..setConsent(true);
      expect(await vm.submit(), isFalse);
      expect(vm.blocked, AccountOpState.reconnect);
      expect(vm.error, isNull);
    });
  });

  group('LoginLinksViewModel', () {
    const link = LoginLink(id: 'g1', method: 'GOOGLE_OAUTH');

    test('liste yüklenir; kaldırma listeden çıkarır', () async {
      when(() => extras.loginLinks()).thenAnswer((_) async => const Success([link]));
      when(() => extras.removeLoginLink('g1')).thenAnswer((_) async => const Success(null));
      final vm = LoginLinksViewModel(extras);
      await vm.load();
      expect(vm.items, [link]);
      expect(await vm.remove('g1'), isTrue);
      expect(vm.items, isEmpty);
    });

    test('son yöntem (422) hata olarak kalır; 404 listeden düşer', () async {
      when(() => extras.loginLinks()).thenAnswer((_) async => const Success([link]));
      when(() => extras.removeLoginLink('g1')).thenAnswer((_) async => const Failure(ValidationException(code: 'giris.son_yontem')));
      final vm = LoginLinksViewModel(extras);
      await vm.load();
      expect(await vm.remove('g1'), isFalse);
      expect(vm.items.length, 1);
      expect(vm.error, isA<ValidationException>());
      when(() => extras.removeLoginLink('g1')).thenAnswer((_) async => const Failure(NotFoundException()));
      expect(await vm.remove('g1'), isTrue);
      expect(vm.items, isEmpty);
      expect(vm.error, isNull);
    });

    test('okunamazsa bölüm boş kalır', () async {
      when(() => extras.loginLinks()).thenAnswer((_) async => const Failure(NetworkException()));
      final vm = LoginLinksViewModel(extras);
      await vm.load();
      expect(vm.items, isEmpty);
    });
  });
}
