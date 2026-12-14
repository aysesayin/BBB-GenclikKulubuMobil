import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/buan_task_events.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/detail/view_model/task_detail_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../buan_fixtures.dart';

void main() {
  late MockBuanRepository repo;

  setUp(() {
    repo = MockBuanRepository(balance: 12450);
    when(() => repo.tasks()).thenAnswer(
      (_) async => Success([
        BuanTaskGroup(
          id: 'once',
          title: 'Tek Seferlik',
          tasks: [
            task(BuanTaskType.follow, id: 'tsk-follow'),
            task(BuanTaskType.volunteer, id: 'tsk-volunteer'),
            task(BuanTaskType.biko, id: 'tsk-biko'),
            task(BuanTaskType.idea, id: 'tsk-idea'),
            task(BuanTaskType.unknown, id: 'tsk-unknown'),
            task(BuanTaskType.follow, id: 'tsk-locked', status: BuanTaskStatus.locked),
            task(BuanTaskType.volunteer, id: 'tsk-pending', status: BuanTaskStatus.pending),
            task(BuanTaskType.survey, id: 'tsk-anket').copyWith(automatic: true),
            task(BuanTaskType.qr, id: 'tsk-gelis').copyWith(automatic: true),
            task(BuanTaskType.survey, id: 'tsk-anket-bitti', status: BuanTaskStatus.done).copyWith(automatic: true),
            task(BuanTaskType.survey, id: 'tsk-anket-sablon').copyWith(automatic: true, surveyTemplateId: '7'),
          ],
        ),
      ]),
    );
    when(
      () => repo.completeTask(any(), declared: any(named: 'declared')),
    ).thenAnswer((_) async => const Success(TaskCompleteResult(status: BuanTaskStatus.pending)));
  });

  Future<TaskDetailViewModel> load(String id) async {
    final vm = TaskDetailViewModel(repo, taskId: id);
    await vm.load();
    return vm;
  }

  test('görevi listeden id ile bulur', () async {
    final vm = await load('tsk-follow');
    expect(vm.task?.id, 'tsk-follow');
    expect(vm.state, isA<ViewSuccess<BuanTask>>());
  });

  test('listede yoksa NotFound hatası', () async {
    final vm = await load('tsk-yok');
    expect((vm.state as ViewError<BuanTask>).error, isA<NotFoundException>());
  });

  test('liste hatası aynen geçer', () async {
    when(() => repo.tasks()).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = await load('tsk-follow');
    expect((vm.state as ViewError<BuanTask>).isOffline, isTrue);
  });

  test('türe göre ana eylem', () async {
    expect((await load('tsk-follow')).primaryAction, TaskPrimaryAction.declare);
    expect((await load('tsk-volunteer')).primaryAction, TaskPrimaryAction.apply);
    expect((await load('tsk-biko')).primaryAction, TaskPrimaryAction.openBiko);
    expect((await load('tsk-idea')).primaryAction, TaskPrimaryAction.openIdea);
    expect((await load('tsk-unknown')).primaryAction, TaskPrimaryAction.none);
    expect((await load('tsk-locked')).primaryAction, TaskPrimaryAction.none);
    expect((await load('tsk-pending')).primaryAction, TaskPrimaryAction.none);
  });

  test('otomatik görevde "Yaptım" yok; anket görevi anketlere götürür', () async {
    expect((await load('tsk-anket')).primaryAction, TaskPrimaryAction.openSurveys);
    expect((await load('tsk-gelis')).primaryAction, TaskPrimaryAction.openQrScan);
    expect((await load('tsk-anket-bitti')).primaryAction, TaskPrimaryAction.none);
  });

  /// Tamamlamadan sonra sunucunun döndüreceği görev listesi.
  void serveAfter(BuanTask t) => when(() => repo.tasks()).thenAnswer(
    (_) async => Success([BuanTaskGroup(id: 'once', title: 'Tek Seferlik', tasks: [t])]),
  );

  test('takip beyanı: declared=true gönderir, görev sunucudan yeniden okunur (pending)', () async {
    final vm = await load('tsk-follow');
    serveAfter(task(BuanTaskType.follow, id: 'tsk-follow', status: BuanTaskStatus.pending));
    expect(await vm.complete(), isTrue);
    verify(() => repo.completeTask('tsk-follow', declared: true)).called(1);
    verify(() => repo.tasks()).called(2);
    expect(vm.task?.status, BuanTaskStatus.pending);
    expect(vm.primaryAction, TaskPrimaryAction.none);
    expect(vm.submitting, isFalse);
  });

  test('gönüllü başvurusu: declared=false', () async {
    final vm = await load('tsk-volunteer');
    serveAfter(task(BuanTaskType.volunteer, id: 'tsk-volunteer', status: BuanTaskStatus.pending));
    expect(await vm.complete(), isTrue);
    verify(() => repo.completeTask('tsk-volunteer', declared: false)).called(1);
    expect(vm.task?.status, BuanTaskStatus.pending);
  });

  test('başarı: yeniden okuma iskeletsiz, sürerken buton meşgul; liste olayı ateşlenir', () async {
    final vm = await load('tsk-follow');
    serveAfter(task(BuanTaskType.follow, id: 'tsk-follow', status: BuanTaskStatus.pending));
    final events = BuanTaskEvents.changes.value;
    final seen = <(Type, bool)>[];
    vm.addListener(() => seen.add((vm.state.runtimeType, vm.submitting)));
    expect(await vm.complete(), isTrue);
    expect(seen.map((s) => s.$1), everyElement(ViewSuccess<BuanTask>), reason: 'ViewLoading → iskelet yok');
    expect(seen.last.$2, isFalse);
    expect(seen.where((s) => s.$2), isNotEmpty);
    expect(BuanTaskEvents.changes.value, events + 1);
  });

  test('yeniden okuma başarısızsa tamamlama yanıtındaki durum gösterilir', () async {
    final vm = await load('tsk-follow');
    when(() => repo.tasks()).thenAnswer((_) async => const Failure(NetworkException()));
    expect(await vm.complete(), isTrue);
    expect(vm.state, isA<ViewSuccess<BuanTask>>());
    expect(vm.task?.status, BuanTaskStatus.pending);
  });

  test('yeniden okuma önbellekten dönerse (eski veri) tamamlama yanıtı kullanılır', () async {
    final vm = await load('tsk-follow');
    when(() => repo.tasks()).thenAnswer(
      (_) async => Success([
        BuanTaskGroup(id: 'once', title: 'Tek Seferlik', tasks: [task(BuanTaskType.follow, id: 'tsk-follow')]),
      ], fromCache: true),
    );
    expect(await vm.complete(), isTrue);
    expect(vm.task?.status, BuanTaskStatus.pending);
  });

  test('sunucu hatası: durum değişmez, error dolar ve temizlenir', () async {
    when(
      () => repo.completeTask(any(), declared: any(named: 'declared')),
    ).thenAnswer((_) async => const Failure(ConflictException()));
    final vm = await load('tsk-follow');
    expect(await vm.complete(), isFalse);
    expect(vm.error, isA<ConflictException>());
    expect(vm.task?.status, BuanTaskStatus.available);
    expect(vm.submitting, isFalse);
    vm.clearError();
    expect(vm.error, isNull);
  });

  test('422 (dönem hakkı doldu): görev yeniden okunur, buton aynı isteği tekrar göndermez', () async {
    when(() => repo.completeTask(any(), declared: any(named: 'declared'))).thenAnswer(
      (_) async => const Failure(ValidationException(code: 'buan.donem_hakki_doldu')),
    );
    final vm = await load('tsk-follow');
    serveAfter(task(BuanTaskType.follow, id: 'tsk-follow', status: BuanTaskStatus.locked));
    final events = BuanTaskEvents.changes.value;
    expect(await vm.complete(), isFalse);
    expect(vm.error, isA<ValidationException>());
    verify(() => repo.tasks()).called(2);
    expect(vm.task?.status, BuanTaskStatus.locked);
    expect(vm.primaryAction, TaskPrimaryAction.none);
    expect(vm.submitting, isFalse);
    expect(BuanTaskEvents.changes.value, events, reason: 'sunucuda ilerleme yok');
  });

  test('ağ hatası: görev yeniden okunmaz', () async {
    when(
      () => repo.completeTask(any(), declared: any(named: 'declared')),
    ).thenAnswer((_) async => const Failure(NetworkException()));
    final vm = await load('tsk-follow');
    expect(await vm.complete(), isFalse);
    expect(vm.error, isA<NetworkException>());
    verify(() => repo.tasks()).called(1);
    expect(vm.task?.status, BuanTaskStatus.available);
  });

  test('çift dokunuş: gönderim sürerken ikinci çağrı yok sayılır', () async {
    final vm = await load('tsk-follow');
    final first = vm.complete();
    expect(await vm.complete(), isFalse);
    await first;
    verify(() => repo.completeTask(any(), declared: any(named: 'declared'))).called(1);
  });

  group('canlı beyan görevi', () {
    BuanTask declare({bool requiresText = false, bool needsApproval = true, String? link}) => BuanTask(
      id: 'tsk-beyan',
      type: BuanTaskType.declare,
      title: 'Kütüphanede kitap oku',
      points: 50,
      requiresText: requiresText,
      needsApproval: needsApproval,
      link: link,
    );

    void serve(BuanTask t, TaskCompleteResult result) {
      when(() => repo.tasks()).thenAnswer(
        (_) async => Success([BuanTaskGroup(id: 'weekly', title: 'Haftalık', tasks: [t])]),
      );
      when(
        () => repo.completeTask(any(), declared: any(named: 'declared'), text: any(named: 'text')),
      ).thenAnswer((_) async => Success(result));
    }

    void serveList(BuanTask t) => when(() => repo.tasks()).thenAnswer(
      (_) async => Success([BuanTaskGroup(id: 'weekly', title: 'Haftalık', tasks: [t])]),
    );

    test('metin zorunluysa en az 10 karakter girilene dek gönderilmez; metin kırpılıp gönderilir', () async {
      serve(declare(requiresText: true), const TaskCompleteResult(status: BuanTaskStatus.pending));
      final vm = await load('tsk-beyan');
      expect(vm.primaryAction, TaskPrimaryAction.report);
      expect(vm.canSubmit, isFalse);
      expect(await vm.complete(), isFalse);
      vm.setText('  kısa  ');
      expect(vm.canSubmit, isFalse);
      vm.setText('  Kitabımı okudum, özetini yazdım  ');
      expect(vm.canSubmit, isTrue);
      serveList(declare(requiresText: true).copyWith(status: BuanTaskStatus.pending));
      expect(await vm.complete(), isTrue);
      verify(() => repo.completeTask('tsk-beyan', declared: true, text: 'Kitabımı okudum, özetini yazdım')).called(1);
      expect(vm.task?.status, BuanTaskStatus.pending);
      expect(vm.awarded, isNull);
    });

    test('onaysız beyan: puan hemen yüklenir, görev biter; zorunlu değilse metin gönderilmez', () async {
      serve(declare(needsApproval: false), const TaskCompleteResult(status: BuanTaskStatus.done, awarded: 50));
      final vm = await load('tsk-beyan');
      expect(vm.canSubmit, isTrue);
      serveList(declare(needsApproval: false).copyWith(status: BuanTaskStatus.done));
      expect(await vm.complete(), isTrue);
      verify(() => repo.completeTask('tsk-beyan', declared: true)).called(1);
      expect(vm.awarded, 50);
      expect(vm.task?.isDone, isTrue);
      expect(vm.primaryAction, TaskPrimaryAction.none);
    });

    test('tekrarlı onaysız beyan (Haftada 3): ilk tamamlamadan sonra sunucu 1/3 YAPILABILIR dönerse görev açık kalır', () async {
      final weekly = declare(needsApproval: false, requiresText: true).copyWith(weeklyCap: 3, progress: 0);
      serve(weekly, const TaskCompleteResult(status: BuanTaskStatus.done, awarded: 50));
      final vm = await load('tsk-beyan');
      vm.setText('Bugün iki saat kitap okudum');
      serveList(weekly.copyWith(progress: 1 / 3));
      expect(await vm.complete(), isTrue);
      expect(vm.awarded, 50, reason: '+50 geri bildirimi korunur');
      expect(vm.task?.status, BuanTaskStatus.available);
      expect(vm.task?.progress, closeTo(1 / 3, 1e-9));
      expect(vm.primaryAction, TaskPrimaryAction.report, reason: '"Bu görevi tamamladın" değil, buton durur');
      expect(vm.canSubmit, isFalse, reason: 'sonraki beyan yeni metinle');
    });

    test('422 onay bekliyor: görev yeniden okunur, bekliyor durumuna geçer', () async {
      serve(declare(), const TaskCompleteResult());
      when(() => repo.completeTask(any(), declared: any(named: 'declared'), text: any(named: 'text'))).thenAnswer(
        (_) async => const Failure(ValidationException(code: 'buan.onay_bekliyor')),
      );
      final vm = await load('tsk-beyan');
      serveList(declare().copyWith(status: BuanTaskStatus.pending));
      expect(await vm.complete(), isFalse);
      expect(vm.task?.status, BuanTaskStatus.pending);
      expect(vm.primaryAction, TaskPrimaryAction.none);
    });

    test('dış bağlantı yalnız görevde varsa', () async {
      serve(declare(link: 'https://kutuphane.bursa.bel.tr'), const TaskCompleteResult());
      expect((await load('tsk-beyan')).linkUri, Uri.parse('https://kutuphane.bursa.bel.tr'));
      serve(declare(), const TaskCompleteResult());
      expect((await load('tsk-beyan')).linkUri, isNull);
    });
  });

  test('BİKO adresi ve Fikir rotası sabitlerden gelir', () async {
    final vm = await load('tsk-biko');
    expect(vm.bikoUri.toString(), ApiEndpoints.bikoUrl);
    expect(TaskDetailViewModel.ideaRoute, startsWith(Routes.photoReport));
    expect(TaskDetailViewModel.ideaRoute, contains('tur=idea'));
  });

  test('ana eylemin ekranı: anket şablonuna bağlı görev doğrudan o anket; bağlı değilse liste; fikir o görevin sekmesi', () async {
    expect((await load('tsk-anket-sablon')).primaryRoute, Routes.survey('genel-7'));
    expect((await load('tsk-anket')).primaryRoute, Routes.surveys);
    final idea = (await load('tsk-idea')).primaryRoute!;
    expect(idea, startsWith(Routes.photoReport));
    expect(Uri.parse(idea).queryParameters, {'tur': 'idea', 'gorev': 'tsk-idea'});
    expect((await load('tsk-gelis')).primaryRoute, Routes.qrScan);
    expect((await load('tsk-follow')).primaryRoute, isNull, reason: 'beyan istek gönderir, ekran açmaz');
    expect((await load('tsk-anket-bitti')).primaryRoute, isNull);
  });

  test('açılan ekrandan dönünce görev sessizce yeniden okunur (anket yanıtlandı → bitti)', () async {
    final vm = await load('tsk-anket-sablon');
    when(() => repo.tasks()).thenAnswer(
      (_) async => Success([
        BuanTaskGroup(
          id: 'once',
          title: 'Tek Seferlik',
          tasks: [task(BuanTaskType.survey, id: 'tsk-anket-sablon', status: BuanTaskStatus.done).copyWith(automatic: true, surveyTemplateId: '7')],
        ),
      ]),
    );
    final states = <ViewState<BuanTask>>[];
    vm.addListener(() => states.add(vm.state));
    await vm.reloadAfterReturn();
    expect(states.whereType<ViewLoading<BuanTask>>(), isEmpty, reason: 'iskelet gösterilmez');
    expect(vm.task?.status, BuanTaskStatus.done);
    expect(vm.primaryAction, TaskPrimaryAction.none);
  });
}
