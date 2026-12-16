import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/delete_request.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/support.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/support/view_model/support_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/profile/view_model/picked_document.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'helpers.dart';

void main() {
  late MockSupportRepository support;
  late MockProfileRepository profile;
  late SupportViewModel vm;

  final old = SupportTicket(id: 't1', number: '24817', subject: 'Dolap', createdAt: DateTime(2026, 10, 12), status: TicketStatus.answered);
  final fresh = SupportTicket(id: 't2', number: '25010', subject: 'Yeni', category: 'Tesis & Ekipman', createdAt: DateTime(2026, 10, 16));
  const faq = [FaqItem(id: 'f1', question: 'S?', answer: 'C.'), FaqItem(id: 'f2', question: 'S2?', answer: 'C2.')];
  const topics = [SupportCategory(id: 'k1', name: 'Kayıt & Ödeme'), SupportCategory(id: 'k2', name: 'Tesis & Ekipman')];

  setUpAll(registerProfileFallbacks);

  setUp(() {
    support = MockSupportRepository();
    profile = MockProfileRepository();
    when(() => support.tickets()).thenAnswer((_) async => Success([old]));
    when(() => support.faq()).thenAnswer((_) async => const Success(faq));
    when(() => support.categories()).thenAnswer((_) async => const Success(topics));
    vm = SupportViewModel(support, profile);
  });

  SupportData data() => (vm.state as ViewSuccess<SupportData>).data;

  void stubSubmit(ApiResult<SupportTicket> r) => when(
    () => support.submit(
      categoryId: any(named: 'categoryId'),
      subject: any(named: 'subject'),
      message: any(named: 'message'),
      attachmentPath: any(named: 'attachmentPath'),
      attachmentName: any(named: 'attachmentName'),
    ),
  ).thenAnswer((_) async => r);

  test('talepler + SSS yüklenir; SSS hatası ekranı düşürmez', () async {
    await vm.load();
    expect(data().faq, hasLength(2));
    when(() => support.faq()).thenAnswer((_) async => const Failure(ServerException()));
    await vm.load();
    expect(data().faq, isEmpty);
  });

  test('konular API\'den gelir; alınamazsa liste boş, ekran yine açılır', () async {
    await vm.load();
    expect(data().categories, topics);
    expect(vm.categoryId, isNull);
    when(() => support.categories()).thenAnswer((_) async => const Failure(ServerException()));
    await vm.load();
    expect(data().categories, isEmpty);
    expect(data().tickets, hasLength(1));
  });

  test('konu seçilmeden, kısa başlık ya da kısa mesajla gönderilmez', () async {
    await vm.load();
    expect(await vm.submit(subject: 'Dolap', message: 'Bu yeterince uzun bir mesaj.'), isNull);
    expect(vm.issue, SupportFormIssue.topicMissing);
    vm.setCategory('k2');
    expect(vm.issue, isNull);
    expect(await vm.submit(subject: ' a ', message: 'Bu yeterince uzun bir mesaj.'), isNull);
    expect(vm.issue, SupportFormIssue.subjectShort);
    expect(await vm.submit(subject: 'Dolap', message: 'kısa'), isNull);
    expect(vm.issue, SupportFormIssue.messageShort);
    verifyNever(
      () => support.submit(
        categoryId: any(named: 'categoryId'),
        subject: any(named: 'subject'),
        message: any(named: 'message'),
        attachmentPath: any(named: 'attachmentPath'),
        attachmentName: any(named: 'attachmentName'),
      ),
    );
  });

  test('panelden kapatılan konu yenilemede seçimden düşer', () async {
    await vm.load();
    vm.setCategory('k1');
    when(() => support.categories()).thenAnswer((_) async => const Success([SupportCategory(id: 'k2', name: 'Tesis & Ekipman')]));
    await vm.load();
    expect(vm.categoryId, isNull);
  });

  test('konu, başlık, mesaj ve ek gönderilir; yeni talep başa eklenir, ek temizlenir', () async {
    stubSubmit(Success(fresh));
    await vm.load();
    vm
      ..setCategory('k2')
      ..setAttachment(const PickedDocument(path: '/e.jpg', name: 'e.jpg', sizeBytes: 10));
    final t = await vm.submit(subject: '  Havuz dolabı  ', message: '  Havuz dolabı kırık, 12 Ekim akşamı.  ');
    expect(t, fresh);
    verify(
      () => support.submit(
        categoryId: 'k2',
        subject: 'Havuz dolabı',
        message: 'Havuz dolabı kırık, 12 Ekim akşamı.',
        attachmentPath: '/e.jpg',
        attachmentName: 'e.jpg',
      ),
    ).called(1);
    expect(data().tickets.map((e) => e.id), ['t2', 't1']);
    expect(data().categories, topics);
    expect(vm.attachment, isNull);
    expect(vm.categoryId, 'k2');
  });

  test('gönderim hatası saklanır', () async {
    stubSubmit(const Failure(NetworkException()));
    await vm.load();
    vm.setCategory('k1');
    expect(await vm.submit(subject: 'Ödeme', message: 'Bu yeterince uzun bir mesaj.'), isNull);
    expect(vm.error, isA<NetworkException>());
    expect(vm.sending, isFalse);
  });

  test('ek yüklenemezse talep yine listeye eklenir, form temizlenir; ikinci talep açılmaz', () async {
    stubSubmit(Failure(const NetworkException(), cached: fresh));
    await vm.load();
    vm
      ..setCategory('k1')
      ..setAttachment(const PickedDocument(path: '/e.jpg', name: 'e.jpg', sizeBytes: 10));
    final t = await vm.submit(subject: 'Ödeme', message: 'Bu yeterince uzun bir mesaj.');
    expect(t, fresh);
    expect(data().tickets.map((e) => e.id), ['t2', 't1']);
    expect(vm.attachment, isNull);
    expect(vm.attachmentFailed, isTrue);
    expect(vm.error, isA<NetworkException>());
    expect(vm.sending, isFalse);
    // Uyarı form temizlenince ya da sonraki gönderimde düşer.
    vm.clearIssue();
    expect(vm.attachmentFailed, isFalse);
    expect(vm.error, isNull);
  });

  test('ek uyarısı sonraki gönderimde sıfırlanır', () async {
    stubSubmit(Failure(const NetworkException(), cached: fresh));
    await vm.load();
    vm.setCategory('k1');
    await vm.submit(subject: 'Ödeme', message: 'Bu yeterince uzun bir mesaj.');
    expect(vm.attachmentFailed, isTrue);
    stubSubmit(Success(fresh));
    await vm.submit(subject: 'Ödeme', message: 'Bu da yeterince uzun bir mesaj.');
    expect(vm.attachmentFailed, isFalse);
    expect(vm.error, isNull);
    expect(data().tickets.map((e) => e.id), ['t2', 't1']);
  });

  test('SSS akordeonu tek satır açar', () {
    expect(vm.openFaq, 0);
    vm.toggleFaq(1);
    expect(vm.openFaq, 1);
    vm.toggleFaq(1);
    expect(vm.openFaq, -1);
  });

  test('büyük ek reddedilir', () {
    vm.setAttachment(const PickedDocument(path: '/x', name: 'x', sizeBytes: PickedDocument.maxBytes + 1));
    expect(vm.attachment, isNull);
    expect(vm.issue, SupportFormIssue.tooLarge);
  });

  test('KVKK silme talebi', () async {
    when(() => profile.requestDeletion()).thenAnswer((_) async => Success(demoReceipt));
    expect(await vm.requestDeletion(), isA<Success<DeleteRequestReceipt>>());
    verify(() => profile.requestDeletion()).called(1);
  });
}
