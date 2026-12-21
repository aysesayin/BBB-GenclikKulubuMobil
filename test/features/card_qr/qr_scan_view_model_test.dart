import 'dart:async';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/core/network/child_profile_codes.dart';
import 'package:bbb_genclik_kulubu_app/data/models/card/digital_card.dart';
import 'package:bbb_genclik_kulubu_app/data/models/profile/child_access.dart';
import 'package:bbb_genclik_kulubu_app/features/card_qr/utils/geo.dart';
import 'package:bbb_genclik_kulubu_app/features/card_qr/view_model/qr_scan_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'card_mocks.dart';

void main() {
  late MockCardRepository repo;
  const result = QrCheckInResult(placeName: 'Aşık Veysel Gençlik Merkezi', buan: 300);

  setUp(() {
    repo = MockCardRepository();
    registerFallbackValue(const GeoPoint(0, 0));
  });

  test('okunan kod konumla gönderilir → başarı', () async {
    when(
      () => repo.checkIn(
        rotatingToken: 'tok',
        geo: any(named: 'geo'),
      ),
    ).thenAnswer((_) async => const Success(result));
    final vm = QrScanViewModel(repo, locate: () async => const GeoPoint(40.19, 29.06));
    await vm.onCode(' tok ');
    expect(vm.phase, ScanPhase.success);
    expect(vm.result?.buan, 300);
    final geo =
        verify(
              () => repo.checkIn(
                rotatingToken: 'tok',
                geo: captureAny(named: 'geo'),
              ),
            ).captured.single
            as GeoPoint;
    expect(geo.lat, 40.19);
  });

  test('gönderim sürerken gelen kareler yok sayılır', () async {
    final c = Completer<ApiResult<QrCheckInResult>>();
    when(
      () => repo.checkIn(
        rotatingToken: any(named: 'rotatingToken'),
        geo: any(named: 'geo'),
      ),
    ).thenAnswer((_) => c.future);
    final vm = QrScanViewModel(repo);
    final first = vm.onCode('tok');
    await Future<void>.delayed(Duration.zero);
    expect(vm.phase, ScanPhase.submitting);
    await vm.onCode('tok');
    await vm.onCode('baska');
    c.complete(const Success(result));
    await first;
    verify(
      () => repo.checkIn(
        rotatingToken: any(named: 'rotatingToken'),
        geo: any(named: 'geo'),
      ),
    ).called(1);
  });

  test('boş kod yok sayılır', () async {
    final vm = QrScanViewModel(repo);
    await vm.onCode('  ');
    await vm.onCode(null);
    expect(vm.phase, ScanPhase.scanning);
    verifyZeroInteractions(repo);
  });

  test('hata → failure; tekrar dene aynı kodla gönderir; sıfırla taramaya döner', () async {
    when(
      () => repo.checkIn(
        rotatingToken: 'tok',
        geo: any(named: 'geo'),
      ),
    ).thenAnswer((_) async => const Failure(ConflictException(serverMessage: 'Bugün zaten check-in yaptın')));
    final vm = QrScanViewModel(repo, locate: () async => throw StateError('konum yok'));
    await vm.onCode('tok');
    expect(vm.phase, ScanPhase.failure);
    expect(vm.error?.serverMessage, 'Bugün zaten check-in yaptın');

    when(
      () => repo.checkIn(
        rotatingToken: 'tok',
        geo: any(named: 'geo'),
      ),
    ).thenAnswer((_) async => const Success(result));
    await vm.retry();
    expect(vm.phase, ScanPhase.success);

    vm.reset();
    expect(vm.phase, ScanPhase.scanning);
    expect(vm.result, isNull);
  });

  group('konum alınamadı', () {
    void stubRequired() => when(
      () => repo.checkIn(
        rotatingToken: any(named: 'rotatingToken'),
        geo: any(named: 'geo'),
      ),
    ).thenAnswer((_) async => const Failure(ValidationException(code: GeoPoint.requiredCode)));

    test('neden hatayla birlikte gelir (izin kalıcı kapalı); sıfırlayınca silinir', () async {
      stubRequired();
      final vm = QrScanViewModel(repo, locate: () async => throw const GeoUnavailable(GeoIssue.deniedForever));
      await vm.onCode('tok');
      expect(vm.phase, ScanPhase.failure);
      expect(vm.geoIssue, GeoIssue.deniedForever);
      expect(vm.geoIssue!.needsSettings, isTrue);
      vm.reset();
      expect(vm.geoIssue, isNull);
    });

    test('neden bilinmiyorsa (konum null) "alınamadı" sayılır; tekrar dene konum gelince gönderir', () async {
      stubRequired();
      GeoPoint? geo;
      final vm = QrScanViewModel(repo, locate: () async => geo);
      await vm.onCode('tok');
      expect(vm.geoIssue, GeoIssue.timeout);

      when(
        () => repo.checkIn(
          rotatingToken: 'tok',
          geo: any(named: 'geo', that: isNotNull),
        ),
      ).thenAnswer((_) async => const Success(result));
      geo = const GeoPoint(40.19, 29.06, accuracy: 15);
      await vm.retry();
      expect(vm.phase, ScanPhase.success);
      expect(vm.geoIssue, isNull);
    });

    test('konum zorunlu değilse (mock) konumsuz da başarılı; başka hatada konum nedeni gösterilmez', () async {
      when(
        () => repo.checkIn(
          rotatingToken: 'tok',
          geo: any(named: 'geo'),
        ),
      ).thenAnswer((_) async => const Success(result));
      final vm = QrScanViewModel(repo, locate: () async => throw const GeoUnavailable(GeoIssue.denied));
      await vm.onCode('tok');
      expect(vm.phase, ScanPhase.success);
      expect(vm.geoIssue, isNull);

      when(
        () => repo.checkIn(
          rotatingToken: 'tok2',
          geo: any(named: 'geo'),
        ),
      ).thenAnswer((_) async => const Failure(ConflictException(code: 'tesis_girisi.bugun_geldin')));
      vm.reset();
      await vm.onCode('tok2');
      expect(vm.phase, ScanPhase.failure);
      expect(vm.geoIssue, isNull);
    });
  });

  test('el feneri durumu', () {
    final vm = QrScanViewModel(repo)..setTorch(true);
    expect(vm.torch, isTrue);
  });

  group('firma daveti', () {
    const site = 'https://bbbgenclikkulubu.com';

    test('yalnız sitenin /firma/davet#k= bağlantısı kabul edilir', () {
      expect(QrScanViewModel.firmInviteCode('$site/firma/davet#k=abc123', siteUrl: site), 'abc123');
      expect(QrScanViewModel.firmInviteCode('$site/firma/davet/#k=abc', siteUrl: site), 'abc');
      expect(QrScanViewModel.firmInviteCode('https://baska.com/firma/davet#k=abc', siteUrl: site), isNull);
      expect(QrScanViewModel.firmInviteCode('$site/firma/davet', siteUrl: site), isNull);
      expect(QrScanViewModel.firmInviteCode('$site/firsat-okut#k=abc', siteUrl: site), isNull);
      expect(QrScanViewModel.firmInviteCode('tok', siteUrl: site), isNull);
    });

    test('davet QR\'ı check-in göndermez, davet ekranına yönlendirir', () async {
      String? opened;
      final vm = QrScanViewModel(repo, siteUrl: site, onFirmInvite: (k) => opened = k);
      await vm.onCode('$site/firma/davet#k=kod-1');
      expect(opened, 'kod-1');
      expect(vm.phase, ScanPhase.scanning);
      verifyNever(() => repo.checkIn(rotatingToken: any(named: 'rotatingToken'), geo: any(named: 'geo')));
    });
  });
  group('çocuk oturumu: her dal kendi iznini ister (istek gitmez, sunucunun 403\'ü gösterilir)', () {
    const site = 'https://bbbgenclikkulubu.com';
    late MockUsageOpportunityRepository opportunities;

    setUp(() => opportunities = MockUsageOpportunityRepository());

    QrScanViewModel make(Set<ChildPermission> permissions, {void Function(String)? onInvite}) => QrScanViewModel(
      repo,
      siteUrl: site,
      opportunities: opportunities,
      onFirmInvite: onInvite ?? (_) {},
      childAccess: () => ChildAccess(isChild: true, permissions: permissions),
    );

    test('tesis girişi BUAN kapalıysa izin_kapali (izin=BUAN)', () async {
      final vm = make({ChildPermission.opportunity});
      await vm.onCode('tok');
      expect(vm.phase, ScanPhase.failure);
      expect(vm.error?.code, ChildProfileCodes.permissionOff);
      expect(vm.error?.extras[ChildProfileCodes.permissionExtra], 'BUAN');
      verifyZeroInteractions(repo);
    });

    test('tezgâh fırsatı FIRSAT kapalıysa izin_kapali (izin=FIRSAT)', () async {
      final vm = make({ChildPermission.buan});
      await vm.onCode('$site/firsat-okut#f=F1&y=Y1&k=abcDEF_-12345678');
      expect(vm.error?.code, ChildProfileCodes.permissionOff);
      expect(vm.error?.extras[ChildProfileCodes.permissionExtra], 'FIRSAT');
      verifyZeroInteractions(opportunities);
    });

    test('firma daveti çocukta veliye ait (veli_gerekli); davet ekranı açılmaz', () async {
      String? opened;
      final vm = make(ChildAccess.allPermissions, onInvite: (k) => opened = k);
      await vm.onCode('$site/firma/davet#k=kod-1');
      expect(opened, isNull);
      expect(vm.error?.code, ChildProfileCodes.parentRequired);
    });

    test('izin açıksa dal normal çalışır', () async {
      when(() => repo.checkIn(rotatingToken: 'tok', geo: any(named: 'geo'))).thenAnswer((_) async => const Success(result));
      final vm = make({ChildPermission.buan});
      await vm.onCode('tok');
      expect(vm.phase, ScanPhase.success);
    });
  });
}
