import 'dart:typed_data';

import 'package:bbb_genclik_kulubu_app/core/base/view_state.dart';
import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/app_exception.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan_tasks/photo_report.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/buan_tasks_repository.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/buan_task_events.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/photo_report/view_model/photo_bytes.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/tasks/photo_report/view_model/photo_report_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements PhotoReportRepository {}

/// Canlıdaki gibi: kimlik görev kodu, tema, konu kodları, metin sınırları.
const _types = [
  PhotoReportType(
    id: 'FOTO_GUZEL',
    label: 'Şehrin güzellikleri',
    reward: 50,
    theme: 'GUZELLIK',
    categories: [ReportCategory(id: 'PARK_BAHCE'), ReportCategory(id: 'CEVRE')],
    minTextLength: 10,
    maxTextLength: 500,
  ),
  PhotoReportType(
    id: 'FOTO_SORUN',
    label: 'Sorun bildir',
    reward: 40,
    theme: 'SORUN',
    categories: [ReportCategory(id: 'ULASIM')],
    minTextLength: 10,
    maxTextLength: 500,
  ),
  PhotoReportType(
    id: 'FIKIR_1',
    label: 'Fikrin ile kazan',
    reward: 30,
    requiresPhoto: false,
    categories: [ReportCategory(id: 'GENCLIK_MERKEZI'), ReportCategory(id: 'DIGER')],
    minTextLength: 20,
    maxTextLength: 1000,
  ),
];

void main() {
  late _Repo repo;
  final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 1, 2, 3]);
  final created = PhotoReport(id: 'r-new', title: 'Yeni', createdAt: DateTime(2026, 12, 11));
  final old = PhotoReport(id: 'r-1', title: 'Eski', createdAt: DateTime(2026, 12, 1), status: ReportStatus.approved, documentId: 'b-1');
  final idea = PhotoReport(id: 'r-2', title: 'Fikir', createdAt: DateTime(2026, 12, 2), photo: false);

  setUpAll(() => registerFallbackValue(const PhotoReportDraft(typeId: '', categoryId: '', note: '')));

  setUp(() {
    repo = _Repo();
    when(() => repo.types()).thenAnswer((_) async => const Success(_types));
    when(() => repo.mine()).thenAnswer((_) async => Success([old, idea]));
    when(() => repo.submit(any())).thenAnswer((_) async => Success(created));
    when(() => repo.photoUrl(any())).thenAnswer((_) async => const Success('https://depo.test/b-1'));
  });

  var located = 0;
  PhotoReportViewModel make({({double lat, double lng})? loc = (lat: 40.195612, lng: 29.060149), String? initial, String? kind}) {
    located = 0;
    return PhotoReportViewModel(
      repo,
      locate: () async {
        located++;
        return loc;
      },
      initialTypeId: initial,
      initialKind: kind,
    );
  }

  test('yükleme: sekmeler, çok konuluda konu seçili gelmez, gönderilerim ve canlı önizleme adresi', () async {
    final vm = make();
    await vm.load();
    expect(vm.type!.id, 'FOTO_GUZEL');
    expect(vm.categoryId, isNull, reason: 'iki konu: vatandaş seçer');
    expect(vm.mine, [old, idea]);
    expect(vm.previewOf(old), 'https://depo.test/b-1');
    expect(vm.previewOf(idea), isNull, reason: 'fikirde fotoğraf yok');
    verify(() => repo.photoUrl('b-1')).called(1);
    expect(vm.shareLocation, isFalse, reason: 'konum varsayılan kapalı');
    expect(vm.canSubmit, isFalse);
  });

  test('önizleme adresi alınamazsa (404) yer tutucu', () async {
    when(() => repo.photoUrl(any())).thenAnswer((_) async => const Failure(NotFoundException(code: 'dosya.erisilemez')));
    final vm = make();
    await vm.load();
    expect(vm.previewOf(old), isNull);
  });

  test('açılış sekmesi: görev kodu ile; ?tur=idea canlıda ilk fikir sekmesi; tek konulu sekmede konu sabit', () async {
    final sorun = make(initial: 'FOTO_SORUN');
    await sorun.load();
    expect((sorun.type!.id, sorun.categoryId), ('FOTO_SORUN', 'ULASIM'));

    final byKind = make(initial: 'FIKIR_X', kind: 'idea');
    await byKind.load();
    expect(byKind.type!.id, 'FIKIR_1');

    final byTur = make(initial: 'idea');
    await byTur.load();
    expect(byTur.type!.id, 'FIKIR_1');
    expect(byTur.needsPhoto, isFalse);
  });

  test('fotoğraf: konu + metin sınırı + fotoğraf; konum rızasız gitmez', () async {
    final vm = make();
    await vm.load();
    vm.setPhoto(jpeg, 'cek.jpg', mime: 'image/jpeg');
    vm.setNote('kısa');
    expect(vm.canSubmit, isFalse, reason: 'konu seçilmedi');
    vm.selectCategory('CEVRE');
    expect(vm.canSubmit, isFalse, reason: 'metin 10 karakterden kısa');
    vm.setNote('  Parktaki çiçekler açtı  ');
    expect(vm.canSubmit, isTrue);
    expect(located, 0, reason: 'fotoğraf seçmek konum okumaz');

    expect(await vm.submit(), created);
    final draft = verify(() => repo.submit(captureAny())).captured.single as PhotoReportDraft;
    expect((draft.typeId, draft.categoryId, draft.note), ('FOTO_GUZEL', 'CEVRE', 'Parktaki çiçekler açtı'));
    expect((draft.photo, draft.photoName, draft.photoMime), (jpeg, 'cek.jpg', 'image/jpeg'));
    expect((draft.latitude, draft.longitude), (null, null));
    expect(vm.mine.first, created);
    expect((vm.photo, vm.note), (null, ''));
  });

  test('konum anahtarı: açınca izin + okuma, 4 ondalığa yuvarlanır; gönderiden sonra kapanır', () async {
    final vm = make();
    await vm.load();
    await vm.setShareLocation(true);
    expect(located, 1);
    expect((vm.shareLocation, vm.locationStatus), (true, LocationStatus.added));
    vm
      ..selectCategory('PARK_BAHCE')
      ..setNote('Park yenilenmiş, harika')
      ..setPhoto(jpeg, 'cek.jpg');
    await vm.submit();
    final draft = verify(() => repo.submit(captureAny())).captured.single as PhotoReportDraft;
    expect((draft.latitude, draft.longitude), (40.1956, 29.0601));
    expect((vm.shareLocation, vm.location, vm.locationStatus), (false, null, LocationStatus.none));
  });

  test('konum izni yoksa anahtar kapanır, not çıkar; gönderi konumsuz gider', () async {
    final vm = make(loc: null);
    await vm.load();
    await vm.setShareLocation(true);
    expect((vm.shareLocation, vm.locationStatus), (false, LocationStatus.denied));
    vm
      ..selectCategory('PARK_BAHCE')
      ..setNote('Park yenilenmiş, harika')
      ..setPhoto(jpeg, 'cek.jpg');
    await vm.submit();
    final draft = verify(() => repo.submit(captureAny())).captured.single as PhotoReportDraft;
    expect(draft.latitude, isNull);
  });

  test('konum kapatılınca silinir; fikir sekmesine geçince konum ve fotoğraf gitmez', () async {
    final vm = make();
    await vm.load();
    await vm.setShareLocation(true);
    await vm.setShareLocation(false);
    expect((vm.shareLocation, vm.location), (false, null));
    await vm.setShareLocation(true);
    vm.selectType(2);
    expect(vm.shareLocation, isFalse);
    vm
      ..setPhoto(jpeg, 'cek.jpg')
      ..selectCategory('DIGER')
      ..setNote('Gençlik merkezine akşam kursları');
    expect(vm.canSubmit, isTrue);
    await vm.submit();
    final draft = verify(() => repo.submit(captureAny())).captured.single as PhotoReportDraft;
    expect((draft.typeId, draft.photo, draft.latitude), ('FIKIR_1', null, null));
  });

  test('fikir metni 20–1000; konu zorunlu (iki konu)', () async {
    final vm = make(initial: 'FIKIR_1');
    await vm.load();
    vm.setNote('a' * 19);
    vm.selectCategory('DIGER');
    expect(vm.canSubmit, isFalse);
    vm.setNote('a' * 20);
    expect(vm.canSubmit, isTrue);
    vm.setNote('a' * 1001);
    expect(vm.canSubmit, isFalse);
    expect((vm.minTextLength, vm.maxTextLength), (20, 1000));
  });

  test('kapalı sekme (onay bekliyor) gönderilmez', () async {
    when(() => repo.types()).thenAnswer((_) async => Success([_types[2].copyWith(status: BuanTaskStatus.pending)]));
    final vm = make();
    await vm.load();
    vm
      ..selectCategory('DIGER')
      ..setNote('a' * 30);
    expect(vm.type!.open, isFalse);
    expect(vm.canSubmit, isFalse);
  });

  test('başarı: görev listesine haber verir, sekmeler sessizce yeniden okunur (seçili sekme korunur)', () async {
    final vm = make(initial: 'FIKIR_1');
    await vm.load();
    var events = 0;
    void onChange() => events++;
    BuanTaskEvents.changes.addListener(onChange);
    addTearDown(() => BuanTaskEvents.changes.removeListener(onChange));
    when(() => repo.types()).thenAnswer((_) async => Success([_types[0], _types[2].copyWith(status: BuanTaskStatus.pending)]));
    vm
      ..selectCategory('DIGER')
      ..setNote('a' * 30);
    await vm.submit();
    expect(events, 1);
    expect(vm.state, isA<ViewSuccess<List<PhotoReportType>>>());
    expect(vm.type!.id, 'FIKIR_1');
    expect(vm.type!.open, isFalse, reason: 'yeni gönderi onay bekliyor');
  });

  test('ret: hata kalır, girilenler silinmez; iş kuralı reddinde sekme yeniden okunur', () async {
    when(() => repo.submit(any())).thenAnswer((_) async => const Failure(ValidationException(code: 'buan.onay_bekliyor')));
    final vm = make();
    await vm.load();
    vm
      ..selectCategory('CEVRE')
      ..setNote('Parktaki çiçekler açtı')
      ..setPhoto(jpeg, 'cek.jpg');
    expect(await vm.submit(), isNull);
    expect(vm.error?.code, 'buan.onay_bekliyor');
    expect(vm.photo, jpeg);
    expect(vm.note, 'Parktaki çiçekler açtı');
    verify(() => repo.types()).called(2);
  });

  test('canlıda fikir / fotoğraf görevi yok → unavailable (sayfa açık durmaz); ağ hatası değil', () async {
    when(() => repo.types()).thenAnswer((_) async => const Failure(UnavailableException()));
    final none = make();
    await none.load();
    expect(none.unavailable, isTrue);

    when(() => repo.types()).thenAnswer((_) async => const Failure(NetworkException()));
    final down = make();
    await down.load();
    expect(down.unavailable, isFalse);
  });

  group('preparePhoto', () {
    test('JPEG / PNG / WebP olduğu gibi; ad türden', () async {
      final (p, problem) = await preparePhoto(jpeg);
      expect(problem, isNull);
      expect((p!.mime, p.name, p.bytes), ('image/jpeg', 'cek.jpg', jpeg));
    });

    test('başka biçim (HEIC) yeniden kodlanır; çözülemezse format sorunu', () async {
      final heic = Uint8List.fromList([0, 0, 0, 0x18, ...'ftypheic'.codeUnits]);
      final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 9]);
      int? side;
      final (p, _) = await preparePhoto(heic, reencode: (raw, max) async {
        side = max;
        return png;
      });
      expect((p!.mime, p.name, side), ('image/png', 'cek.png', 2048));
      final (none, problem) = await preparePhoto(heic, reencode: (_, _) async => null);
      expect((none, problem), (null, PhotoProblem.format));
    });

    test('10 MB üstü: tooLarge', () async {
      final big = Uint8List(10 * 1024 * 1024 + 1)..setAll(0, [0xFF, 0xD8, 0xFF]);
      final (p, problem) = await preparePhoto(big);
      expect((p, problem), (null, PhotoProblem.tooLarge));
    });

    group('PNG yedeği 10 MB\'ı aşarsa en uzun kenar küçültülerek yeniden denenir', () {
      final heic = Uint8List.fromList([0, 0, 0, 0x18, ...'ftypheic'.codeUnits]);
      Uint8List pngOf(int length) => Uint8List(length)..setAll(0, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      const limit = 10 * 1024 * 1024;

      test('2048 büyük, 1600 sığar → 1600 px PNG gider', () async {
        final sides = <int>[];
        final (p, problem) = await preparePhoto(heic, reencode: (_, side) async {
          sides.add(side);
          return pngOf(side == 2048 ? limit + 1 : 4 * 1024 * 1024);
        });
        expect(problem, isNull);
        expect(sides, [2048, 1600]);
        expect((p!.mime, p.bytes.length), ('image/png', 4 * 1024 * 1024));
      });

      test('1600 de büyükse 1280 denenir', () async {
        final sides = <int>[];
        final (p, problem) = await preparePhoto(heic, reencode: (_, side) async {
          sides.add(side);
          return pngOf(side == 1280 ? limit : limit + 1);
        });
        expect(problem, isNull);
        expect(sides, [2048, 1600, 1280]);
        expect(p!.bytes.length, limit, reason: 'tam 10 MB kabul');
      });

      test('1280 de büyükse tooLarge; başka adım yok', () async {
        final sides = <int>[];
        final (p, problem) = await preparePhoto(heic, reencode: (_, side) async {
          sides.add(side);
          return pngOf(limit + 1);
        });
        expect((p, problem), (null, PhotoProblem.tooLarge));
        expect(sides, [2048, 1600, 1280]);
      });

      test('ilk deneme sığarsa küçültülmez; küçültmede çözülemezse format sorunu', () async {
        final sides = <int>[];
        await preparePhoto(heic, reencode: (_, side) async {
          sides.add(side);
          return pngOf(100);
        });
        expect(sides, [2048]);
        final (none, problem) = await preparePhoto(heic, reencode: (_, side) async => side == 2048 ? pngOf(limit + 1) : null);
        expect((none, problem), (null, PhotoProblem.format));
      });

      test('JPEG 10 MB\'ı aşarsa yeniden kodlanmaz (seçici zaten 2048 px, kalite 85 verir)', () async {
        var called = false;
        final big = Uint8List(limit + 1)..setAll(0, [0xFF, 0xD8, 0xFF]);
        final (_, problem) = await preparePhoto(big, reencode: (_, _) async {
          called = true;
          return null;
        });
        expect(problem, PhotoProblem.tooLarge);
        expect(called, isFalse);
      });
    });
  });
}
