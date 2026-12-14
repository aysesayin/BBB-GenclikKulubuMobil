import 'package:bbb_genclik_kulubu_app/core/network/api_endpoints.dart';
import 'package:bbb_genclik_kulubu_app/core/router/routes.dart';
import 'package:bbb_genclik_kulubu_app/data/models/buan/buan_task.dart';
import 'package:bbb_genclik_kulubu_app/data/models/home/app_link.dart';
import 'package:bbb_genclik_kulubu_app/features/buan/view_model/buan_view_model.dart';
import 'package:bbb_genclik_kulubu_app/features/home/home_links.dart';
import 'package:flutter_test/flutter_test.dart';

/// BU'AN Kazan görev rotaları: kart ve panel bağlantısı dokunulan görevi açar (`?gorev=<kod>`); Cevapla ve Çek Kazan
/// canlı uçlara bağlı olduğundan canlıda kapalı bölüm sayılmaz (14 Ara 2026).
void main() {
  late ApiBackend backend;
  setUp(() => backend = ApiConfig.backend);
  tearDown(() => ApiConfig.backend = backend);

  BuanTask task(BuanTaskType type, String id) => BuanTask(id: id, type: type, title: type.name, points: 10);

  test('görev kodlu yollar kodu sorguya kodlar', () {
    expect(Routes.quizFor('bilgi-yarismasi'), '/buan/quiz?gorev=bilgi-yarismasi');
    expect(Routes.photoReportFor('cek & kazan'), '/buan/cek?gorev=cek+%26+kazan');
    expect(Uri.parse(Routes.quizFor('a?b=c')).queryParameters['gorev'], 'a?b=c');
  });

  test('Kazan kartı dokunulan yarışma ve fotoğraf görevini açar', () {
    expect(BuanViewModel.routeFor(task(BuanTaskType.quiz, 'yarisma-2')), Routes.quizFor('yarisma-2'));
    expect(BuanViewModel.routeFor(task(BuanTaskType.photo, 'cek-sorun')), Routes.photoReportFor('cek-sorun'));
    // Tamamlanmış görev detayda kalır.
    final done = task(BuanTaskType.quiz, 'q').copyWith(status: BuanTaskStatus.done);
    expect(BuanViewModel.routeFor(done), Routes.task('q'));
  });

  test('panel bağlantısı kodla o görevi, kodsuz ilk görevi açar', () {
    expect(routeForLink(const AppLink(type: 'quiz', id: 'yarisma-2')), Routes.quizFor('yarisma-2'));
    expect(routeForLink(const AppLink(type: 'quiz')), Routes.quiz);
    expect(routeForLink(const AppLink(type: 'photoReport', id: 'cek-sorun')), Routes.photoReportFor('cek-sorun'));
    expect(routeForLink(const AppLink(type: 'photoReport', id: '')), Routes.photoReport);
  });

  test('canlıda Cevapla, Çek ve Fikrin ile Kazan açık; yalnız Pazar kapalı listede', () {
    ApiConfig.backend = ApiBackend.live;
    expect(Routes.buanLiveUnavailable, [Routes.market]);
    for (final r in [
      Routes.quiz,
      Routes.quizFor('q'),
      Routes.photoReport,
      Routes.photoReportFor('p'),
      '${Routes.photoReport}?tur=idea',
      Routes.watchEarnFor('w'),
    ]) {
      expect(Routes.isLiveUnavailable(r), isFalse, reason: r);
      expect(isHiddenRoute(r), isFalse, reason: 'kısayol ve kart gizlenmez: $r');
    }
  });
}
