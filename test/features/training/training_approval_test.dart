import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/base/base_view_model.dart';
import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/di/locator.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/core/services/push/push_payload.dart';
import 'package:bbb_genclik_kulubu_app/core/storage/cache_store.dart';
import 'package:bbb_genclik_kulubu_app/core/widgets/app_button.dart';
import 'package:bbb_genclik_kulubu_app/data/models/training/athlete_dues.dart';
import 'package:bbb_genclik_kulubu_app/data/models/training/training_approval.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/training_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/live_training_service.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/notification_mappers.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/training_mappers.dart';
import 'package:bbb_genclik_kulubu_app/features/home/home_links.dart';
import 'package:bbb_genclik_kulubu_app/features/training/dues/view/dues_view.dart';
import 'package:bbb_genclik_kulubu_app/features/training/dues/view_model/dues_entry_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/training/dues/view_model/dues_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/training/dues/widgets/training_approval_texts.dart';
import 'package:bbb_genclik_kulubu_app/l10n/generated/app_localizations_en.dart';
import 'package:bbb_genclik_kulubu_app/l10n/generated/app_localizations_tr.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../events/discover_test_app.dart';
import 'training_fakes.dart';

/// Antrenman üye onayı (GK-038; site `AntrenmanOnayKarti`, `branslar-aidat.spec.ts` C2 senaryoları).
const _kurum = '3c2b1a09-8f7e-4d6c-9b5a-4a3b2c1d0e00';

Map<String, dynamic> _dto({List<String> eksik = const [], bool metinYok = false, String? cocukId}) => {
      'sporcuId': 's1',
      'sporcuAdi': 'Deniz E2E',
      'cocukId': cocukId,
      'bransAdi': 'Judo',
      'bransSlug': 'judo',
      'kategoriAdi': 'Minikler',
      'tesisAdi': 'E2E Tesis',
      'gunler': [4, 2],
      'baslangicSaati': '18:00:00',
      'bitisSaati': '19:30:00',
      'aylikTutar': 450,
      'sonGun': '2027-01-04',
      'onayKurumId': _kurum,
      'eksikOnaylar': eksik,
      'metinYok': metinYok,
    };

TrainingApproval _approval({List<String> eksik = const [], bool metinYok = false, String? cocukId}) =>
    TrainingMappers.approval(_dto(eksik: eksik, metinYok: metinYok, cocukId: cocukId));

void main() {
  setUpAll(() async => initializeDateFormatting('tr'));

  group('eşleme', () {
    test('onay bekleyen kayıt: alanlar, gün sırası, saat, son gün, kurum; çocuk ve eksik onay', () {
      final a = _approval();
      expect((a.athleteId, a.name, a.branch, a.branchSlug, a.group, a.facility), ('s1', 'Deniz E2E', 'Judo', 'judo', 'Minikler', 'E2E Tesis'));
      expect(a.days, [2, 4]);
      expect((a.start, a.end, a.monthlyFee), ('18:00', '19:30', 450));
      expect(a.deadline, DateTime(2027, 1, 4));
      expect((a.institutionId, a.isChild, a.consentMissing, a.acceptClosed), (_kurum, false, false, false));

      final c = _approval(cocukId: 'c1', eksik: ['KVKK']);
      expect(c.missingConsents, ['KVKK']);
      expect((c.isChild, c.consentMissing, c.acceptClosed), (true, true, true));

      final closed = _approval(eksik: ['KVKK'], metinYok: true);
      expect((closed.consentMissing, closed.textsUnpublished, closed.acceptClosed), (false, true, true), reason: 'metin yayında değilse onay bağlantısı yok');

      final bare = TrainingMappers.approval(const {'sporcuId': 's2', 'sporcuAdi': 'Ela', 'tesisAdi': null, 'onayKurumId': null, 'cocukId': ''});
      expect((bare.facility, bare.institutionId, bare.isChild, bare.deadline, bare.days.isEmpty), ('', null, false, null, true));
    });

    test('örnek veri (BACKEND=mock) eşlenir', () {
      final data = (jsonDecode(File('assets/mock/users.me.dues.approvals.json').readAsStringSync()) as Map)['data'];
      final list = Json.list(data, TrainingMappers.approval);
      expect(list, hasLength(1));
      expect((list.single.name, list.single.isChild, list.single.acceptClosed), ('Ela S. E.', true, false));
    });

    test('bildirimler: onay bekliyor, hatırlatma ve kayıt onaylandı Aidatlarım\'ı açar (bağlantısız olay)', () {
      for (final code in ['ANTRENMAN_ONAY_BEKLIYOR', 'ANTRENMAN_ONAY_HATIRLATMA', 'ANTRENMAN_ESLESTI']) {
        expect(routeForLink(NotificationMappers.link({'olayKodu': code})!), Routes.dues, reason: code);
        expect(PushPayload.fromData({'bildirimId': 'b1', 'olayKodu': code}).route, Routes.dues, reason: code);
      }
      final n = NotificationMappers.notification(const {'bildirimId': 'b', 'olayKodu': 'ANTRENMAN_ONAY_BEKLIYOR', 'baslik': 'Antrenman kaydınızı onaylayın'});
      expect((n.icon, n.link?.type), ('bell', 'dues'));
    });

    test('IADE_INCELEMEDE: sunucu hedefiyle Başvurularım iptal ve iadeler sekmesi; hedefsizse Başvurularım', () {
      final linked = NotificationMappers.link(const {'olayKodu': 'IADE_INCELEMEDE', 'hedefBaglanti': '/hesabim/basvurular?durum=iptal-iade'})!;
      expect((linked.type, linked.id), ('applications', 'iptal-iade'));
      expect(NotificationMappers.link(const {'olayKodu': 'IADE_INCELEMEDE'})?.type, 'applications');
    });
  });

  group('canlı uçlar', () {
    test('GET antrenman/onay-bekleyenler, POST …/{id}/kabul (204), POST …/{id}/reddet; 422 sepet.onay_eksik', () async {
      final calls = <RequestOptions>[];
      SharedPreferences.setMockInitialValues({});
      final cache = await CacheStore.create();
      final dio = Dio(BaseOptions(baseUrl: 'https://live.test/api/v1'));
      dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
        calls.add(o);
        if (o.path.endsWith('/s2/kabul')) {
          final res = Response<Object?>(
            requestOptions: o,
            statusCode: 422,
            data: {'title': 'Onay eksik', 'status': 422, 'kod': 'sepet.onay_eksik', 'eksikTipler': ['KVKK']},
          );
          return h.reject(DioException(requestOptions: o, response: res, type: DioExceptionType.badResponse), true);
        }
        final body = o.method == 'GET' ? [_dto()] : '';
        h.resolve(Response<Object?>(requestOptions: o, statusCode: body == '' ? 204 : 200, data: body), true);
      }));
      final svc = LiveTrainingService(DioClient(dio: dio, cache: cache, envelope: false));
      expect((await svc.approvals()).dataOrNull?.single.athleteId, 's1');
      expect(await svc.accept('s1'), isA<Success<void>>());
      expect(await svc.reject('s1'), isA<Success<void>>());
      final failed = await svc.accept('s2');
      final error = (failed as Failure).error;
      expect(error, isA<ValidationException>());
      expect(error.code, 'sepet.onay_eksik');
      expect(error.extras['eksikTipler'], ['KVKK']);
      expect([for (final c in calls) '${c.method} ${c.path}'], [
        'GET /antrenman/onay-bekleyenler',
        'POST /antrenman/onay-bekleyenler/s1/kabul',
        'POST /antrenman/onay-bekleyenler/s1/reddet',
        'POST /antrenman/onay-bekleyenler/s2/kabul',
      ]);
    });
  });

  group('hata metni', () {
    final tr = AppLocalizationsTr(), en = AppLocalizationsEn();

    test('kod çevirisi, sunucu metni, çocuk 403, ağ ve yedek metin', () {
      expect(trainingApprovalErrorFor(tr, const ValidationException(code: 'onay.metin_yayinda_degil', serverMessage: 'x')), 'Bu programa şu an kayıt alınamıyor.');
      expect(
        trainingApprovalErrorFor(tr, const ValidationException(code: 'antrenman.cinsiyet_sarti', serverMessage: 'Kayıt grubun cinsiyet şartına uymuyor; eğitmenle görüşün.')),
        'Kayıt grubun cinsiyet şartına uymuyor; eğitmenle görüşün.',
      );
      expect(trainingApprovalErrorFor(tr, const NotFoundException(code: 'antrenman.onay_bulunamadi', serverMessage: 'Onay bekleyen kayıt bulunamadı.')), 'Onay bekleyen kayıt bulunamadı.');
      expect(trainingApprovalErrorFor(tr, const ForbiddenException(code: 'cocuk.veli_gerekli')), tr.errorChildParentRequired);
      expect(trainingApprovalErrorFor(tr, const ServerException()), 'İşlem yapılamadı. Lütfen yeniden deneyin.');
      expect(trainingApprovalErrorFor(en, const ServerException()), 'The action could not be completed. Please try again.');
      expect(trainingApprovalErrorFor(tr, const NetworkException()), isNot(tr.trnOnayError));
      expect(TrainingApprovalCodes.needsReload(const ValidationException(code: 'sepet.onay_eksik')), isTrue);
      expect(TrainingApprovalCodes.needsReload(const ValidationException(code: 'antrenman.cinsiyet_sarti')), isFalse);
    });
  });

  group('görünüm modeli', () {
    late FakeTrainingRepository repo;
    setUp(() {
      LoadableViewModel.clearMemo();
      repo = FakeTrainingRepository();
    });

    test('yalnız onay bekleyen kaydı olana boş durum yok; çocuk oturumunda uç istenmez', () async {
      repo.approvalList = Success([_approval()]);
      final vm = DuesViewModel(repo);
      await vm.load();
      expect(vm.state.dataOrNull?.approvals.single.athleteId, 's1');
      final child = DuesViewModel(repo, approvalsEnabled: false);
      final before = repo.approvalsCalls;
      await child.load();
      expect(repo.approvalsCalls, before);
      expect(child.state, isA<ViewEmpty<DuesOverview>>());
    });

    test('onay listesi okunamazsa aidatlar yine görünür', () async {
      repo
        ..athletes = const Success([AthleteDues(id: 'a', name: 'Ela')])
        ..approvalList = const Failure(ServerException());
      final vm = DuesViewModel(repo);
      await vm.load();
      expect(vm.state.dataOrNull?.athletes, hasLength(1));
      expect(vm.state.dataOrNull?.approvals, isEmpty);
    });

    test('kabul: uç çağrılır, sonuç iletisi, iki liste yenilenir; kart düşer', () async {
      repo.approvalList = Success([_approval()]);
      final vm = DuesViewModel(repo);
      await vm.load();
      final calls = repo.approvalsCalls;
      expect(await vm.accept(vm.state.dataOrNull!.approvals.single), isTrue);
      expect(repo.accepted, ['s1']);
      expect(vm.outcome, (action: TrainingApprovalAction.accepted, name: 'Deniz E2E'));
      expect(repo.approvalsCalls, calls + 1);
      expect(vm.busyId, isNull);
      expect(vm.state, isA<ViewEmpty<DuesOverview>>());
    });

    test('ret: uç çağrılır, sonuç iletisi', () async {
      repo.approvalList = Success([_approval()]);
      final vm = DuesViewModel(repo);
      await vm.load();
      expect(await vm.reject(vm.state.dataOrNull!.approvals.single), isTrue);
      expect(repo.rejected, ['s1']);
      expect(vm.outcome?.action, TrainingApprovalAction.rejected);
    });

    test('422 sepet.onay_eksik: hata kartta kalır, liste yeniden okunur (eksik onaylar gelir); onaydan sonra kabul', () async {
      repo
        ..approvalList = Success([_approval()])
        ..acceptResult = const Failure(ValidationException(code: 'sepet.onay_eksik', serverMessage: 'Onay eksik'));
      final vm = DuesViewModel(repo);
      await vm.load();
      // Sunucu bu arada eksik tipleri bildirir.
      repo.approvalList = Success([_approval(eksik: ['KVKK'])]);
      final calls = repo.approvalsCalls;
      expect(await vm.accept(vm.state.dataOrNull!.approvals.single), isFalse);
      expect(vm.errorFor('s1')?.code, 'sepet.onay_eksik');
      expect(repo.approvalsCalls, calls + 1);
      expect(vm.state.dataOrNull!.approvals.single.consentMissing, isTrue);
      expect(vm.outcome, isNull);

      // Metinler onaylandı (Onaylarım dönüşü yenileme) → kabul açılır ve yeniden denenir.
      repo
        ..approvalList = Success([_approval()])
        ..acceptResult = const Success(null);
      await vm.refresh();
      final fresh = vm.state.dataOrNull!.approvals.single;
      expect(fresh.acceptClosed, isFalse);
      expect(await vm.accept(fresh), isTrue);
      expect(vm.errorFor('s1'), isNull);
      expect(repo.accepted, ['s1', 's1']);
    });

    test('cinsiyet şartı: hata gösterilir, liste yenilenmez; işlem sürerken ikinci işlem başlamaz', () async {
      repo
        ..approvalList = Success([_approval()])
        ..acceptResult = const Failure(ValidationException(code: 'antrenman.cinsiyet_sarti'));
      final vm = DuesViewModel(repo);
      await vm.load();
      final a = vm.state.dataOrNull!.approvals.single;
      final calls = repo.approvalsCalls;
      final first = vm.accept(a);
      expect(vm.busyId, 's1');
      expect(await vm.reject(a), isFalse);
      expect(await first, isFalse);
      expect(repo.rejected, isEmpty);
      expect(repo.approvalsCalls, calls);
      expect(vm.errorFor('s1')?.code, 'antrenman.cinsiyet_sarti');
    });

    test('Profil satırı: yalnız onay bekleyen kayıt varsa da görünür; sayı', () async {
      repo.approvalList = Success([_approval(), _approval(cocukId: 'c')]);
      final vm = DuesEntryViewModel(repo);
      await vm.load();
      expect((vm.visible, vm.pendingApprovals, vm.hasDebt), (true, 2, false));
      final none = DuesEntryViewModel(FakeTrainingRepository()..approvalList = const Failure(ServerException()));
      await none.load();
      expect(none.visible, isFalse);
    });
  });

  group('kart', () {
    late FakeTrainingRepository repo;
    setUp(() {
      LoadableViewModel.clearMemo();
      repo = FakeTrainingRepository();
      sl.registerSingleton<TrainingRepository>(repo);
    });
    tearDown(sl.reset);

    Finder key(String k) => find.byKey(Key(k));
    bool enabled(WidgetTester tester, String k) => tester.widget<AppButton>(key(k)).onPressed != null;

    testWidgets('bilgiler, kabul → sonuç iletisi ve aidat kartı', (tester) async {
      repo.approvalList = Success([_approval(cocukId: 'c1')]);
      await pumpDiscoverScreen(tester, const DuesView(), size: const Size(393, 1400));
      expect(find.text('Onayınızı bekleyen kayıt'), findsOneWidget);
      expect(find.text('Deniz E2E'), findsOneWidget);
      expect(find.text('Çocuğunuz'), findsOneWidget);
      expect(find.text('Judo'), findsOneWidget);
      expect(find.textContaining('E2E Tesis · Salı ve Perşembe · 18:00–19:30'), findsOneWidget);
      expect(find.text('Aylık 450,00 ₺'), findsOneWidget);
      expect(find.text('4 Ocak 2027 tarihine kadar yanıtlayın; yanıt vermezseniz kayıt kapanır.'), findsOneWidget);
      expect(find.text('Sporcu kaydı yok'), findsNothing);
      expect(enabled(tester, 'trainingApprovalAccept'), isTrue);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));

      // Kabulden sonra sunucu kaydı aidat kartı yapar.
      repo.athletes = const Success([AthleteDues(id: 's1', name: 'Deniz E2E', branch: 'Judo')]);
      await tester.tap(key('trainingApprovalAccept'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(repo.accepted, ['s1']);
      expect(find.text('Deniz E2E kaydı kabul edildi.'), findsOneWidget);
      expect(find.text('Onayınızı bekleyen kayıt'), findsNothing);
      expect(find.text('Deniz E2E'), findsOneWidget, reason: 'aidat kartı');
      expect(tester.takeException(), isNull);
    });

    testWidgets('eksik hukuki onay: kabul kapalı, metin bağlantısı; ret iki adımlı → boş durum ve sonuç', (tester) async {
      repo.approvalList = Success([_approval(eksik: ['KVKK'])]);
      await pumpDiscoverScreen(tester, const DuesView(), size: const Size(393, 1400));
      expect(enabled(tester, 'trainingApprovalAccept'), isFalse);
      expect(find.text('Kabul etmeden önce kulübün güncel metinlerini (KVKK, aydınlatma…) onaylamanız gerekiyor.'), findsOneWidget);
      expect(find.text('Metinleri oku ve onayla'), findsOneWidget);

      await tester.tap(key('trainingApprovalReject'));
      await tester.pump();
      expect(find.text('Kayıt reddedilsin mi? Eğitmene bildirilir ve kayıt kapanır.'), findsOneWidget);
      await tester.tap(key('trainingApprovalRejectCancel'));
      await tester.pump();
      expect(key('trainingApprovalRejectQuestion'), findsNothing);
      await tester.tap(key('trainingApprovalReject'));
      await tester.pump();
      await tester.tap(key('trainingApprovalRejectConfirm'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(repo.rejected, ['s1']);
      expect(find.text('Deniz E2E kaydı reddedildi.'), findsOneWidget);
      expect(find.text('Sporcu kaydı yok'), findsOneWidget);
    });

    testWidgets('metin yayında değil: kabul kapalı, bağlantı yok; hata kartta', (tester) async {
      repo
        ..approvalList = Success([_approval(metinYok: true)])
        ..rejectResult = const Failure(NotFoundException(code: 'antrenman.onay_bulunamadi', serverMessage: 'Onay bekleyen kayıt bulunamadı.'));
      await pumpDiscoverScreen(tester, const DuesView(), size: const Size(393, 1400));
      expect(enabled(tester, 'trainingApprovalAccept'), isFalse);
      expect(key('trainingApprovalTextsUnpublished'), findsOneWidget);
      expect(key('trainingApprovalTexts'), findsNothing);
      await tester.tap(key('trainingApprovalReject'));
      await tester.pump();
      await tester.tap(key('trainingApprovalRejectConfirm'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Onay bekleyen kayıt bulunamadı.'), findsOneWidget);
    });

    testWidgets('koyu tema ve iki kat yazıda taşmaz', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      repo.approvalList = Success([_approval(cocukId: 'c', eksik: ['KVKK'])]);
      await pumpDiscoverScreen(tester, const DuesView(), size: const Size(360, 2600), dark: true);
      expect(tester.takeException(), isNull);
    });
  });
}
