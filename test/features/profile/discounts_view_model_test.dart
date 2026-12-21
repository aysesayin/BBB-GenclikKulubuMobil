import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/discount.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/discounts/view_model/discounts_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/view_model/picked_document.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'helpers.dart';

void main() {
  late MockProfileRepository repo;
  late DiscountsViewModel vm;

  const types = [
    DiscountType(id: 'ogrenci', name: 'Öğrenci', requiredDocument: 'e-Devlet öğrenci belgesi'),
    DiscountType(id: 'kardes', name: 'Kardeş', requiredDocument: 'Nüfus kayıt örneği'),
  ];
  final mine = [
    UserDiscount(id: 'dsc-1', typeId: 'ogrenci', typeName: 'Öğrenci', status: DiscountStatus.approved, validUntil: DateTime(2027, 6, 30)),
  ];
  const doc = PickedDocument(path: '/tmp/belge.jpg', name: 'belge.jpg', sizeBytes: 1024);
  const created = UserDiscount(id: 'dsc-new', typeId: 'kardes', typeName: 'Kardeş');

  setUp(() {
    repo = MockProfileRepository();
    when(() => repo.discountTypes()).thenAnswer((_) async => const Success(types));
    when(() => repo.discounts()).thenAnswer((_) async => Success(mine));
    vm = DiscountsViewModel(repo, clock: () => DateTime(2026, 10, 16));
  });

  DiscountsData data() => (vm.state as ViewSuccess<DiscountsData>).data;

  test('türler ve tanımlı indirimler yüklenir', () async {
    await vm.load();
    expect(data().types, hasLength(2));
    expect(data().mine.single.id, 'dsc-1');
  });

  test('tür / belge olmadan gönderilmez', () async {
    await vm.load();
    expect(await vm.submit(), isFalse);
    expect(vm.issue, DiscountFormIssue.noType);
    vm.selectType('kardes');
    expect(vm.selectedType?.requiredDocument, 'Nüfus kayıt örneği');
    expect(await vm.submit(), isFalse);
    expect(vm.issue, DiscountFormIssue.noDocument);
  });

  test('10 MB üstü belge reddedilir (sunucu sınırı)', () async {
    expect(PickedDocument.maxBytes, 10 * 1024 * 1024);
    vm.setDocument(const PickedDocument(path: '/b', name: 'b.jpg', sizeBytes: PickedDocument.maxBytes + 1));
    expect(vm.document, isNull);
    expect(vm.issue, DiscountFormIssue.tooLarge);
  });

  void stubCreate(ApiResult<UserDiscount> Function() result) => when(
    () => repo.createDiscount(any(), documentId: any(named: 'documentId'), idempotencyKey: any(named: 'idempotencyKey')),
  ).thenAnswer((_) async => result());

  void stubUpload(ApiResult<String> Function() result) => when(
    () => repo.uploadDiscountDocument(path: any(named: 'path'), fileName: any(named: 'fileName')),
  ).thenAnswer((_) async => result());

  test('önce belge yüklenir, başvuru belge kimliğiyle gider → listenin başına eklenir, form sıfırlanır', () async {
    final order = <String>[];
    when(() => repo.uploadDiscountDocument(path: any(named: 'path'), fileName: any(named: 'fileName'))).thenAnswer((_) async {
      order.add('upload');
      return const Success('belge-1');
    });
    when(
      () => repo.createDiscount(any(), documentId: any(named: 'documentId'), idempotencyKey: any(named: 'idempotencyKey')),
    ).thenAnswer((_) async {
      order.add('create');
      return const Success(created);
    });
    await vm.load();
    vm
      ..selectType('kardes')
      ..setDocument(doc);
    expect(await vm.submit(), isTrue);
    expect(order, ['upload', 'create']);
    verify(() => repo.uploadDiscountDocument(path: '/tmp/belge.jpg', fileName: 'belge.jpg')).called(1);
    verify(() => repo.createDiscount('kardes', documentId: 'belge-1', idempotencyKey: any(named: 'idempotencyKey'))).called(1);
    expect(data().mine.first.id, 'dsc-new');
    expect(vm.selectedTypeId, isNull);
    expect(vm.document, isNull);
  });

  test('yükleme başarısızsa başvuru gönderilmez', () async {
    stubUpload(() => const Failure(NetworkException()));
    stubCreate(() => const Success(created));
    await vm.load();
    vm
      ..selectType('kardes')
      ..setDocument(doc);
    expect(await vm.submit(), isFalse);
    expect(vm.error, isA<NetworkException>());
    verifyNever(() => repo.createDiscount(any(), documentId: any(named: 'documentId'), idempotencyKey: any(named: 'idempotencyKey')));
  });

  test('başvuru düşerse tekrar denemede aynı belge yeniden yüklenmez', () async {
    stubUpload(() => const Success('belge-1'));
    stubCreate(() => const Failure(NetworkException()));
    await vm.load();
    vm
      ..selectType('kardes')
      ..setDocument(doc);
    expect(await vm.submit(), isFalse);
    stubCreate(() => const Success(created));
    expect(await vm.submit(), isTrue);
    verify(() => repo.uploadDiscountDocument(path: any(named: 'path'), fileName: any(named: 'fileName'))).called(1);
    verify(() => repo.createDiscount('kardes', documentId: 'belge-1', idempotencyKey: any(named: 'idempotencyKey'))).called(2);
  });

  test('sunucu belgeyi kabul etmezse (indirim.belge_gecersiz) tekrar denemede belge yeniden yüklenir', () async {
    stubUpload(() => const Success('belge-1'));
    stubCreate(() => const Failure(ValidationException(code: 'indirim.belge_gecersiz')));
    await vm.load();
    vm
      ..selectType('kardes')
      ..setDocument(doc);
    expect(await vm.submit(), isFalse);
    expect(await vm.submit(), isFalse);
    verify(() => repo.uploadDiscountDocument(path: any(named: 'path'), fileName: any(named: 'fileName'))).called(2);
  });

  test('yenile: reddedilen indirimin türü seçilir', () async {
    await vm.load();
    vm.renew(const UserDiscount(id: 'x', typeId: 'kardes', status: DiscountStatus.rejected));
    expect(vm.selectedTypeId, 'kardes');
  });

  test('effectiveStatus: 15 gün içinde biten onaylı indirim "süresi doluyor"', () {
    final today = DateTime(2026, 10, 16);
    expect(
      UserDiscount(id: 'a', typeId: 't', status: DiscountStatus.approved, validUntil: DateTime(2026, 10, 30)).effectiveStatus(today),
      DiscountStatus.expiring,
    );
    expect(
      UserDiscount(id: 'a', typeId: 't', status: DiscountStatus.approved, validUntil: DateTime(2027, 6, 30)).effectiveStatus(today),
      DiscountStatus.approved,
    );
    expect(
      UserDiscount(id: 'a', typeId: 't', status: DiscountStatus.approved, validUntil: DateTime(2026, 10, 1)).effectiveStatus(today),
      DiscountStatus.expired,
    );
  });

  test('belge gerekmeyen türde belgesiz gönderilir, yükleme yapılmaz', () async {
    when(() => repo.discountTypes()).thenAnswer(
      (_) async => const Success([DiscountType(id: 'kardes', name: 'Kardeş', documentRequired: false)]),
    );
    stubCreate(() => const Success(created));
    await vm.load();
    vm.selectType('kardes');
    expect(await vm.submit(), isTrue);
    verifyNever(() => repo.uploadDiscountDocument(path: any(named: 'path'), fileName: any(named: 'fileName')));
    verify(() => repo.createDiscount('kardes', idempotencyKey: any(named: 'idempotencyKey'))).called(1);
    expect(data().mine.first.id, 'dsc-new');
  });
}
