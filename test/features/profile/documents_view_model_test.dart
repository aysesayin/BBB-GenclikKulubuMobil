import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_profile.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/user_document.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/documents/view_model/documents_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/view_model/picked_document.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'helpers.dart';

void main() {
  late MockProfileRepository repo;
  const ela = ChildProfile(id: 'c1', displayName: 'Ela Ö.', initial: 'E', age: 10);
  final doc = UserDocument(id: 'b1', fileName: 'izin.jpg', state: DocumentState.scanning, createdAt: DateTime(2026, 12, 2));
  const small = PickedDocument(path: '/tmp/izin.jpg', name: 'izin.jpg', sizeBytes: 1000);

  setUpAll(registerProfileFallbacks);

  setUp(() {
    repo = MockProfileRepository();
    when(() => repo.documents()).thenAnswer((_) async => const Success([]));
    when(() => repo.children()).thenAnswer((_) async => const Success([ela]));
    when(
      () => repo.uploadDocument(
        path: any(named: 'path'),
        fileName: any(named: 'fileName'),
        childId: any(named: 'childId'),
        type: any(named: 'type'),
      ),
    ).thenAnswer((_) async => const Success<void>(null));
  });

  test('başvurudan gelen çocuk ve tür seçili; listede olmayan çocuk → kişinin kendisi', () async {
    final vm = DocumentsViewModel(repo, ownerId: 'c1', type: DocumentTypes.parentConsent);
    await vm.load();
    expect((vm.ownerId, vm.type), ('c1', DocumentTypes.parentConsent));

    final stale = DocumentsViewModel(repo, ownerId: 'silinmis');
    await stale.load();
    expect(stale.ownerId, isNull);
  });

  test('yükleme: seçili sahip ve türle gider, liste yenilenir, form temizlenir', () async {
    final vm = DocumentsViewModel(repo, ownerId: 'c1', type: DocumentTypes.parentConsent);
    await vm.load();
    expect(vm.canUpload, isFalse);
    vm.pick(small);
    when(() => repo.documents()).thenAnswer((_) async => Success([doc]));
    expect(await vm.upload(), isNull);
    verify(() => repo.uploadDocument(path: '/tmp/izin.jpg', fileName: 'izin.jpg', childId: 'c1', type: 'VELI_IZIN_BELGESI')).called(1);
    expect(vm.picked, isNull);
    expect(vm.state.dataOrNull, [doc]);
  });

  test('büyük dosya yüklenmez; sunucu hatası döner ve seçim korunur', () async {
    final vm = DocumentsViewModel(repo);
    await vm.load();
    vm.pick(const PickedDocument(path: '/tmp/b.jpg', name: 'b.jpg', sizeBytes: PickedDocument.maxBytes + 1));
    expect((vm.tooLarge, vm.canUpload), (true, false));

    vm.pick(small);
    when(
      () => repo.uploadDocument(
        path: any(named: 'path'),
        fileName: any(named: 'fileName'),
        childId: any(named: 'childId'),
        type: any(named: 'type'),
      ),
    ).thenAnswer((_) async => const Failure<void>(ValidationException(code: 'dosya.gecersiz')));
    expect((await vm.upload())?.code, 'dosya.gecersiz');
    expect(vm.picked, small);
  });
}
